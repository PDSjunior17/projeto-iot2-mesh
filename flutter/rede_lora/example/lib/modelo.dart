// Dados do aplicativo: quem eu sou, contatos, grupos e mensagens.
// Tudo é guardado num único arquivo JSON (ver Armazenamento).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

String hex8(int v) => v.toRadixString(16).toUpperCase().padLeft(8, '0');
String paraHex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
Uint8List deHex(String h) =>
    Uint8List.fromList([for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);

class Contato {
  Contato({required this.id, required this.nome, this.chave});
  final int id;
  String nome;

  /// Chave pública (hex). Sem ela as mensagens vão sem criptografia.
  String? chave;

  bool get cifrado => chave != null;

  Map<String, dynamic> paraJson() => {'id': id, 'nome': nome, 'chave': ?chave};
  static Contato deJson(Map<String, dynamic> j) => Contato(id: j['id'], nome: j['nome'], chave: j['chave']);
}

class Grupo {
  Grupo({required this.id, required this.nome, this.chave});
  final int id;
  String nome;

  /// Chave do grupo privado (hex). Sem ela é um grupo público (só o ID).
  String? chave;

  bool get privado => chave != null;

  Map<String, dynamic> paraJson() => {'id': id, 'nome': nome, 'chave': ?chave};
  static Grupo deJson(Map<String, dynamic> j) => Grupo(id: j['id'], nome: j['nome'], chave: j['chave']);
}

/// Caminho da mensagem enviada: fila (sem nó) → enviada → aceita (✓) → entregue (✓✓).
enum Estado { fila, enviada, aceita, entregue, erro }

class Mensagem {
  Mensagem({
    required this.conversa,
    required this.minha,
    required this.remetente,
    required this.texto,
    required this.quando,
    this.msgId = 0,
    this.estado = Estado.entregue,
    this.cifrada = false,
    this.ilegivel = false,
    this.arquivo,
    this.nomeArquivo,
    this.caminhoArquivo,
  });

  /// `u:ID` (conversa com um usuário) ou `g:ID` (grupo), com o ID em hexadecimal.
  final String conversa;
  final bool minha;
  final int remetente;
  String texto;
  final DateTime quando;
  int msgId; // 0 enquanto está na fila
  Estado estado;
  bool cifrada;
  bool ilegivel;

  /// Referência de arquivo no servidor IPFS (hex), quando a mensagem é um arquivo.
  String? arquivo;
  String? nomeArquivo;

  /// Onde o arquivo foi salvo neste aparelho, depois de baixado (ou de onde foi enviado).
  String? caminhoArquivo;

  bool get ehArquivo => arquivo != null;

  Map<String, dynamic> paraJson() => {
        'conversa': conversa,
        'minha': minha,
        'remetente': remetente,
        'texto': texto,
        'quando': quando.millisecondsSinceEpoch,
        'msgId': msgId,
        'estado': estado.index,
        'cifrada': cifrada,
        'ilegivel': ilegivel,
        'arquivo': ?arquivo,
        'nomeArquivo': ?nomeArquivo,
        'caminhoArquivo': ?caminhoArquivo,
      };
  static Mensagem deJson(Map<String, dynamic> j) => Mensagem(
        conversa: j['conversa'],
        minha: j['minha'],
        remetente: j['remetente'],
        texto: j['texto'],
        quando: DateTime.fromMillisecondsSinceEpoch(j['quando']),
        msgId: j['msgId'] ?? 0,
        estado: Estado.values[j['estado'] ?? Estado.entregue.index],
        cifrada: j['cifrada'] ?? false,
        ilegivel: j['ilegivel'] ?? false,
        arquivo: j['arquivo'],
        nomeArquivo: j['nomeArquivo'],
        caminhoArquivo: j['caminhoArquivo'],
      );
}

String chaveUsuario(int id) => 'u:${hex8(id)}';
String chaveGrupo(int id) => 'g:${hex8(id)}';

/// Tudo que o aplicativo guarda.
class Dados {
  String meuNome = '';
  String? chavePrivada; // hex; gerada no primeiro uso
  String? ultimoNo; // nome do nó preferido
  String servidorArquivos = '';
  String tokenArquivos = '';
  bool exigirCriptografia = false;
  final Map<int, Contato> contatos = {};
  final Map<int, Grupo> grupos = {};
  final List<Mensagem> mensagens = [];
  final Map<String, int> lidasAte = {}; // conversa -> quantas mensagens já foram vistas

  Map<String, dynamic> paraJson() => {
        'versao': 1,
        'meuNome': meuNome,
        'chavePrivada': chavePrivada,
        'ultimoNo': ultimoNo,
        'servidorArquivos': servidorArquivos,
        'tokenArquivos': tokenArquivos,
        'exigirCriptografia': exigirCriptografia,
        'contatos': [for (final c in contatos.values) c.paraJson()],
        'grupos': [for (final g in grupos.values) g.paraJson()],
        'mensagens': [for (final m in mensagens) m.paraJson()],
        'lidasAte': lidasAte,
      };

  static Dados deJson(Map<String, dynamic> j) {
    final d = Dados()
      ..meuNome = j['meuNome'] ?? ''
      ..chavePrivada = j['chavePrivada']
      ..ultimoNo = j['ultimoNo']
      ..servidorArquivos = j['servidorArquivos'] ?? ''
      ..tokenArquivos = j['tokenArquivos'] ?? ''
      ..exigirCriptografia = j['exigirCriptografia'] ?? false;
    for (final c in (j['contatos'] as List? ?? [])) {
      final contato = Contato.deJson(c);
      d.contatos[contato.id] = contato;
    }
    for (final g in (j['grupos'] as List? ?? [])) {
      final grupo = Grupo.deJson(g);
      d.grupos[grupo.id] = grupo;
    }
    for (final m in (j['mensagens'] as List? ?? [])) {
      d.mensagens.add(Mensagem.deJson(m));
    }
    (j['lidasAte'] as Map<String, dynamic>? ?? {}).forEach((k, v) => d.lidasAte[k] = v as int);
    return d;
  }
}

/// Onde os dados ficam. No aparelho é um arquivo; nos testes, a memória.
abstract class Armazenamento {
  Future<String?> ler();
  Future<void> gravar(String texto);
}

class ArmazenamentoArquivo implements Armazenamento {
  ArmazenamentoArquivo(this.caminho);
  final String caminho;

  @override
  Future<String?> ler() async {
    final f = File(caminho);
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> gravar(String texto) async {
    // Grava num temporário e troca: fechar o app no meio não estraga o arquivo.
    final tmp = File('$caminho.tmp');
    await tmp.writeAsString(texto, flush: true);
    await tmp.rename(caminho);
  }
}

class ArmazenamentoMemoria implements Armazenamento {
  String? texto;
  @override
  Future<String?> ler() async => texto;
  @override
  Future<void> gravar(String t) async => texto = t;
}

Dados lerDados(String? texto) {
  if (texto == null || texto.isEmpty) return Dados();
  try {
    return Dados.deJson(jsonDecode(texto) as Map<String, dynamic>);
  } on Object {
    return Dados(); // arquivo estragado: começa de novo em vez de travar
  }
}
