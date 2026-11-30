// A rede vista pelo aplicativo. RedeBle usa o Bluetooth de verdade; nos testes
// entra uma rede falsa no lugar.
import 'dart:async';
import 'dart:typed_data';

import 'package:rede_lora/rede_lora.dart';

/// Mensagem recebida, já decifrada.
class Recebida {
  Recebida({
    required this.msgId,
    required this.remetente,
    required this.destino,
    required this.grupo,
    required this.dados,
    this.cifrada = false,
    this.ilegivel = false,
    this.arquivo,
  });
  final int msgId, remetente, destino;
  final bool grupo, cifrada, ilegivel;
  final Uint8List dados;
  final ReferenciaArquivo? arquivo;
}

abstract class Rede {
  Stream<Recebida> get mensagens;
  Stream<int> get aceitas;
  Stream<int> get entregues;

  /// Erros do nó: (código, msgId). 3 = sem espaço, a mensagem foi apagada.
  Stream<(int, int)> get erros;
  Stream<bool> get conexao;
  bool get conectado;
  String? get nomeDoNo;
  bool exigirCriptografia = false;

  Future<void> definirIdentidade(ParDeChaves par);
  Future<void> adicionarContato(List<int> chavePublica);
  Future<void> entrarEmGrupo(int id);
  Future<void> entrarEmGrupoPrivado(GrupoPrivado grupo);

  /// Procura nós e conecta ao [preferido] (se estiver ao alcance) ou ao de
  /// melhor sinal. Devolve o nome do nó, ou null se não achou nenhum.
  Future<String?> conectar({String? preferido});
  Future<void> desconectar();

  Future<int> enviarTexto(int destino, String texto, {bool grupo = false});
  Future<int> enviarArquivo(int destino, ReferenciaArquivo ref, {bool grupo = false});
}

class RedeBle extends Rede {
  final _cliente = ClienteRedeLoRa(id: 1);
  String? _no;

  @override
  Stream<Recebida> get mensagens => _cliente.mensagens.map((m) => Recebida(
        msgId: m.msgId,
        remetente: m.remetente,
        destino: m.destino,
        grupo: m.grupo,
        dados: m.dados,
        cifrada: m.cifrada,
        ilegivel: m.ilegivel,
        arquivo: m.arquivo,
      ));
  @override
  Stream<int> get aceitas => _cliente.aceitas;
  @override
  Stream<int> get entregues => _cliente.entregues;
  @override
  Stream<(int, int)> get erros => _cliente.erros.map((e) => (e.codigo, e.msgId));
  @override
  Stream<bool> get conexao => _cliente.conexao;
  @override
  bool get conectado => _cliente.conectado;
  @override
  String? get nomeDoNo => conectado ? _no : null;

  @override
  set exigirCriptografia(bool v) {
    super.exigirCriptografia = v;
    _cliente.exigirCriptografia = v;
  }

  @override
  Future<void> definirIdentidade(ParDeChaves par) => _cliente.definirIdentidade(par);
  @override
  Future<void> adicionarContato(List<int> chavePublica) => _cliente.adicionarContato(chavePublica);
  @override
  Future<void> entrarEmGrupo(int id) => _cliente.adicionarGrupo(id);
  @override
  Future<void> entrarEmGrupoPrivado(GrupoPrivado grupo) => _cliente.entrarEmGrupoPrivado(grupo);

  /// As conversas e o feed usam a mesma conexão: se uma já está procurando, a outra espera por ela.
  Future<String?>? _procurando;

  @override
  Future<String?> conectar({String? preferido}) {
    if (conectado) return Future.value(_no);
    return _procurando ??= _conectar(preferido).whenComplete(() => _procurando = null);
  }

  Future<String?> _conectar(String? preferido) async {
    final nos = await ClienteRedeLoRa.procurarNos(tempo: const Duration(seconds: 4));
    if (nos.isEmpty) return null;
    final escolhido = nos.where((n) => n.nome == preferido).firstOrNull ?? nos.first;
    await _cliente.conectar(escolhido);
    return _no = escolhido.nome;
  }

  @override
  Future<void> desconectar() => _cliente.desconectar();

  @override
  Future<int> enviarTexto(int destino, String texto, {bool grupo = false}) =>
      _cliente.enviarTexto(destino, texto, grupo: grupo);
  @override
  Future<int> enviarArquivo(int destino, ReferenciaArquivo ref, {bool grupo = false}) =>
      _cliente.enviarArquivo(destino, ref, grupo: grupo);
}
