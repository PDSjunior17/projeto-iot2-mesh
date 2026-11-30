// Dados do feed: posts, perfil e configurações. Tudo num único arquivo JSON.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:characters/characters.dart';

/// Grupo público único: todo mundo que instala o aplicativo entra nele.
const int idGrupoFeed = 0x00000001;

/// Limites de texto de um post (caracteres).
const int maxTextoPost = 280;
const int maxNomeAutor = 24;

/// Quantos posts ficam guardados no aparelho (os mais antigos saem, com a mídia).
const int maxPostsGuardados = 400;

String hex8(int v) => v.toRadixString(16).toUpperCase().padLeft(8, '0');
String paraHex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
Uint8List deHex(String h) =>
    Uint8List.fromList([for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);

// ------------------------------------------------------------ formato do post

const _sep = '\u001F';

String _cortarChars(String s, int max) => s.characters.take(max).toString();

// ---- relógio lógico híbrido (HLC)
//
// Cada post leva um número em milissegundos que serve de hora de envio E de chave de
// ordem. Quem envia usa max(relógio do aparelho, maior número já visto + 1). Assim:
//   - uma resposta sempre fica depois do post que ela responde, mesmo que o relógio
//     de um dos celulares esteja atrasado alguns segundos ou minutos;
//   - dois posts do mesmo aparelho nunca empatam (milissegundo + contador);
//   - todos os aparelhos chegam à mesma ordem, na hora que for a sincronização.
// Em base 36, 8 caracteres. Versões antigas mandavam segundos (6 caracteres): ainda são lidas.

const int _inicio2024 = 1704067200000;

/// Quanto o relógio de quem enviou pode estar adiantado antes de ser ignorado.
const Duration toleranciaRelogio = Duration(minutes: 2);

String hlcParaTexto(int ms) => ms.toRadixString(36);

/// Lê um número de ordem/hora; null se não for (menor que 2024, ou formato desconhecido).
/// Um número adiantado demais em relação ao relógio daqui vira "agora" (não deixa um
/// relógio errado puxar o de todo mundo para o futuro).
int? hlcDeTexto(String t, {int? agoraMs}) {
  if (t.length < 6 || t.length > 9) return null;
  final v = int.tryParse(t, radix: 36);
  if (v == null) return null;
  final ms = t.length <= 7 ? v * 1000 : v; // 6-7 caracteres = formato antigo, em segundos
  if (ms < _inicio2024) return null;
  final agora = agoraMs ?? DateTime.now().millisecondsSinceEpoch;
  return ms > agora + toleranciaRelogio.inMilliseconds ? agora : ms;
}

/// O relógio lógico deste aparelho.
class RelogioLogico {
  RelogioLogico([this.ultimo = 0]);
  int ultimo;

  /// Número para um post que EU vou enviar: nunca igual nem menor que um já visto.
  int proximo({int? agoraMs}) {
    final agora = agoraMs ?? DateTime.now().millisecondsSinceEpoch;
    ultimo = agora > ultimo ? agora : ultimo + 1;
    return ultimo;
  }

  /// Um post de outro aparelho chegou com o número [visto].
  void ver(int visto) {
    if (visto > ultimo) ultimo = visto;
  }
}

/// Nome do arquivo de uma foto/vídeo: o número de ordem + a extensão (`lq3xk9ab.jpg`).
/// O nome é o único campo livre do aviso de arquivo (15 bytes).
String nomeDeMidia(int hlc, String ext) => '${hlcParaTexto(hlc)}.$ext';

int? hlcDoNomeDeMidia(String nome, {int? agoraMs}) {
  final m = RegExp(r'^([0-9a-z]{6,9})\.[a-z0-9]{2,4}$').firstMatch(nome);
  return m == null ? null : hlcDeTexto(m.group(1)!, agoraMs: agoraMs);
}

/// A foto de perfil também viaja como aviso de arquivo, com nome `a` + número + `.jpg`
/// (`alq3xk9ab.jpg`); o aplicativo guarda como foto do autor e não mostra como post.
String nomeDeAvatar(int hlc) => 'a${hlcParaTexto(hlc)}.jpg';

int? hlcDoNomeDeAvatar(String nome, {int? agoraMs}) {
  final m = RegExp(r'^a([0-9a-z]{8,9})\.jpg$').firstMatch(nome);
  return m == null ? null : hlcDeTexto(m.group(1)!, agoraMs: agoraMs);
}

/// Marca de controle: o que vem depois de `RS` no texto de um post não é um post comum.
/// `RS` (U+001E) separa os campos de um evento; `US` (U+001F) separa nome, número e corpo.
const _rs = '\u001E';

/// Tamanho máximo do corpo bruto (um comentário leva ainda a referência do post).
const int _maxCorpo = 700;

String _montar(String nome, int hlc, String corpo) =>
    '${_cortarChars(nome.replaceAll(_sep, ' ').trim(), maxNomeAutor)}$_sep${hlcParaTexto(hlc)}$_sep$corpo';

/// O que viaja no grupo: `nome␟número␟texto`. O nome vai junto porque o grupo é aberto
/// e ninguém tem o contato de ninguém.
String codificarPost(String nome, String texto, int hlc) => _montar(nome, hlc, _cortarChars(texto.trim(), maxTextoPost));

/// Legenda de uma foto/vídeo: igual a um post, mas marcada para o receptor juntá-la à mídia
/// que vem logo depois (número de ordem da mídia = o da legenda + 1).
String codificarLegenda(String nome, String texto, int hlc) =>
    _montar(nome, hlc, '${_rs}a${_cortarChars(texto.trim(), maxTextoPost)}');

/// Referência estável de um post (ou comentário): quem escreveu e o número de ordem dele.
String refDe(int autor, int hlc) => '${hex8(autor)}:${hlcParaTexto(hlc)}';

final _reRef = RegExp(r'^[0-9A-F]{8}:[0-9a-z]{8,9}$');
bool refValida(String r) => _reRef.hasMatch(r);

String codificarComentario(String nome, String ref, String texto, int hlc) =>
    _montar(nome, hlc, '${_rs}c$ref$_rs${_cortarChars(texto.trim(), maxTextoPost)}');

String codificarCurtida(String nome, String ref, bool curtiu, int hlc) => _montar(nome, hlc, '$_rs${curtiu ? 'l' : 'd'}$ref');

/// Comando de moderação já assinado: `RS x <letra> RS <alvo> RS <assinatura>`.
String codificarModeracao(String letra, String alvo, String assinatura, int hlc) =>
    _montar('Moderação', hlc, '${_rs}x$letra$_rs$alvo$_rs$assinatura');

enum TipoEvento { post, legenda, comentario, curtir, descurtir, moderacao }

class Evento {
  const Evento(this.tipo, {this.nome = '', this.hlc, this.texto = '', this.ref = '', this.letra = '', this.assinatura = ''});
  final TipoEvento tipo;
  final String nome;
  final int? hlc;
  final String texto;

  /// Post comentado/curtido, ou o alvo de um comando de moderação.
  final String ref;
  final String letra, assinatura;
}

/// Lê o que veio no grupo. Aceita também o formato sem número (`nome␟texto`) e texto solto
/// (sem nome); nesses casos o número de ordem vem null. Evento desconhecido/mal formado vira null.
Evento? lerEvento(String bruto, {int? agoraMs}) {
  final i = bruto.indexOf(_sep);
  if (i < 0) return Evento(TipoEvento.post, texto: _cortarChars(bruto, maxTextoPost));
  final nome = _cortarChars(bruto.substring(0, i), maxNomeAutor);
  var resto = bruto.substring(i + 1);
  int? h;
  final j = resto.indexOf(_sep);
  if (j > 0) {
    h = hlcDeTexto(resto.substring(0, j), agoraMs: agoraMs);
    if (h != null) resto = resto.substring(j + 1);
  }
  if (resto.length > _maxCorpo) resto = _cortarChars(resto, _maxCorpo);
  if (!resto.startsWith(_rs)) return Evento(TipoEvento.post, nome: nome, hlc: h, texto: _cortarChars(resto, maxTextoPost));
  if (resto.length < 2 || h == null) return null;
  final t = resto[1];
  final corpo = resto.substring(2);
  switch (t) {
    case 'a':
      return Evento(TipoEvento.legenda, nome: nome, hlc: h, texto: _cortarChars(corpo, maxTextoPost));
    case 'c':
      final k = corpo.indexOf(_rs);
      if (k < 0 || !refValida(corpo.substring(0, k))) return null;
      return Evento(TipoEvento.comentario,
          nome: nome, hlc: h, ref: corpo.substring(0, k), texto: _cortarChars(corpo.substring(k + 1), maxTextoPost));
    case 'l':
    case 'd':
      if (!refValida(corpo)) return null;
      return Evento(t == 'l' ? TipoEvento.curtir : TipoEvento.descurtir, nome: nome, hlc: h, ref: corpo);
    case 'x':
      final partes = corpo.split(_rs);
      if (partes.length != 3 || partes[0].length != 1) return null;
      return Evento(TipoEvento.moderacao, nome: nome, hlc: h, letra: partes[0], ref: partes[1], assinatura: partes[2]);
  }
  return null;
}

/// (nome, texto, número de ordem) de um post comum; null se for outro tipo de evento.
(String, String, int?)? lerPost(String bruto, {int? agoraMs}) {
  final e = lerEvento(bruto, agoraMs: agoraMs);
  return e == null || e.tipo != TipoEvento.post ? null : (e.nome, e.texto, e.hlc);
}

/// "@marina_0001": o nome do autor sem acento e o fim do ID, para citar alguém.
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

// ------------------------------------------------------------------- posts

/// Caminho da mensagem que eu publiquei: fila (sem nó) → enviada → aceita pelo nó.
enum Estado { fila, enviada, aceita, erro }

/// Situação da mídia de um post: aguardando internet → baixando → pronta.
enum Midia { nenhuma, pendente, baixando, pronta, erro }

class Post {
  Post({
    required this.autor,
    required this.nomeAutor,
    required this.texto,
    required this.quando,
    required this.minha,
    this.msgId = 0,
    this.estado = Estado.aceita,
    this.arquivo,
    this.nomeArquivo,
    this.caminhoArquivo,
    this.midia = Midia.nenhuma,
    this.tentativas = 0,
    this.proximaTentativa,
    this.erroMidia,
    this.legendaEnviada = false,
  });

  final int autor;
  String nomeAutor;
  String texto;
  /// Hora de envio = número de ordem do relógio lógico (ver RelogioLogico), em milissegundos.
  final DateTime quando;
  final bool minha;
  int msgId; // 0 enquanto está na fila
  Estado estado;

  /// Referência do anexo no servidor de arquivos (hex), se houver.
  final String? arquivo;
  final String? nomeArquivo;

  /// Onde o anexo está neste aparelho (já baixado, ou o enviado por mim).
  String? caminhoArquivo;
  Midia midia;
  int tentativas;
  DateTime? proximaTentativa;
  String? erroMidia;

  /// Só nos meus posts com mídia e legenda: a legenda já saiu (a mídia vai depois).
  bool legendaEnviada;

  /// Referência para comentários e curtidas.
  String get ref => refDe(autor, hlc);

  int get hlc => quando.millisecondsSinceEpoch;
  bool get temMidia => arquivo != null;
  bool get soMidia => temMidia && texto.isEmpty;

  /// Identifica o post na rede: o mesmo remetente e msgId nunca se repetem.
  String get chave => '${hex8(autor)}:${hex8(msgId)}';

  Map<String, dynamic> paraJson() => {
        'autor': autor,
        'nomeAutor': nomeAutor,
        'texto': texto,
        'quando': quando.millisecondsSinceEpoch,
        'minha': minha,
        'msgId': msgId,
        'estado': estado.index,
        'arquivo': ?arquivo,
        'nomeArquivo': ?nomeArquivo,
        'caminhoArquivo': ?caminhoArquivo,
        'midia': midia.index,
        'tentativas': tentativas,
        'proximaTentativa': ?proximaTentativa?.millisecondsSinceEpoch,
        'erroMidia': ?erroMidia,
        'legendaEnviada': legendaEnviada,
      };

  static Post deJson(Map<String, dynamic> j) => Post(
        autor: j['autor'],
        nomeAutor: j['nomeAutor'] ?? '',
        texto: j['texto'] ?? '',
        quando: DateTime.fromMillisecondsSinceEpoch(j['quando']),
        minha: j['minha'] ?? false,
        msgId: j['msgId'] ?? 0,
        estado: Estado.values[j['estado'] ?? Estado.aceita.index],
        arquivo: j['arquivo'],
        nomeArquivo: j['nomeArquivo'],
        caminhoArquivo: j['caminhoArquivo'],
        midia: Midia.values[j['midia'] ?? 0],
        tentativas: j['tentativas'] ?? 0,
        proximaTentativa: j['proximaTentativa'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['proximaTentativa']),
        erroMidia: j['erroMidia'],
        legendaEnviada: j['legendaEnviada'] ?? false,
      );
}

// ------------------------------------------------------------------- comentários

class Comentario {
  Comentario({
    required this.autor,
    required this.nomeAutor,
    required this.texto,
    required this.quando,
    required this.ref,
    required this.minha,
    this.msgId = 0,
    this.estado = Estado.aceita,
  });

  final int autor;
  String nomeAutor;
  final String texto;
  final DateTime quando;

  /// Post comentado.
  final String ref;
  final bool minha;
  int msgId;
  Estado estado;

  int get hlc => quando.millisecondsSinceEpoch;

  /// Referência do próprio comentário (para a moderação apagar).
  String get chave => refDe(autor, hlc);

  Map<String, dynamic> paraJson() => {
        'autor': autor,
        'nomeAutor': nomeAutor,
        'texto': texto,
        'quando': hlc,
        'ref': ref,
        'minha': minha,
        'msgId': msgId,
        'estado': estado.index,
      };

  static Comentario deJson(Map<String, dynamic> j) => Comentario(
        autor: j['autor'],
        nomeAutor: j['nomeAutor'] ?? '',
        texto: j['texto'] ?? '',
        quando: DateTime.fromMillisecondsSinceEpoch(j['quando']),
        ref: j['ref'],
        minha: j['minha'] ?? false,
        msgId: j['msgId'] ?? 0,
        estado: Estado.values[j['estado'] ?? Estado.aceita.index],
      );
}

// ------------------------------------------------------------------- fotos de perfil

/// Foto de perfil de outro usuário: o aviso chegou pelo grupo, o arquivo vem do servidor.
class AvatarInfo {
  AvatarInfo({
    required this.ref,
    required this.hlc,
    this.caminho,
    this.midia = Midia.pendente,
    this.tentativas = 0,
    this.proximaTentativa,
  });

  /// Referência do arquivo (hex), como nas mídias dos posts.
  String ref;

  /// Número de ordem do aviso: um aviso mais novo substitui o mais antigo.
  int hlc;
  String? caminho;
  Midia midia;
  int tentativas;
  DateTime? proximaTentativa;

  Map<String, dynamic> paraJson() => {
        'ref': ref,
        'hlc': hlc,
        'caminho': ?caminho,
        'midia': midia.index,
        'tentativas': tentativas,
        'proximaTentativa': ?proximaTentativa?.millisecondsSinceEpoch,
      };

  static AvatarInfo deJson(Map<String, dynamic> j) => AvatarInfo(
        ref: j['ref'],
        hlc: j['hlc'] ?? 0,
        caminho: j['caminho'],
        midia: Midia.values[j['midia'] ?? 1],
        tentativas: j['tentativas'] ?? 0,
        proximaTentativa: j['proximaTentativa'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['proximaTentativa']),
      );
}

// ------------------------------------------------------------------- dados

class Dados {
  String meuNome = '';
  String? chavePrivada; // hex; gerada no primeiro uso
  String? ultimoNo;

  /// Servidor de arquivos: preenchido pela descoberta (MQTT) ou à mão.
  String servidorArquivos = '';
  String tokenArquivos = '';

  /// Descoberta do servidor de arquivos por MQTT (mensagem retida).
  String mqttServidor = 'e117f24a.ala.us-east-1.emqxsl.com';
  int mqttPorta = 8883;
  String mqttUsuario = '';
  String mqttSenha = '';
  String redeNome = 'campus';

  /// Baixar mídia só no Wi-Fi (poupa o plano de dados).
  bool somenteWifi = false;

  /// Autores escondidos neste aparelho.
  final Set<int> ocultos = {};

  /// Último nome conhecido de cada autor (as fotos e vídeos chegam sem nome).
  final Map<int, String> nomes = {};
  final List<Post> posts = [];

  /// Maior número de ordem visto ou enviado (relógio lógico).
  int relogio = 0;

  /// Fotos de perfil dos outros usuários.
  final Map<int, AvatarInfo> avatares = {};

  final List<Comentario> comentarios = [];

  /// Curtidas: post → autor → [número de ordem, 1 se curtiu / 0 se desfez]. Vale o mais novo.
  final Map<String, Map<int, List<int>>> curtidas = {};

  /// Posts em que a minha curtida (ou o desfazer) ainda não foi enviada.
  final Set<String> curtidasPendentes = {};

  /// Legendas que chegaram antes da mídia: `autor:número` → texto.
  final Map<String, String> legendas = {};

  // ---- moderação (comandos assinados pelo moderador)

  /// Posts e comentários apagados para todos (referências).
  final Set<String> apagados = {};

  /// Usuários bloqueados: ID → [número de ordem do comando, 1 bloqueado / 0 liberado].
  final Map<int, List<int>> bloqueios = {};

  /// Comandos que eu (moderador) emiti, para reenviar: [{letra, alvo, assinatura, hlc, msgId}].
  final List<Map<String, dynamic>> sancoesEmitidas = [];

  /// Chave do moderador (semente Ed25519 em hex): só existe no aplicativo administrativo.
  String? sementeModerador;

  bool bloqueado(int id) => bloqueios[id]?[1] == 1;

  /// Minha foto: arquivo neste aparelho, referência no servidor (depois de enviada) e
  /// quando o aviso foi para o grupo pela última vez (ms).
  String? meuAvatar;
  String? meuAvatarRef;
  int meuAvatarAnunciadoEm = 0;

  Map<String, dynamic> paraJson() => {
        'versao': 1,
        'meuNome': meuNome,
        'chavePrivada': chavePrivada,
        'ultimoNo': ultimoNo,
        'servidorArquivos': servidorArquivos,
        'tokenArquivos': tokenArquivos,
        'mqttServidor': mqttServidor,
        'mqttPorta': mqttPorta,
        'mqttUsuario': mqttUsuario,
        'mqttSenha': mqttSenha,
        'redeNome': redeNome,
        'somenteWifi': somenteWifi,
        'ocultos': ocultos.toList(),
        'nomes': {for (final e in nomes.entries) '${e.key}': e.value},
        'posts': [for (final p in posts) p.paraJson()],
        'relogio': relogio,
        'avatares': {for (final e in avatares.entries) '${e.key}': e.value.paraJson()},
        'meuAvatar': meuAvatar,
        'meuAvatarRef': meuAvatarRef,
        'meuAvatarAnunciadoEm': meuAvatarAnunciadoEm,
        'comentarios': [for (final c in comentarios) c.paraJson()],
        'curtidas': {
          for (final e in curtidas.entries) e.key: {for (final x in e.value.entries) '${x.key}': x.value}
        },
        'curtidasPendentes': curtidasPendentes.toList(),
        'legendas': legendas,
        'apagados': apagados.toList(),
        'bloqueios': {for (final e in bloqueios.entries) '${e.key}': e.value},
        'sancoesEmitidas': sancoesEmitidas,
        'sementeModerador': sementeModerador,
      };

  static Dados deJson(Map<String, dynamic> j) {
    final d = Dados()
      ..meuNome = j['meuNome'] ?? ''
      ..chavePrivada = j['chavePrivada']
      ..ultimoNo = j['ultimoNo']
      ..servidorArquivos = j['servidorArquivos'] ?? ''
      ..tokenArquivos = j['tokenArquivos'] ?? ''
      ..mqttServidor = j['mqttServidor'] ?? 'e117f24a.ala.us-east-1.emqxsl.com'
      ..mqttPorta = j['mqttPorta'] ?? 8883
      ..mqttUsuario = j['mqttUsuario'] ?? ''
      ..mqttSenha = j['mqttSenha'] ?? ''
      ..redeNome = j['redeNome'] ?? 'campus'
      ..somenteWifi = j['somenteWifi'] ?? false
      ..relogio = j['relogio'] ?? 0
      ..meuAvatar = j['meuAvatar']
      ..meuAvatarRef = j['meuAvatarRef']
      ..meuAvatarAnunciadoEm = j['meuAvatarAnunciadoEm'] ?? 0
      ..sementeModerador = j['sementeModerador'];
    (j['avatares'] as Map<String, dynamic>? ?? {}).forEach((k, v) => d.avatares[int.parse(k)] = AvatarInfo.deJson(v));
    d.ocultos.addAll([for (final v in (j['ocultos'] as List? ?? [])) v as int]);
    (j['nomes'] as Map<String, dynamic>? ?? {}).forEach((k, v) => d.nomes[int.parse(k)] = v as String);
    for (final p in (j['posts'] as List? ?? [])) {
      d.posts.add(Post.deJson(p));
    }
    for (final c in (j['comentarios'] as List? ?? [])) {
      d.comentarios.add(Comentario.deJson(c));
    }
    (j['curtidas'] as Map<String, dynamic>? ?? {}).forEach((ref, m) {
      d.curtidas[ref] = {
        for (final e in (m as Map<String, dynamic>).entries) int.parse(e.key): [for (final v in e.value as List) v as int]
      };
    });
    d.curtidasPendentes.addAll([for (final v in (j['curtidasPendentes'] as List? ?? [])) v as String]);
    (j['legendas'] as Map<String, dynamic>? ?? {}).forEach((k, v) => d.legendas[k] = v as String);
    d.apagados.addAll([for (final v in (j['apagados'] as List? ?? [])) v as String]);
    (j['bloqueios'] as Map<String, dynamic>? ?? {}).forEach((k, v) => d.bloqueios[int.parse(k)] = [for (final x in v as List) x as int]);
    for (final m in (j['sancoesEmitidas'] as List? ?? [])) {
      d.sancoesEmitidas.add(Map<String, dynamic>.from(m as Map));
    }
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
