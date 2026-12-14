// Núcleo do receptor: tudo o que é protocolo, sem MQTT e sem Firestore (entram
// por `publicar` e `Banco`), para poder ser testado no PC (test/nucleo_test.dart).
//
// Para cada pacote que chega do MQTT:
//   1. ignora o que ele mesmo publicou;
//   2. remonta mensagens em blocos (Remontador);
//   3. destino diferente do receptor, ou grupo: ignora, sem confirmar;
//   4. já vista (reenvio da rede): só confirma de novo;
//   5. decifra (nível 1, se houver chave da estação) e descomprime;
//   6. leitura ("chave=número;...") vai para `leituras`; o resto, para `mensagens`;
//   7. só depois de gravar com sucesso publica o ACK. Se o Firestore falhar, não
//      confirma: os nós guardam e reenviam, e nada se perde.
//
// Comandos (coleção `comandos` do Firestore, criados pelo site):
//   pendente → enviado (publicado, com reenvio) → entregue (ACK da estação)
//   → respondido (a estação respondeu "ok ...", "erro: ...", status ou leitura).
//   Sem ACK dentro de `comandoValidade`: erro.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'leitura.dart';
import 'rede/compressao.dart';
import 'rede/cripto.dart';
import 'rede/fragmentacao.dart';
import 'rede/protocolo.dart';

/// ID em 8 dígitos hexadecimais maiúsculos (000000E5), como no Firestore.
String hex8(int n) => n.toRadixString(16).toUpperCase().padLeft(8, '0');

int lerU32(List<int> b, [int i = 0]) => b[i] | (b[i + 1] << 8) | (b[i + 2] << 16) | (b[i + 3] << 24);

/// Quadro MQTT da rede: id_do_no (4 B, little-endian) + pacote (docs/no_internet.md).
Uint8List quadro(int idNo, List<int> pacote) {
  final q = Uint8List(4 + pacote.length);
  for (var i = 0; i < 4; i++) {
    q[i] = (idNo >> (8 * i)) & 0xFF;
  }
  q.setAll(4, pacote);
  return q;
}

/// Comandos que a estação entende (arduino/RedeLoRa/examples/estacao_sensor/Estacao.h).
final comandoValido = RegExp(r'^(ler|status|led (on|off)|intervalo \d{2,5}|display \d|zerar)$');

/// A resposta [resposta] é a esperada para [comando]?
bool respostaCombina(String comando, String resposta, bool ehLeitura) {
  final r = resposta.trim();
  if (r == 'erro: comando desconhecido') return true;
  if (comando == 'ler') return ehLeitura;
  if (comando == 'status') return r.startsWith('led=');
  if (comando == 'led on' || comando == 'led off') return r == 'ok $comando';
  if (comando.startsWith('intervalo ')) {
    final n = int.tryParse(comando.substring(10));
    return r == 'ok intervalo $n' || r.startsWith('erro: intervalo');
  }
  return false;
}

class Comando {
  Comando({
    required this.id,
    required this.estacao,
    required this.texto,
    required this.estado,
    this.msgId,
    this.enviadoEm,
  });

  final String id; // ID do documento em `comandos`
  final String estacao; // 000000E5
  final String texto;
  final String estado;
  final int? msgId;
  final DateTime? enviadoEm;
}

/// Onde o receptor grava. Implementado por FirestoreBanco (lib/firestore.dart).
abstract class Banco {
  Future<void> gravarLeitura(String estacao, String msgId, Leitura leitura,
      {required bool cifrada, required DateTime recebidoEm});
  Future<void> gravarMensagem(String estacao, String msgId, String texto,
      {required bool cifrada, required bool ilegivel, required DateTime recebidoEm});
  Future<List<Comando>> comandos(List<String> estados);
  Future<void> atualizarComando(String id, Map<String, Object?> campos);
}

class _Envio {
  _Envio(this.cmd, this.destino, this.msgId, this.pacotes, this.enviadoEm, this.ultimoEnvio);

