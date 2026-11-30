import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'arquivo.dart';
import 'compressao.dart';
import 'cripto.dart';
import 'fragmentacao.dart';
import 'gatt.dart';
import 'protocolo.dart';

/// Nó encontrado na busca BLE.
class NoEncontrado {
  NoEncontrado(this.dispositivo, this.nome, this.rssi);
  final BluetoothDevice dispositivo;
  final String nome;
  final int rssi;
}

class MensagemRecebida {
  MensagemRecebida({
    required this.msgId,
    required this.remetente,
    required this.destino,
    required this.grupo,
    required this.ipfs,
    required this.dados,
    this.cifrada = false,
    this.ilegivel = false,
  });
  final int msgId;
  final int remetente;
  final int destino;
  final bool grupo;
  final bool ipfs; // dados = referência de um arquivo no servidor IPFS

  /// A referência do arquivo, quando [ipfs] é true e os bytes são válidos.
  ReferenciaArquivo? get arquivo =>
      ipfs && !ilegivel ? ReferenciaArquivo.ler(dados) : null;

  /// Veio com criptografia ponta a ponta (nível 1).
  final bool cifrada;

  /// Cifrada e não foi possível abrir (falta a chave do remetente ou do grupo).
  final bool ilegivel;
  final Uint8List dados;
  String get texto => utf8.decode(dados, allowMalformed: true);
}

class ErroNo {
  ErroNo(this.codigo, this.msgId);
  final int codigo;
  final int msgId;
}

/// Cliente da rede para celulares e computadores (Android e Linux).
///
/// O flutter_blue_plus 2.x exige uma licença: [License.nonprofit] cobre uso
/// pessoal, educacional e sem fins lucrativos. Uso comercial exige licença paga.
class ClienteRedeLoRa {
  ClienteRedeLoRa({required int id, this.licenca = License.nonprofit})
    : _id = id {
    if (id <= 0 || id > 0xFFFFFFFF) {
      throw ArgumentError('ID deve ter 4 bytes e ser diferente de 0');
    }
  }

  final License licenca;
  int _id;
  final List<int> _grupos = [];
  ParDeChaves? _identidade;
  final Map<int, Uint8List> _contatos = {};
  final Map<int, GrupoPrivado> _gruposPrivados = {};

  /// true: nada trafega em claro. [enviar] falha se não tiver a chave do
  /// destinatário, e mensagens recebidas sem criptografia são descartadas
  /// (qualquer um pode forjar o remetente de uma mensagem em claro).
  bool exigirCriptografia = false;
  BluetoothDevice? _dispositivo;
  BluetoothCharacteristic? _entrada, _saida, _controle;
  final List<StreamSubscription> _inscricoes = [];
  final _remontador = Remontador();
  final _recebidas = <int>[];
  final _aleatorio = Random.secure();

  final _mensagens = StreamController<MensagemRecebida>.broadcast();
  final _aceitas = StreamController<int>.broadcast();
  final _entregues = StreamController<int>.broadcast();
  final _registrado = StreamController<int>.broadcast();
  final _erros = StreamController<ErroNo>.broadcast();
  final _conexao = StreamController<bool>.broadcast();

  /// Mensagens recebidas (já remontadas e descomprimidas).
  Stream<MensagemRecebida> get mensagens => _mensagens.stream;

  /// O nó recebeu a mensagem inteira e vai transmitir (msgId).
  Stream<int> get aceitas => _aceitas.stream;

  /// O destinatário confirmou o recebimento (msgId). Só chega se este
  /// dispositivo estiver conectado ao nó quando o ACK voltar.
  Stream<int> get entregues => _entregues.stream;

  /// Registro aceito; o valor é quantas mensagens guardadas serão entregues agora.
  Stream<int> get registrado => _registrado.stream;
  Stream<ErroNo> get erros => _erros.stream;
  Stream<bool> get conexao => _conexao.stream;

  int get id => _id;
  List<int> get grupos => List.unmodifiable(_grupos);
  /// true só depois de as características estarem prontas (não durante a conexão).
  bool get conectado => _pronto && (_dispositivo?.isConnected ?? false);
  bool _pronto = false;

  // ---- Criptografia ponta a ponta (nível 1), opcional ----

  ParDeChaves? get identidade => _identidade;

