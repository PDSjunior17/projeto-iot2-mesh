// Formato dos posts do feed e histórico da conversa vista pelos agentes.
import 'dart:convert';

/// Grupo público do feed (o mesmo de flutter/rede_lora/feed/lib/modelo.dart).
const int idGrupoFeed = 1;
const int maxTextoPost = 280;
const int maxNomeAutor = 24;
const _sep = '\u001F';

String _cortar(String s, int max) => s.runes.length <= max ? s : String.fromCharCodes(s.runes.take(max));

// Relógio lógico híbrido, igual ao do aplicativo (flutter/rede_lora/feed/lib/modelo.dart):
// cada post leva um número em ms (base 36, 8 caracteres) que nunca fica abaixo de nenhum já visto.
const int _inicio2024 = 1704067200000;

String hlcParaTexto(int ms) => ms.toRadixString(36);

int? hlcDeTexto(String t, {int? agoraMs}) {
  if (t.length < 6 || t.length > 9) return null;
  final v = int.tryParse(t, radix: 36);
  if (v == null) return null;
  final ms = t.length <= 7 ? v * 1000 : v; // 6-7 caracteres = formato antigo, em segundos
  if (ms < _inicio2024) return null;
  final agora = agoraMs ?? DateTime.now().millisecondsSinceEpoch;
  return ms > agora + 120000 ? agora : ms;
}

class RelogioLogico {
  int ultimo = 0;
  int proximo() {
    final agora = DateTime.now().millisecondsSinceEpoch;
    ultimo = agora > ultimo ? agora : ultimo + 1;
    return ultimo;
  }

  void ver(int visto) {
    if (visto > ultimo) ultimo = visto;
  }
}

/// Nome do arquivo de uma foto/vídeo: número de ordem + extensão (`lq3xk9ab.jpg`).
String nomeDeMidia(int hlc, String ext) => '${hlcParaTexto(hlc)}.$ext';

int? hlcDoNomeDeMidia(String nome) {
  final m = RegExp(r'^([0-9a-z]{6,9})\.[a-z0-9]{2,4}$').firstMatch(nome);
  return m == null ? null : hlcDeTexto(m.group(1)!);
}

/// Aviso de foto de perfil: `a` + número + `.jpg`.
String nomeDeAvatar(int hlc) => 'a${hlcParaTexto(hlc)}.jpg';

bool ehNomeDeAvatar(String nome) => RegExp(r'^a([0-9a-z]{8,9})\.jpg$').hasMatch(nome);

/// `nome␟número␟texto`, igual ao aplicativo.
String codificarPost(String nome, String texto, int hlc) =>
    '${_cortar(nome.replaceAll(_sep, ' ').trim(), maxNomeAutor)}$_sep${hlcParaTexto(hlc)}$_sep${_cortar(texto.trim(), maxTextoPost)}';

/// (nome, texto, número de ordem); lê também o formato sem número.
(String, String, int?) lerPost(String bruto) {
  final i = bruto.indexOf(_sep);
  if (i < 0) return ('', _cortar(bruto, maxTextoPost), null);
  final nome = _cortar(bruto.substring(0, i), maxNomeAutor);
  final resto = bruto.substring(i + 1);
  final j = resto.indexOf(_sep);
  if (j > 0) {
    final h = hlcDeTexto(resto.substring(0, j));
    if (h != null) return (nome, _cortar(resto.substring(j + 1), maxTextoPost), h);
  }
  return (nome, _cortar(resto, maxTextoPost), null);
}

/// "@marina_0001": nome sem acento + fim do ID (igual ao aplicativo).
String arroba(String nome, int id) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  var primeiro = nome.trim().toLowerCase().split(RegExp(r'\s+')).first;
  primeiro = String.fromCharCodes([
    for (final c in primeiro.runes)
      if (de.contains(String.fromCharCode(c))) para.codeUnitAt(de.indexOf(String.fromCharCode(c))) else c
  ]).replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (primeiro.isEmpty) primeiro = 'usuario';
  return '@${primeiro}_${hex8(id).substring(4).toLowerCase()}';
}

String hex8(int v) => v.toRadixString(16).toUpperCase().padLeft(8, '0');

/// Uma linha da linha do tempo, como os agentes a enxergam.
class Linha {
  Linha({
    required this.autor,
    required this.nome,
    required this.texto,
    required this.quando,
    required this.humano,
    this.midia,
    this.caminhoMidia,
    this.tipoMidia,
    this.aguardandoMidia = false,
  });

  /// "@usuario_1234", para o agente poder citar a pessoa.
  String get arrobaDoAutor => arroba(nome, autor);
  String get chave => '${hex8(autor)}@${quando.microsecondsSinceEpoch}';
  final int autor;
  final String nome;
  final String texto; // vazio se for só mídia
  final DateTime quando;
  final bool humano; // pessoa real (não é um agente)

  /// Descrição da mídia: conhecida para as dos agentes, genérica para as de pessoas.
  String? midia;

  /// Arquivo baixado (só de pessoas), para o agente olhar a imagem.
  String? caminhoMidia;
  String? tipoMidia; // 'foto' | 'video'

  /// A mídia de uma pessoa ainda está sendo baixada: os agentes esperam para ver.
  bool aguardandoMidia = false;

  String paraPrompt() {
    final h = '${quando.hour.toString().padLeft(2, '0')}:${quando.minute.toString().padLeft(2, '0')}';
    final quem = humano ? '$nome ($arrobaDoAutor, pessoa real)' : '$nome ($arrobaDoAutor)';
    final m = midia == null ? '' : ' [${tipoMidia == 'video' ? 'vídeo' : 'foto'}: $midia]';
    return '[$h] $quem: $texto$m'.trim();
  }
}

class Historico {
  final List<Linha> linhas = [];
  final _vistos = <String>{};

  /// false se já conhecia (mensagem repetida pelos nós).
  bool adicionar(String chave, Linha l) {
    if (!_vistos.add(chave)) return false;
    linhas.add(l);
    if (linhas.length > 200) linhas.removeAt(0);
    return true;
  }

  bool conhece(String chave) => _vistos.contains(chave);
  void marcar(String chave) => _vistos.add(chave);

  List<Linha> recentes(int n) => linhas.length <= n ? List.of(linhas) : linhas.sublist(linhas.length - n);
}

/// Texto do primeiro `{...}` de uma resposta do modelo (que às vezes vem com cercas ```).
Map<String, dynamic>? extrairJson(String saida) {
  final a = saida.indexOf('{'), b = saida.lastIndexOf('}');
  if (a < 0 || b <= a) return null;
  try {
    final j = jsonDecode(saida.substring(a, b + 1));
    return j is Map<String, dynamic> ? j : null;
  } on Object {
    return null;
  }
}