  final Comando cmd;
  final int destino;
  final int msgId;
  final List<Uint8List> pacotes;
  final DateTime enviadoEm;
  DateTime ultimoEnvio;
  int tentativas = 1;
  bool entregue = false;
  DateTime? entregueEm;
}

class Nucleo {
  Nucleo({
    required this.idReceptor,
    required this.banco,
    required this.publicar,
    this.identidade,
    Map<int, Uint8List>? contatos,
    this.exigirCriptografia = false,
    this.comandoValidade = const Duration(hours: 24),
    void Function(String)? log,
    DateTime Function()? relogio,
    Random? aleatorio,
  })  : contatos = contatos ?? {},
        _log = log ?? print,
        _agora = relogio ?? DateTime.now,
        _rnd = aleatorio ?? Random.secure();

  final int idReceptor;
  final Banco banco;

  /// Publica um pacote (sem o prefixo de 4 bytes; quem transporta acrescenta).
  final void Function(Uint8List pacote) publicar;
  final ParDeChaves? identidade;
  final Map<int, Uint8List> contatos;
  final bool exigirCriptografia;
  final Duration comandoValidade;
  final void Function(String) _log;
  final DateTime Function() _agora;
  final Random _rnd;

  final _remontador = Remontador();
  final _vistas = <int>{}; // ordem de inserção: as mais antigas saem primeiro
  final _envios = <int, _Envio>{}; // msgId -> comando a caminho
  static const _maxVistas = 4000;
  static const _esperaResposta = Duration(minutes: 30);

  int get comandosACaminho => _envios.length;

  // ---------------- recepção ----------------

  /// Conteúdo de uma mensagem MQTT de redelora/<rede>/p.
  Future<void> receberQuadro(List<int> q) async {
    if (q.length <= 4) return;
    if (lerU32(q) == idReceptor) return; // o que nós mesmos publicamos
    final p = Pacote.decodificar(q.sublist(4));
    if (p == null) return;
    await receberPacote(p);
  }

  Future<void> receberPacote(Pacote p) async {
    final agora = _agora();
    if (p.idi == Idi.ack) {
      await _ackRecebido(p.msgId, agora);
      return;
    }
    if (p.idi != Idi.mensagem && p.idi != Idi.ipfs && p.idi != Idi.cabecalho && p.idi != Idi.bloco) return;
    // Pacotes com destino que não é o receptor nem entram no remontador.
    if (p.idi != Idi.bloco && (p.destino != idReceptor || p.grupo)) return;

    final mc = _remontador.alimentar(p, agora);
    if (mc == null) return;
    final env = mc.env;
    if (env.destino != idReceptor || env.flags & Flags.grupo != 0) return;

    final id = env.msgId;
    final estacao = hex8(env.remetente), msg = hex8(id);
    if (_vistas.contains(id)) {
      _confirmar(id); // reenvio da rede: a confirmação anterior pode ter se perdido
      return;
    }
    if (mc.idi == Idi.ipfs) {
      _log('aviso de arquivo (IDI 3) de $estacao: confirmado e ignorado');
      _marcar(id);
      _confirmar(id);
      return;
    }

    final cifrada = env.flags & Flags.nivel1 != 0;
    if (!cifrada && exigirCriptografia) {
      _log('mensagem $msg de $estacao sem cifra: descartada (EXIGIR_CRIPTOGRAFIA=sim)');
      _marcar(id);
      _confirmar(id);
      return;
    }
    Uint8List? dados = mc.dados;
    if (cifrada) {
      final eu = identidade;
      final chave = contatos[env.remetente];
      dados = (eu == null || chave == null)
          ? null
          : await decifrar(eu, chave, env.remetente, env.destino, env.flags, mc.dados);
    }
    if (dados != null && env.flags & Flags.comprimido != 0) {
      try {
        dados = descomprimir(dados);
      } on FormatException catch (e) {
        _log('mensagem $msg de $estacao com compressão inválida ($e): ignorada');
        return;
      }
    }

    try {
      if (dados == null) {
        // Sem a chave certa: grava como ilegível e confirma (tentar de novo não adianta).
        await banco.gravarMensagem(estacao, msg, '', cifrada: true, ilegivel: true, recebidoEm: agora);
        _log('mensagem $msg de $estacao cifrada e ilegível (falta o contato da estação em CONTATOS?)');
      } else {
        final texto = utf8.decode(dados, allowMalformed: true);
        final leitura = Leitura.ler(texto);
        if (leitura != null) {
          await banco.gravarLeitura(estacao, msg, leitura, cifrada: cifrada, recebidoEm: agora);
          _log('leitura de $estacao ($msg): $texto');
        } else {
          await banco.gravarMensagem(estacao, msg, texto, cifrada: cifrada, ilegivel: false, recebidoEm: agora);
          _log('mensagem de $estacao ($msg): $texto');
        }
        await _talvezResposta(env.remetente, texto, leitura != null, agora);
      }
    } catch (e) {
      _log('ERRO ao gravar $msg de $estacao: $e (sem confirmar: a rede reenvia)');
      return;
    }
    _marcar(id);
    _confirmar(id);
  }