  /// Com identidade, o ID passa a ser o da chave pública e as mensagens para
  /// contatos conhecidos saem cifradas automaticamente.
  Future<void> definirIdentidade(ParDeChaves par) async {
    _identidade = par;
    await definirId(par.id);
  }

  /// Chave pública de alguém (QR code / código de contato). Retorna o ID dele.
  Future<int> adicionarContato(List<int> publica) async {
    final id = await idDaChave(publica);
    _contatos[id] = Uint8List.fromList(publica);
    return id;
  }

  bool conheceContato(int id) => _contatos.containsKey(id);

  /// Passa a receber e enviar cifrado no grupo privado [g].
  Future<void> entrarEmGrupoPrivado(GrupoPrivado g) async {
    _gruposPrivados[g.id] = g;
    await adicionarGrupo(g.id);
  }

  Future<void> definirId(int id) async {
    if (id <= 0 || id > 0xFFFFFFFF) throw ArgumentError('ID inválido');
    _id = id;
    if (conectado) await registrar();
  }

  Future<void> adicionarGrupo(int grupo) async {
    if (_grupos.length >= Gatt.maxGrupos) {
      throw StateError('máximo de ${Gatt.maxGrupos} grupos');
    }
    if (!_grupos.contains(grupo)) _grupos.add(grupo);
    if (conectado) await registrar();
  }

  /// Procura nós da rede por `tempo` e devolve do melhor para o pior sinal.
  static Future<List<NoEncontrado>> procurarNos({
    Duration tempo = const Duration(seconds: 5),
  }) async {
    // No Linux o filtro de serviço do BlueZ não encontra os nós; filtra aqui.
    final linux = Platform.isLinux;
    final servico = Guid(Gatt.servico);
    final encontrados = <String, NoEncontrado>{};
    final sub = FlutterBluePlus.onScanResults.listen((resultados) {
      for (final r in resultados) {
        final nome = r.advertisementData.advName.isNotEmpty
            ? r.advertisementData.advName
            : r.device.platformName;
        if (linux &&
            !r.advertisementData.serviceUuids.contains(servico) &&
            !nome.startsWith(Gatt.prefixoNome)) {
          continue;
        }
        encontrados[r.device.remoteId.str] = NoEncontrado(
          r.device,
          nome,
          r.rssi,
        );
      }
    });
    await FlutterBluePlus.startScan(
      withServices: linux ? [] : [servico],
      timeout: tempo,
    );
    await FlutterBluePlus.isScanning.where((s) => !s).first;
    await sub.cancel();
    if (linux) {
      // O plugin Linux só informa dispositivos novos; os que o BlueZ ainda guarda
      // de uma busca anterior entram aqui, sem RSSI.
      for (final d in await FlutterBluePlus.systemDevices([])) {
        if (d.platformName.startsWith(Gatt.prefixoNome)) {
          encontrados.putIfAbsent(
            d.remoteId.str,
            () => NoEncontrado(d, d.platformName, -127),
          );
        }
      }
    }
    return encontrados.values.toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
  }