  /// Descarta mensagens em blocos incompletas e antigas. Chamar de minuto em minuto.
  void limpar() => _remontador.limpar(const Duration(minutes: 10), _agora());

  void _confirmar(int msgId) => publicar(Pacote(idi: Idi.ack, msgId: msgId).codificar());

  void _marcar(int msgId) {
    _vistas.add(msgId);
    if (_vistas.length > _maxVistas) _vistas.remove(_vistas.first);
  }

  // ---------------- comandos ----------------

  /// Lê a fila do site e cuida dos reenvios. Chamar de tempos em tempos.
  Future<void> verificarComandos() async {
    final agora = _agora();
    for (final c in await banco.comandos(const ['pendente'])) {
      try {
        await _enviarNovo(c, agora);
      } catch (e) {
        _log('ERRO ao enviar o comando ${c.id}: $e (fica pendente)');
      }
    }
    await _cuidarDosEnvios(agora);
  }

  /// Ao iniciar: retoma os comandos que estavam a caminho quando o receptor parou.
  Future<void> retomarComandos() async {
    final agora = _agora();
    for (final c in await banco.comandos(const ['enviado', 'entregue'])) {
      final msgId = c.msgId;
      final destino = int.tryParse(c.estacao, radix: 16);
      if (msgId == null || destino == null) continue;
      final enviadoEm = c.enviadoEm ?? agora;
      final entregue = c.estado == 'entregue';
      final pacotes = entregue ? <Uint8List>[] : await _montar(destino, c.texto, msgId);
      final e = _Envio(c, destino, msgId, pacotes, enviadoEm, enviadoEm);
      if (entregue) {
        e.entregue = true;
        e.entregueEm = agora;
      }
      _envios[msgId] = e;
    }
    if (_envios.isNotEmpty) _log('retomado(s) ${_envios.length} comando(s) a caminho');
    await _cuidarDosEnvios(agora);
  }

  Future<void> _enviarNovo(Comando c, DateTime agora) async {
    final destino = RegExp(r'^[0-9A-Fa-f]{8}$').hasMatch(c.estacao) ? int.parse(c.estacao, radix: 16) : 0;
    if (destino == 0 || !comandoValido.hasMatch(c.texto)) {
      await banco.atualizarComando(
          c.id, {'estado': 'erro', 'resposta': 'comando ou estação inválidos', 'respondidoEm': agora});
      return;
    }
    if (identidade != null && !contatos.containsKey(destino)) {
      _log('AVISO: sem o contato de ${c.estacao} em CONTATOS: o comando vai sem cifra');
    }
    final msgId = _novoMsgId();
    final pacotes = await _montar(destino, c.texto, msgId);
    // Grava antes de publicar: se a gravação falhar, o comando continua pendente
    // e não sai duas vezes com IDs diferentes.
    await banco.atualizarComando(c.id, {'estado': 'enviado', 'msgId': hex8(msgId), 'enviadoEm': agora});
    for (final p in pacotes) {
      publicar(p);
    }
    _envios[msgId] = _Envio(c, destino, msgId, pacotes, agora, agora);
    _log('comando "${c.texto}" para ${c.estacao} enviado (msg ${hex8(msgId)})');
  }

  /// Comprime (se ajudar), cifra (se houver o contato da estação) e divide em pacotes.
  Future<List<Uint8List>> _montar(int destino, String texto, int msgId) async {
    var flags = 0;
    var carga = Uint8List.fromList(utf8.encode(texto));
    final comp = comprimir(carga);
    if (comp.length < carga.length) {
      flags |= Flags.comprimido;
      carga = comp;
    }
    final eu = identidade;
    final chave = contatos[destino];
    if (eu != null && chave != null) {
      flags |= Flags.nivel1; // as flags entram na autenticação: marca antes de cifrar
      carga = await cifrar(eu, chave, idReceptor, destino, flags, carga);
    }
    return fragmentar(Envelope(msgId: msgId, destino: destino, remetente: idReceptor, flags: flags), carga);
  }

  Future<void> _cuidarDosEnvios(DateTime agora) async {
    for (final e in _envios.values.toList()) {
      if (!e.entregue) {
        if (agora.difference(e.enviadoEm) > comandoValidade) {
          _envios.remove(e.msgId);
          _log('comando "${e.cmd.texto}" para ${e.cmd.estacao} sem confirmação: erro');
          await _atualizar(e.cmd.id, {
            'estado': 'erro',
            'resposta': 'sem confirmação da estação em ${comandoValidade.inHours} h',
            'respondidoEm': agora,
          });
        } else if (agora.difference(e.ultimoEnvio) >= intervaloReenvio(e.tentativas)) {
          for (final p in e.pacotes) {
            publicar(p);
          }
          e.ultimoEnvio = agora;
          e.tentativas++;
        }
      } else if (agora.difference(e.entregueEm ?? agora) > _esperaResposta) {
        _envios.remove(e.msgId); // entregue, sem resposta reconhecida: fica "entregue"
      }
    }
  }

  /// Reenvio do comando enquanto não há ACK: 1, 2, 4, 8, 16 e depois a cada 32 min.
  static Duration intervaloReenvio(int tentativas) {
    var n = tentativas - 1;
    if (n < 0) n = 0;
    if (n > 5) n = 5;
    return Duration(minutes: 1 << n);
  }

  Future<void> _ackRecebido(int msgId, DateTime agora) async {
    final e = _envios[msgId];
    if (e == null || e.entregue) return;
    e.entregue = true;
    e.entregueEm = agora;
    _log('comando "${e.cmd.texto}" entregue a ${e.cmd.estacao}');
    await _atualizar(e.cmd.id, {'estado': 'entregue', 'entregueEm': agora});
  }

  Future<void> _talvezResposta(int remetente, String texto, bool ehLeitura, DateTime agora) async {
    final candidatos = _envios.values.where((e) => e.destino == remetente).toList()
      ..sort((a, b) => a.enviadoEm.compareTo(b.enviadoEm));
    for (final e in candidatos) {
      if (!respostaCombina(e.cmd.texto, texto, ehLeitura)) continue;
      _envios.remove(e.msgId);
      _log('resposta de ${e.cmd.estacao} a "${e.cmd.texto}": $texto');
      await _atualizar(e.cmd.id, {
        'estado': 'respondido',
        'resposta': texto,
        'respondidoEm': agora,
        if (!e.entregue) 'entregueEm': agora,
      });
      return;
    }
  }

  Future<void> _atualizar(String id, Map<String, Object?> campos) async {
    try {
      await banco.atualizarComando(id, campos);
    } catch (e) {
      _log('ERRO ao atualizar o comando $id: $e');
    }
  }

  int _novoMsgId() {
    while (true) {
      final id = _rnd.nextInt(0xFFFFFFFF) + 1; // 1..0xFFFFFFFF
      if (!_envios.containsKey(id)) return id;
    }
  }
}