  /// Conecta ao nó, assina as notificações e registra o usuário.
  Future<void> conectar(NoEncontrado no) async {
    await desconectar();
    final d = no.dispositivo;
    // A conexão BLE às vezes falha na primeira vez; tenta até 3 vezes.
    for (var tentativa = 1; ; tentativa++) {
      try {
        if (Platform.isLinux) await _garantirNoBlueZ(d);
        await d.connect(
          license: licenca,
          mtu: Gatt.mtu,
          timeout: const Duration(seconds: 10),
        );
        break;
      } on FlutterBluePlusException {
        if (tentativa == 3) rethrow;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    _dispositivo = d;
    try {
      final servicos = await d.discoverServices();
      final svc = servicos.firstWhere((s) => s.uuid == Guid(Gatt.servico));
      BluetoothCharacteristic carac(String uuid) =>
          svc.characteristics.firstWhere((c) => c.uuid == Guid(uuid));
      _entrada = carac(Gatt.pacoteEntrada);
      _saida = carac(Gatt.pacoteSaida);
      _controle = carac(Gatt.controle);
      // No Linux o flutter_blue_plus sempre informa 23; quem negocia o MTU é o BlueZ.
      if (Platform.isAndroid && d.mtuNow < maxPacote + 3) {
        throw StateError(
          'MTU ${d.mtuNow} pequeno demais (mínimo ${maxPacote + 3})',
        );
      }

      _inscricoes.add(_saida!.onValueReceived.listen(_tratarPacote));
      _inscricoes.add(_controle!.onValueReceived.listen(_tratarControle));
      _inscricoes.add(
        d.connectionState.listen((s) {
          if (s == BluetoothConnectionState.disconnected) {
          _pronto = false;
          _conexao.add(false);
        }
        }),
      );
      await _saida!.setNotifyValue(true);
      await _controle!.setNotifyValue(true);
      _pronto = true;
      await registrar();
      _conexao.add(true);
    } catch (_) {
      await desconectar();
      rethrow;
    }
  }

  /// O BlueZ esquece um dispositivo ~30 s depois da busca, e o plugin Linux só
  /// conecta aos que ele conhece; se for o caso, procura o nó de novo.
  static Future<void> _garantirNoBlueZ(
    BluetoothDevice d, {
    Duration tempo = const Duration(seconds: 10),
  }) async {
    final conhecidos = await FlutterBluePlus.systemDevices([]);
    if (conhecidos.any((c) => c.remoteId == d.remoteId)) return;
    final visto = FlutterBluePlus.onScanResults
        .where((rs) => rs.any((r) => r.device.remoteId == d.remoteId))
        .first
        .timeout(
          tempo,
          onTimeout: () => throw StateError('nó ${d.remoteId} fora de alcance'),
        );
    await FlutterBluePlus.startScan(timeout: tempo);
    try {
      await visto;
    } finally {
      await FlutterBluePlus.stopScan();
    }
  }

  Future<void> desconectar() async {
    for (final s in _inscricoes) {
      await s.cancel();
    }
    _inscricoes.clear();
    final d = _dispositivo;
    _pronto = false;
    _dispositivo = null;
    _entrada = _saida = _controle = null;
    if (d != null && d.isConnected) await d.disconnect();
    if (d != null) _conexao.add(false);
  }

  /// Envia ID e grupos ao nó.
  Future<void> registrar() async {
    final cmd = BytesBuilder()
      ..addByte(Gatt.cmdRegistrar)
      ..add(_u32(_id))
      ..addByte(_grupos.length);
    for (final g in _grupos) {
      cmd.add(_u32(g));
    }
    await _controle!.write(cmd.toBytes(), withoutResponse: false);
  }

  /// Comprime (se ajudar), divide em blocos e envia ao nó. Retorna o msgId.
  Future<int> enviar(int destino, List<int> dados, {bool grupo = false}) async {
    if (!conectado || _entrada == null) throw StateError('desconectado');
    var flags = grupo ? Flags.grupo : 0;
    var carga = Uint8List.fromList(dados);
    final comp = comprimir(carga);
    if (comp.length < carga.length) {
      flags |= Flags.comprimido;
      carga = comp;
    }
    // Nível 1: cifra depois de comprimir.
    (flags, carga) = await _proteger(destino, grupo, flags, carga);
    if (carga.length > maxMensagem) {
      throw ArgumentError('mensagem grande demais (use IPFS)');
    }
    final msgId = _novoMsgId();
    final pacotes = fragmentar(
      Envelope(msgId: msgId, destino: destino, remetente: _id, flags: flags),
      carga,
    );
    for (final p in pacotes) {
      await _entrada!.write(p, withoutResponse: false);
    }
    return msgId;
  }

  Future<int> enviarTexto(int destino, String texto, {bool grupo = false}) =>
      enviar(destino, utf8.encode(texto), grupo: grupo);

  /// Avisa o destinatário de um arquivo guardado no servidor IPFS (IDI 3).
  /// A referência vai cifrada se houver a chave do destinatário ou do grupo.
  Future<int> enviarArquivo(
    int destino,
    ReferenciaArquivo ref, {
    bool grupo = false,
  }) async {
    if (!conectado || _entrada == null) throw StateError('desconectado');
    final (flags, carga) = await _proteger(
      destino,
      grupo,
      grupo ? Flags.grupo : 0,
      ref.codificar(),
    );
    final msgId = _novoMsgId();
    final p = Pacote(
      idi: Idi.ipfs,
      msgId: msgId,
      flags: flags,
      destino: destino,
      remetente: _id,
      dados: carga,
    );
    await _entrada!.write(p.codificar(), withoutResponse: false);
    return msgId;
  }

  int _novoMsgId() {
    var msgId = 0;
    while (msgId == 0) {
      msgId = _aleatorio.nextInt(1 << 32);
    }
    return msgId;
  }

  /// Cifra se houver chave para o destino; devolve as flags e a carga a enviar.
  Future<(int, Uint8List)> _proteger(
    int destino,
    bool grupo,
    int flags,
    Uint8List carga,
  ) async {
    if (grupo) {
      final g = _gruposPrivados[destino];
      if (g != null) {
        flags |= Flags.nivel1;
        carga = await g.cifrar(_id, flags, carga);
      }
    } else {
      final chave = _contatos[destino];
      if (_identidade != null && chave != null) {
        flags |= Flags.nivel1;
        carga = await cifrar(_identidade!, chave, _id, destino, flags, carga);
      } else if (exigirCriptografia) {
        throw StateError('sem a chave do destinatário');
      }
    }
    return (flags, carga);
  }

  void _tratarControle(List<int> d) {
    if (d.length < 2) return;
    switch (d[0]) {
      case Gatt.evtRegistrado:
        _registrado.add(d[1]);
      case Gatt.evtAceita when d.length >= 5:
        _aceitas.add(_lerU32(d, 1));
      case Gatt.evtEntregue when d.length >= 5:
        _entregues.add(_lerU32(d, 1));
      case Gatt.evtErro when d.length >= 6:
        _erros.add(ErroNo(d[1], _lerU32(d, 2)));
    }
  }

  Future<void> _tratarPacote(List<int> bruto) async {
    final p = Pacote.decodificar(bruto);
    if (p == null) return;
    _remontador.limpar(const Duration(minutes: 1));
    final mc = _remontador.alimentar(p);
    if (mc == null) return;
    final id = mc.env.msgId;
    if (!_recebidas.contains(id)) {
      _recebidas.add(id);
      if (_recebidas.length > 32) _recebidas.removeAt(0);
      final env = mc.env;
      final ehGrupo = env.flags & Flags.grupo != 0;
      final cifrada = env.flags & Flags.nivel1 != 0;
      Uint8List? dados = mc.dados;
      if (cifrada) {
        // Sem a chave certa a mensagem é entregue como ilegível (e confirmada:
        // tentar de novo não adianta).
        if (ehGrupo) {
          dados = await _gruposPrivados[env.destino]?.decifrar(
            env.remetente,
            env.flags,
            mc.dados,
          );
        } else {
          final chave = _contatos[env.remetente];
          dados = _identidade == null || chave == null
              ? null
              : await decifrar(
                  _identidade!,
                  chave,
                  env.remetente,
                  env.destino,
                  env.flags,
                  mc.dados,
                );
        }
      }
      if (dados != null && env.flags & Flags.comprimido != 0) {
        try {
          dados = descomprimir(dados);
        } on FormatException {
          return; // não confirma: o nó tenta entregar de novo depois
        }
      }
      if (!(exigirCriptografia && !cifrada)) {
        _mensagens.add(
          MensagemRecebida(
            msgId: id,
            remetente: env.remetente,
            destino: env.destino,
            grupo: ehGrupo,
            ipfs: mc.idi == Idi.ipfs,
            dados: dados ?? Uint8List(0),
            cifrada: cifrada,
            ilegivel: dados == null,
          ),
        );
      }
    }
    // Confirma (também as repetidas, caso a confirmação anterior tenha se perdido).
    final cmd = BytesBuilder()
      ..addByte(Gatt.cmdConfirmar)
      ..add(_u32(id));
    if (conectado) {
      await _controle?.write(cmd.toBytes(), withoutResponse: false);
    }
  }

  Future<void> fechar() async {
    await desconectar();
    for (final c in [
      _mensagens,
      _aceitas,
      _entregues,
      _registrado,
      _erros,
      _conexao,
    ]) {
      await c.close();
    }
  }

  static Uint8List _u32(int v) =>
      (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
  static int _lerU32(List<int> d, int i) =>
      d[i] | (d[i + 1] << 8) | (d[i + 2] << 16) | (d[i + 3] << 24);
}
