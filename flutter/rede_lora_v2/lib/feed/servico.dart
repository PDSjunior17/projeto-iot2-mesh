// O coração do feed: liga ao nó, publica no grupo público, guarda os posts e
// baixa sozinho as fotos e vídeos assim que há internet.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';
import 'package:rede_lora/rede_lora.dart';

import '../comum/arquivos.dart';
import '../comum/identidade.dart';
import '../comum/rede.dart';
import 'externos.dart';
import 'moderacao.dart';
import 'modelo.dart';
import 'servidor_http.dart';

typedef FabricaServidor = ServidorArquivos Function(String url, String token);

ServidorArquivos _servidorPadrao(String url, String token) => ServidorResiliente(url, token: token);

class ServicoFeed extends ChangeNotifier {
  ServicoFeed(
    this.rede,
    this.armazenamento, {
    required this.pastaArquivos,
    required this.identidade,
    Conectividade? conectividade,
    CompressorMidia? compressor,
    Descoberta? descoberta,
    FabricaServidor? fabricaServidor,
    this.verificarServidor = servidorRespondeResiliente,
    this.chaveModerador = chavePublicaModerador,
  })  : conectividade = conectividade ?? ConectividadeReal(),
        compressor = compressor ?? CompressorReal(),
        descoberta = descoberta ?? DescobertaMqtt(),
        fabricaServidor = fabricaServidor ?? _servidorPadrao;

  final Rede rede;
  final Armazenamento armazenamento;
  final String pastaArquivos;
  final Identidade identidade;
  final Conectividade conectividade;
  final CompressorMidia compressor;
  final Descoberta descoberta;
  final FabricaServidor fabricaServidor;
  final Future<bool> Function(String url) verificarServidor;

  /// Chave pública (hex) que confere os comandos do moderador.
  final String chaveModerador;

  Dados dados = Dados();
  ParDeChaves? chaves;
  bool pronto = false;
  bool conectando = false;
  TipoInternet internet = TipoInternet.nenhuma;
  String? avisoDescoberta;
  final List<StreamSubscription> _subs = [];
  Timer? _relogio, _relogioMidia;
  bool _gravando = false, _gravarDeNovo = false, _enviandoFila = false, _baixando = false, _fechado = false;
  DateTime? _baixandoDesde;
  bool _avatarOcupado = false;
  final RelogioLogico _hlc = RelogioLogico();

  int get meuId => chaves?.id ?? 0;
  bool get conectado => rede.conectado;
  String? get nomeDoNo => rede.nomeDoNo;
  bool get temServidor => dados.servidorArquivos.isNotEmpty;
  bool get temInternet => internet != TipoInternet.nenhuma;
  bool get descobertaLigada => descoberta.conectada;

  /// Posts visíveis, do mais novo para o mais antigo. A ordem vem do relógio lógico do
  /// post (não da chegada nem do relógio deste aparelho), então é a mesma em todos os
  /// aparelhos. Empate (só entre aparelhos diferentes): pelo autor e pelo ID da mensagem.
  List<Post> get feed {
    final indice = <Post, int>{};
    final lista = <Post>[];
    for (var i = 0; i < dados.posts.length; i++) {
      final p = dados.posts[i];
      if (!_escondido(p.autor, p.ref) && (!dados.ocultos.contains(p.autor) || p.minha)) {
        indice[p] = i;
        lista.add(p);
      }
    }
    lista.sort((a, b) {
      var c = b.hlc.compareTo(a.hlc);
      if (c == 0) c = b.autor.compareTo(a.autor);
      if (c == 0) c = b.msgId.compareTo(a.msgId);
      return c != 0 ? c : indice[b]!.compareTo(indice[a]!);
    });
    return lista;
  }

  /// Apagado pelo moderador ou de um usuário bloqueado: nunca aparece.
  bool _escondido(int autor, String ref) => dados.apagados.contains(ref) || dados.bloqueado(autor);

  // ------------------------------------------------------------ comentários e curtidas

  /// Comentários de um post, do mais antigo para o mais novo (como numa conversa).
  List<Comentario> comentariosDe(String ref) {
    final l = [
      for (final c in dados.comentarios)
        if (c.ref == ref && !_escondido(c.autor, c.chave) && (!dados.ocultos.contains(c.autor) || c.minha)) c
    ];
    l.sort((a, b) {
      var r = a.hlc.compareTo(b.hlc);
      if (r == 0) r = a.autor.compareTo(b.autor);
      return r;
    });
    return l;
  }

  int numComentarios(String ref) => comentariosDe(ref).length;

  /// Quantas pessoas curtiram (as bloqueadas não contam).
  int numCurtidas(String ref) {
    final m = dados.curtidas[ref];
    if (m == null) return 0;
    return m.entries.where((e) => e.value[1] == 1 && !dados.bloqueado(e.key)).length;
  }

  bool curtiu(String ref) => dados.curtidas[ref]?[meuId]?[1] == 1;

  int get midiasPendentes => dados.posts.where((p) => p.midia == Midia.pendente || p.midia == Midia.baixando || p.midia == Midia.erro).length;

  String nomeDe(Post p) {
    if (p.minha) return dados.meuNome.isEmpty ? 'Você' : dados.meuNome;
    final n = p.nomeAutor.isNotEmpty ? p.nomeAutor : dados.nomes[p.autor];
    return n == null || n.isEmpty ? 'ID ${hex8(p.autor).substring(4)}' : n;
  }

  // ------------------------------------------------------------------ início

  Future<void> iniciar({bool conectarSozinho = true}) async {
    dados = lerDados(await armazenamento.ler());
    _hlc.ultimo = dados.relogio;
    for (final p in dados.posts) {
      _hlc.ver(p.hlc);
    }
    for (final c in dados.comentarios) {
      _hlc.ver(c.hlc);
    }
    _aplicarPadroesDeCompilacao();
    chaves = await identidade.obter();
    await rede.definirIdentidade(chaves!);
    await rede.entrarEmGrupo(idGrupoFeed); // todo mundo entra no grupo ao abrir o aplicativo
    // Mídia que ficou "baixando" quando o aplicativo foi fechado volta para a fila.
    for (final p in dados.posts) {
      if (p.midia == Midia.baixando) p.midia = Midia.pendente;
    }
    for (final a in dados.avatares.values) {
      if (a.midia == Midia.baixando) a.midia = Midia.pendente;
    }
    _subs.addAll([
      rede.mensagens.listen(_aoReceber),
      rede.aceitas.listen(_aoAceitar),
      rede.erros.listen((e) {
        if (e.$1 == 3) _mudarEstado(e.$2, Estado.erro);
      }),
      rede.conexao.listen((ok) {
        notifyListeners();
        if (ok) {
          _enviarFila();
          unawaited(_tarefasDeAvatar());
        }
      }),
      conectividade.mudancas.listen(_aoMudarInternet),
      descoberta.anuncios.listen(_aoAnunciar),
    ]);
    internet = await conectividade.agora();
    pronto = true;
    notifyListeners();
    if (conectarSozinho) {
      unawaited(_tentarConectar());
      _relogio = Timer.periodic(const Duration(seconds: 12), (_) => _tentarConectar());
    }
    _relogioMidia = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_processarMidias());
      unawaited(_tarefasDeAvatar());
    });
    unawaited(_ligarDescoberta());
    unawaited(_processarMidias());
    unawaited(_tarefasDeAvatar());
  }

  /// Usuário e senha do MQTT podem vir embutidos na compilação (--dart-define).
  void _aplicarPadroesDeCompilacao() {
    const u = String.fromEnvironment('MQTT_USUARIO');
    const senha = String.fromEnvironment('MQTT_SENHA');
    const host = String.fromEnvironment('MQTT_SERVIDOR');
    const rede = String.fromEnvironment('REDE');
    if (dados.mqttUsuario.isNotEmpty || u.isEmpty) return;
    dados.mqttUsuario = u;
    dados.mqttSenha = senha;
    if (host.isNotEmpty) dados.mqttServidor = host;
    if (rede.isNotEmpty) dados.redeNome = rede;
  }

  @override
  void dispose() {
    _fechado = true;
    _relogio?.cancel();
    _relogioMidia?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    unawaited(descoberta.parar());
    super.dispose();
  }

  // ---------------------------------------------------------------- conexão

  Future<void> _tentarConectar() async {
    if (_fechado || conectando || rede.conectado) return;
    conectando = true;
    notifyListeners();
    try {
      final no = await rede.conectar(preferido: dados.ultimoNo);
      if (no != null && dados.ultimoNo == null) {
        dados.ultimoNo = no;
        unawaited(_gravar());
      }
    } on Object {
      // sem Bluetooth, nó fora de alcance...: tenta de novo no próximo ciclo
    } finally {
      conectando = false;
      if (!_fechado) notifyListeners();
    }
    if (rede.conectado) unawaited(_enviarFila());
  }

  Future<void> reconectar({bool esquecerPreferido = false}) async {
    if (esquecerPreferido) dados.ultimoNo = null;
    if (rede.conectado) await rede.desconectar();
    await _tentarConectar();
  }

  void _aoMudarInternet(TipoInternet novo) {
    final tinha = temInternet;
    internet = novo;
    notifyListeners();
    if (temInternet) {
      if (!tinha) unawaited(_ligarDescoberta());
      unawaited(_processarMidias(ignorarEspera: true)); // chegou internet: baixa o que estava esperando
    }
  }

  // ------------------------------------------------------------- descoberta

  ConfigMqtt get _configMqtt =>
      ConfigMqtt(dados.mqttServidor, dados.mqttPorta, dados.mqttUsuario, dados.mqttSenha, dados.redeNome);

  Future<void> _ligarDescoberta() async {
    if (_fechado || !temInternet || descoberta.conectada || !_configMqtt.completa) return;
    try {
      await descoberta.iniciar(_configMqtt);
      avisoDescoberta = null;
    } on Object catch (e) {
      avisoDescoberta = 'Não foi possível conectar ao servidor de descoberta: $e';
    }
    if (!_fechado) notifyListeners();
  }

  Future<void> _aoAnunciar(AnuncioServidor a) async {
    if (a.url == dados.servidorArquivos && a.token == dados.tokenArquivos) return;
    if (!await verificarServidor(a.url)) {
      avisoDescoberta = 'O servidor anunciado (${a.url}) não respondeu.';
      notifyListeners();
      return;
    }
    dados.servidorArquivos = a.url;
    dados.tokenArquivos = a.token;
    avisoDescoberta = null;
    notifyListeners();
    await _gravar();
    unawaited(_processarMidias(ignorarEspera: true));
  }

  /// Aplica as configurações novas de MQTT (reconecta a descoberta).
  Future<void> salvarMqtt({String? servidor, int? porta, String? usuario, String? senha, String? rede}) async {
    if (servidor != null) dados.mqttServidor = servidor.trim();
    if (porta != null) dados.mqttPorta = porta;
    if (usuario != null) dados.mqttUsuario = usuario.trim();
    if (senha != null) dados.mqttSenha = senha;
    if (rede != null) dados.redeNome = rede.trim();
    await _gravar();
    await descoberta.parar();
    notifyListeners();
    await _ligarDescoberta();
  }

  Future<void> salvarPerfil({String? nome, String? servidor, String? token, bool? somenteWifi}) async {
    if (nome != null) dados.meuNome = nome.trim();
    if (servidor != null) dados.servidorArquivos = servidor.trim().replaceAll(RegExp(r'/+$'), '');
    if (token != null) dados.tokenArquivos = token.trim();
    if (somenteWifi != null) dados.somenteWifi = somenteWifi;
    await _gravar();
    notifyListeners();
    if (servidor != null || somenteWifi != null) unawaited(_processarMidias(ignorarEspera: true));
  }

  Future<void> ocultarAutor(int id) async {
    dados.ocultos.add(id);
    await _gravar();
    notifyListeners();
  }

  Future<void> mostrarAutor(int id) async {
    dados.ocultos.remove(id);
    await _gravar();
    notifyListeners();
  }

  String nomeDoAutor(int id) => dados.nomes[id] ?? 'ID ${hex8(id).substring(4)}';

  // ------------------------------------------------------------------ envio

  /// Publica um post. Com [anexo], a foto/vídeo é comprimida, cifrada e enviada
  /// ao servidor (precisa de internet); pela rede LoRa segue só o aviso.
  /// [aoProgresso] recebe uma etapa legível para a tela.
  Future<MidiaPronta?> publicar(String texto, {String? anexo, void Function(String)? aoProgresso}) async {
    texto = texto.trim();
    if (texto.isEmpty && anexo == null) return null;
    if (dados.meuNome.trim().isEmpty) throw StateError('Escolha um nome no seu perfil antes de publicar.');
    MidiaPronta? midia;
    ReferenciaArquivo? ref;
    String? copia;
    String ext = 'jpg';
    if (anexo != null) {
      if (!temServidor) throw StateError('Ainda não há servidor de arquivos: espere a descoberta ou configure no perfil.');
      if (!temInternet) throw StateError('Enviar foto ou vídeo precisa de internet.');
      aoProgresso?.call('Comprimindo…');
      midia = await compressor.comprimir(anexo);
      aoProgresso?.call('Enviando ao servidor…');
      final e = extensaoDe(midia.caminho);
      ext = tipoDe(midia.caminho) == TipoArquivo.video ? 'mp4' : (e.isEmpty || e.length > 4 ? 'jpg' : e);
      ref = await fabricaServidor(dados.servidorArquivos, dados.tokenArquivos).enviar('arquivo.$ext', await File(midia.caminho).readAsBytes());
      copia = await _guardarCopia(midia.caminho, ref);
    }
    // O número de ordem só é tirado agora, depois do envio: um post demorado não deve
    // ficar "no passado" em relação ao que chegou enquanto a foto subia.
    // Com mídia, o post é um só na tela e viaja em duas mensagens: a legenda (marcada) e,
    // logo depois, o aviso da mídia com o número de ordem da legenda + 1.
    var h = _hlc.proximo();
    if (ref != null) {
      if (texto.isNotEmpty) h = _hlc.proximo(); // a legenda leva h - 1 e a mídia h
      final hMidia = texto.isNotEmpty ? h + 1 : h;
      _hlc.ver(hMidia);
      h = hMidia;
      // O nome do arquivo (não faz parte do conteúdo no servidor) leva o número de ordem.
      ref = ReferenciaArquivo(multihash: ref.multihash, semente: ref.semente, nome: nomeDeMidia(h, ext));
    }
    dados.posts.add(Post(
      autor: meuId,
      nomeAutor: dados.meuNome,
      texto: texto,
      quando: DateTime.fromMillisecondsSinceEpoch(h),
      minha: true,
      estado: Estado.fila,
      arquivo: ref == null ? null : paraHex(ref.codificar()),
      nomeArquivo: ref?.nome,
      caminhoArquivo: copia,
      midia: ref == null ? Midia.nenhuma : Midia.pronta,
      legendaEnviada: texto.isEmpty,
    ));
    _aparar();
    notifyListeners();
    await _gravar();
    await _enviarFila();
    return midia;
  }

  Future<String> _guardarCopia(String origem, ReferenciaArquivo ref) async {
    final pasta = Directory(pastaArquivos);
    await pasta.create(recursive: true);
    final nome = ref.nome.isEmpty ? 'arquivo' : ref.nome.replaceAll(RegExp(r'[/\\]'), '_');
    final destino = File('${pasta.path}${Platform.pathSeparator}meu-${ref.multihashHex.substring(4, 16)}-$nome');
    await File(origem).copy(destino.path);
    return destino.path;
  }

  Future<void> _enviarFila() async {
    if (_enviandoFila || !rede.conectado) return;
    _enviandoFila = true;
    try {
      for (final p in List<Post>.of(dados.posts)) {
        if (!p.minha || p.estado != Estado.fila) continue;
        if (!rede.conectado) break;
        try {
          if (p.temMidia) {
            if (!p.legendaEnviada) {
              await rede.enviarTexto(idGrupoFeed, codificarLegenda(dados.meuNome, p.texto, p.hlc - 1), grupo: true);
              p.legendaEnviada = true;
            }
            p.msgId = await rede.enviarArquivo(idGrupoFeed, ReferenciaArquivo.ler(deHex(p.arquivo!))!, grupo: true);
          } else {
            p.msgId = await rede.enviarTexto(idGrupoFeed, codificarPost(dados.meuNome, p.texto, p.hlc), grupo: true);
          }
          p.estado = Estado.enviada;
        } on ArgumentError {
          p.estado = Estado.erro; // grande demais
        } on Object {
          break; // a conexão caiu no meio: fica na fila
        }
        notifyListeners();
      }
      for (final c in List<Comentario>.of(dados.comentarios)) {
        if (!c.minha || c.estado != Estado.fila) continue;
        if (!rede.conectado) break;
        try {
          c.msgId = await rede.enviarTexto(idGrupoFeed, codificarComentario(dados.meuNome, c.ref, c.texto, c.hlc), grupo: true);
          c.estado = Estado.enviada;
        } on ArgumentError {
          c.estado = Estado.erro;
        } on Object {
          break;
        }
        notifyListeners();
      }
      for (final ref in dados.curtidasPendentes.toList()) {
        if (!rede.conectado) break;
        final v = dados.curtidas[ref]?[meuId];
        if (v == null) {
          dados.curtidasPendentes.remove(ref);
          continue;
        }
        try {
          await rede.enviarTexto(idGrupoFeed, codificarCurtida(dados.meuNome, ref, v[1] == 1, v[0]), grupo: true);
          // Se a pessoa mudou de ideia durante o envio, a pendência continua.
          if (dados.curtidas[ref]?[meuId]?[0] == v[0]) dados.curtidasPendentes.remove(ref);
        } on Object {
          break;
        }
      }
      for (final sancao in List<Map<String, dynamic>>.of(dados.sancoesEmitidas)) {
        if (sancao['enviada'] == true) continue;
        if (!rede.conectado) break;
        try {
          await _transmitirSancao(sancao);
        } on Object {
          break;
        }
      }
    } finally {
      _enviandoFila = false;
      await _gravar();
    }
  }

  Future<void> reenviar(Post p) async {
    if (!p.minha || p.estado != Estado.erro) return;
    p.estado = Estado.fila;
    notifyListeners();
    await _enviarFila();
  }

  void _aoAceitar(int msgId) => _mudarEstado(msgId, Estado.aceita);

  void _mudarEstado(int msgId, Estado novo) {
    if (msgId == 0) return;
    for (final c in dados.comentarios.reversed) {
      if (c.minha && c.msgId == msgId) {
        if (novo == Estado.erro || novo.index > c.estado.index) c.estado = novo;
        notifyListeners();
        unawaited(_gravar());
        return;
      }
    }
    for (final p in dados.posts.reversed) {
      if (p.minha && p.msgId == msgId) {
        if (novo == Estado.erro || novo.index > p.estado.index) p.estado = novo;
        notifyListeners();
        unawaited(_gravar());
        return;
      }
    }
  }

  // ------------------------------------------------------------ recebimento

  void _aoReceber(Recebida r) {
    if (!r.grupo || r.destino != idGrupoFeed || r.ilegivel) return;
    if (r.remetente == meuId) return; // o que eu mesmo mandei
    final ref = r.arquivo;
    // Aviso de foto de perfil: não é um post.
    final hAvatar = ref == null ? null : hlcDoNomeDeAvatar(ref.nome);
    if (ref != null && hAvatar != null) {
      if (!dados.bloqueado(r.remetente)) _aoReceberAvatar(r.remetente, ref, hAvatar);
      return;
    }
    Evento? e;
    if (ref == null) {
      e = lerEvento(utf8.decode(r.dados, allowMalformed: true));
      if (e == null) return;
      if (e.hlc != null) _hlc.ver(e.hlc!);
      // Comandos do moderador valem mesmo se o remetente for qualquer um: só a assinatura conta.
      if (e.tipo == TipoEvento.moderacao) {
        unawaited(_aoReceberModeracao(e));
        return;
      }
    }
    if (dados.bloqueado(r.remetente)) return;
    if (e != null && e.nome.isNotEmpty) dados.nomes[r.remetente] = e.nome;
    switch (e?.tipo) {
      case TipoEvento.comentario:
        _aoReceberComentario(r, e!);
        return;
      case TipoEvento.curtir:
      case TipoEvento.descurtir:
        _registrarCurtida(e!.ref, r.remetente, e.hlc ?? DateTime.now().millisecondsSinceEpoch, e.tipo == TipoEvento.curtir);
        notifyListeners();
        unawaited(_gravar());
        return;
      case TipoEvento.legenda:
        _aoReceberLegenda(r.remetente, e!);
        return;
      case TipoEvento.moderacao:
        return;
      case TipoEvento.post:
      case null:
        break;
    }
    if (dados.posts.any((p) => !p.minha && p.autor == r.remetente && p.msgId == r.msgId)) return; // repetido
    var texto = e?.texto ?? '';
    final nome = e?.nome ?? '';
    if (ref == null && texto.isEmpty) return;
    // Versão sem número de ordem: vale a hora da chegada.
    var numero = ref == null ? e!.hlc : hlcDoNomeDeMidia(ref.nome);
    numero ??= DateTime.now().millisecondsSinceEpoch;
    _hlc.ver(numero);
    if (_escondido(r.remetente, refDe(r.remetente, numero))) return;
    if (ref != null) {
      // A legenda (marcada) chega logo antes da mídia, com o número dela menos 1.
      texto = dados.legendas.remove('${hex8(r.remetente)}:${numero - 1}') ?? '';
    }
    dados.posts.add(Post(
      autor: r.remetente,
      nomeAutor: nome.isNotEmpty ? nome : (dados.nomes[r.remetente] ?? ''),
      texto: texto,
      quando: DateTime.fromMillisecondsSinceEpoch(numero),
      minha: false,
      msgId: r.msgId,
      arquivo: ref == null ? null : paraHex(ref.codificar()),
      nomeArquivo: ref?.nome,
      midia: ref == null ? Midia.nenhuma : Midia.pendente,
    ));
    // Posts de texto de um autor que a gente já viu antes passam a ter nome.
    if (nome.isNotEmpty) {
      for (final p in dados.posts) {
        if (!p.minha && p.autor == r.remetente && p.nomeAutor.isEmpty) p.nomeAutor = nome;
      }
    }
    _aparar();
    notifyListeners();
    unawaited(_gravar());
    if (ref != null) unawaited(_processarMidias());
  }

  void _aoReceberLegenda(int autor, Evento e) {
    final h = e.hlc;
    if (h == null) return;
    // A mídia pode ter chegado antes da legenda.
    final p = dados.posts.where((p) => !p.minha && p.autor == autor && p.hlc == h + 1 && p.temMidia && p.texto.isEmpty).firstOrNull;
    if (p != null) {
      p.texto = e.texto;
    } else {
      dados.legendas['${hex8(autor)}:$h'] = e.texto;
      while (dados.legendas.length > 100) {
        dados.legendas.remove(dados.legendas.keys.first);
      }
    }
    notifyListeners();
    unawaited(_gravar());
  }

  void _aoReceberComentario(Recebida r, Evento e) {
    final h = e.hlc ?? DateTime.now().millisecondsSinceEpoch;
    final chave = refDe(r.remetente, h);
    if (dados.apagados.contains(chave) || dados.apagados.contains(e.ref)) return;
    if (dados.comentarios.any((c) => !c.minha && c.autor == r.remetente && c.hlc == h)) return; // repetido
    _hlc.ver(h);
    dados.comentarios.add(Comentario(
      autor: r.remetente,
      nomeAutor: e.nome.isNotEmpty ? e.nome : (dados.nomes[r.remetente] ?? ''),
      texto: e.texto,
      quando: DateTime.fromMillisecondsSinceEpoch(h),
      ref: e.ref,
      minha: false,
      msgId: r.msgId,
    ));
    _aparar();
    notifyListeners();
    unawaited(_gravar());
  }

  /// Só vale o aviso mais novo de cada pessoa para cada post.
  void _registrarCurtida(String ref, int autor, int hlc, bool curtiu) {
    final m = dados.curtidas.putIfAbsent(ref, () => {});
    final atual = m[autor];
    if (atual != null && atual[0] >= hlc) return;
    m[autor] = [hlc, curtiu ? 1 : 0];
  }

  /// Guarda só os posts mais recentes; os antigos saem junto com a mídia baixada.
  void _aparar() {
    if (dados.posts.length <= maxPostsGuardados) return;
    dados.posts.sort((a, b) => a.hlc.compareTo(b.hlc));
    final sobra = dados.posts.length - maxPostsGuardados;
    for (final p in dados.posts.take(sobra)) {
      final c = p.caminhoArquivo;
      if (c != null) {
        try {
          File(c).deleteSync();
        } on Object {
          // já não existe
        }
      }
    }
    dados.posts.removeRange(0, sobra);
    // Comentários e curtidas de posts que já saíram não servem mais.
    final vivos = {for (final p in dados.posts) p.ref};
    dados.comentarios.removeWhere((c) => !vivos.contains(c.ref) && c.hlc < dados.posts.first.hlc);
    dados.curtidas.removeWhere((ref, _) => !vivos.contains(ref) && !dados.curtidasPendentes.contains(ref));
  }

  // ----------------------------------------------------------- download de mídia

  /// Pode baixar agora? Precisa de servidor e de internet (Wi-Fi, se pedido).
  bool get _podeBaixar =>
      temServidor && temInternet && (!dados.somenteWifi || internet == TipoInternet.wifi);

  /// Espera crescente entre tentativas: 15 s, 30 s, 1 min... até 30 min.
  static Duration esperaDaTentativa(int tentativas) =>
      Duration(seconds: min(1800, 15 * pow(2, max(0, tentativas - 1)).toInt()));

  /// Baixa, uma por vez, as mídias que ainda não estão no aparelho.
  /// [ignorarEspera]: a internet acabou de voltar, tenta tudo sem esperar o prazo.
  Future<void> _processarMidias({bool ignorarEspera = false}) async {
    if (_fechado) return;
    // Se uma rodada anterior travou (rede que não responde), não deixa a fila parada para sempre.
    if (_baixando && _baixandoDesde != null && DateTime.now().difference(_baixandoDesde!) > const Duration(minutes: 4)) {
      _baixando = false;
    }
    if (_baixando) return;
    _baixando = true;
    _baixandoDesde = DateTime.now();
    try {
      // Reconfere a internet (a notificação pode ter ficado para trás).
      internet = await conectividade.agora();
      while (_podeBaixar && !_fechado) {
        final agora = DateTime.now();
        // Fotos de perfil primeiro: são pequenas e aparecem em todos os posts do autor.
        final av = dados.avatares.entries.where((e) {
          final a = e.value;
          if (a.midia != Midia.pendente && a.midia != Midia.erro) return false;
          return ignorarEspera || a.proximaTentativa == null || !a.proximaTentativa!.isAfter(agora);
        }).firstOrNull;
        if (av != null) {
          ignorarEspera = false;
          await _baixarAvatar(av.key, av.value);
          continue;
        }
        final p = dados.posts.where((p) {
          if (p.midia != Midia.pendente && p.midia != Midia.erro) return false;
          return ignorarEspera || p.proximaTentativa == null || !p.proximaTentativa!.isAfter(agora);
        }).fold<Post?>(null, (a, p) => a == null || p.quando.isAfter(a.quando) ? p : a); // as mais novas primeiro
        if (p == null) break;
        ignorarEspera = false; // só vale para a primeira rodada de cada post
        await _baixarMidia(p);
      }
    } finally {
      _baixando = false;
      if (!_fechado) notifyListeners();
    }
  }

  Future<void> _baixarMidia(Post p) async {
    final ref = ReferenciaArquivo.ler(deHex(p.arquivo!));
    if (ref == null) {
      p.midia = Midia.erro;
      p.erroMidia = 'referência inválida';
      p.proximaTentativa = DateTime.now().add(const Duration(hours: 1));
      notifyListeners();
      await _gravar();
      return;
    }
    p.midia = Midia.baixando;
    notifyListeners();
    try {
      final bytes = await fabricaServidor(dados.servidorArquivos, dados.tokenArquivos)
          .baixar(ref)
          .timeout(const Duration(minutes: 3), onTimeout: () => throw TimeoutException('o servidor não respondeu'));
      final pasta = Directory(pastaArquivos);
      await pasta.create(recursive: true);
      final nome = nomeComExtensao(
          ref.nome.isEmpty ? 'arquivo-${hex8(p.msgId)}' : ref.nome.replaceAll(RegExp(r'[/\\]'), '_'), bytes);
      final destino = File('${pasta.path}${Platform.pathSeparator}${hex8(p.autor)}-${hex8(p.msgId)}-$nome');
      await destino.writeAsBytes(bytes, flush: true);
      p.caminhoArquivo = destino.path;
      p.midia = Midia.pronta;
      p.tentativas = 0;
      p.proximaTentativa = null;
      p.erroMidia = null;
    } on Object catch (e) {
      p.tentativas++;
      p.midia = Midia.erro;
      p.erroMidia = _erroCurto(e);
      p.proximaTentativa = DateTime.now().add(esperaDaTentativa(p.tentativas));
    }
    notifyListeners();
    await _gravar();
  }

  static String _erroCurto(Object e) {
    final t = e.toString().replaceAll(RegExp(r'\s+'), ' ');
    return t.length > 90 ? '${t.substring(0, 90)}…' : t;
  }

  /// Botão "tentar agora" de uma mídia que falhou.
  Future<void> baixarAgora(Post p) async {
    if (p.midia == Midia.pronta || p.midia == Midia.nenhuma) return;
    p.midia = Midia.pendente;
    p.proximaTentativa = null;
    notifyListeners();
    await _processarMidias(ignorarEspera: true);
  }

  /// A mídia está no aparelho (e o arquivo ainda existe)?
  bool midiaDisponivel(Post p) {
    final c = p.caminhoArquivo;
    return p.midia == Midia.pronta && c != null && File(c).existsSync();
  }

  // ------------------------------------------------------------ fotos de perfil
  //
  // A foto de um usuário viaja como as outras mídias: o arquivo (pequeno, 256 px) vai
  // cifrado ao servidor e pelo grupo segue só o aviso, com nome `a<ordem>.jpg`. Como os nós
  // guardam as mensagens por um tempo limitado, quem tem foto repete o aviso a cada 6 horas.

  /// A foto de [autor] neste aparelho, se já existir.
  String? caminhoAvatar(int autor) {
    final c = autor == meuId ? dados.meuAvatar : dados.avatares[autor]?.caminho;
    return c != null && File(c).existsSync() ? c : null;
  }

  void _aoReceberAvatar(int autor, ReferenciaArquivo ref, int hlc) {
    _hlc.ver(hlc);
    final a = dados.avatares[autor];
    if (a != null) {
      final atual = ReferenciaArquivo.ler(deHex(a.ref));
      if (atual != null && atual.multihashHex == ref.multihashHex) return; // repetição do aviso
      if (a.hlc >= hlc) return; // aviso mais antigo do que a foto que já tenho
      _apagarArquivo(a.caminho);
    }
    dados.avatares[autor] = AvatarInfo(ref: paraHex(ref.codificar()), hlc: hlc);
    notifyListeners();
    unawaited(_gravar());
    unawaited(_processarMidias(ignorarEspera: true));
  }

  Future<void> _baixarAvatar(int autor, AvatarInfo a) async {
    final ref = ReferenciaArquivo.ler(deHex(a.ref));
    if (ref == null) {
      a.midia = Midia.erro;
      a.proximaTentativa = DateTime.now().add(const Duration(hours: 1));
      return;
    }
    a.midia = Midia.baixando;
    try {
      final bytes = await fabricaServidor(dados.servidorArquivos, dados.tokenArquivos)
          .baixar(ref)
          .timeout(const Duration(minutes: 2), onTimeout: () => throw TimeoutException('o servidor não respondeu'));
      final pasta = Directory(pastaArquivos);
      await pasta.create(recursive: true);
      final destino = File('${pasta.path}${Platform.pathSeparator}avatar-${hex8(autor)}-${ref.multihashHex.substring(4, 16)}.jpg');
      await destino.writeAsBytes(bytes, flush: true);
      a.caminho = destino.path;
      a.midia = Midia.pronta;
      a.tentativas = 0;
      a.proximaTentativa = null;
    } on Object {
      a.tentativas++;
      a.midia = Midia.erro;
      a.proximaTentativa = DateTime.now().add(esperaDaTentativa(a.tentativas));
    }
    notifyListeners();
    await _gravar();
  }

  void _apagarArquivo(String? caminho) {
    if (caminho == null) return;
    try {
      File(caminho).deleteSync();
    } on Object {
      // já não existe
    }
  }

  /// Escolhe uma foto de perfil: reduz, guarda e (com internet) envia ao servidor e avisa o grupo.
  Future<void> trocarAvatar(String origem) async {
    final m = await compressor.avatar(origem);
    final pasta = Directory(pastaArquivos);
    await pasta.create(recursive: true);
    final destino = File('${pasta.path}${Platform.pathSeparator}meu-avatar-${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(m.caminho).copy(destino.path);
    _apagarArquivo(dados.meuAvatar);
    dados.meuAvatar = destino.path;
    dados.meuAvatarRef = null; // ainda não está no servidor
    dados.meuAvatarAnunciadoEm = 0;
    notifyListeners();
    await _gravar();
    await _tarefasDeAvatar();
  }

  Future<void> removerAvatar() async {
    _apagarArquivo(dados.meuAvatar);
    dados.meuAvatar = null;
    dados.meuAvatarRef = null;
    notifyListeners();
    await _gravar();
  }

  /// Envia a minha foto ao servidor (uma vez) e repete o aviso no grupo de tempos em tempos.
  Future<void> _tarefasDeAvatar() async {
    final caminho = dados.meuAvatar;
    if (caminho == null || _avatarOcupado || _fechado) return;
    _avatarOcupado = true;
    try {
      if (dados.meuAvatarRef == null) {
        if (!temServidor || !temInternet || !File(caminho).existsSync()) return;
        final ref = await fabricaServidor(dados.servidorArquivos, dados.tokenArquivos).enviar('avatar.jpg', await File(caminho).readAsBytes());
        dados.meuAvatarRef = paraHex(ref.codificar());
        dados.meuAvatarAnunciadoEm = 0;
        await _gravar();
      }
      final agora = DateTime.now().millisecondsSinceEpoch;
      if (rede.conectado && agora - dados.meuAvatarAnunciadoEm > const Duration(hours: 6).inMilliseconds) {
        final base = ReferenciaArquivo.ler(deHex(dados.meuAvatarRef!))!;
        final aviso = ReferenciaArquivo(multihash: base.multihash, semente: base.semente, nome: nomeDeAvatar(_hlc.proximo()));
        await rede.enviarArquivo(idGrupoFeed, aviso, grupo: true);
        dados.meuAvatarAnunciadoEm = agora;
        await _gravar();
      }
    } on Object {
      // sem internet ou sem nó agora: o próximo ciclo tenta de novo
    } finally {
      _avatarOcupado = false;
    }
  }

  /// Puxar para atualizar: procura o nó de novo e tenta o que estava pendente agora.
  Future<void> atualizar() async {
    unawaited(_tentarConectar());
    await _processarMidias(ignorarEspera: true);
    await _tarefasDeAvatar();
  }

  /// O "@usuario_1234" de um autor, para citar.
  String arrobaDe(int autor, String nome) => arroba(nome, autor);

  // ------------------------------------------------- comentar e curtir (minhas ações)

  /// Comenta um post. Sem nó, o comentário espera na fila, como os posts.
  Future<void> comentar(Post p, String texto) async {
    texto = texto.trim();
    if (texto.isEmpty) return;
    if (dados.meuNome.trim().isEmpty) throw StateError('Escolha um nome no seu perfil antes de comentar.');
    dados.comentarios.add(Comentario(
      autor: meuId,
      nomeAutor: dados.meuNome,
      texto: texto.characters.take(maxTextoPost).toString(),
      quando: DateTime.fromMillisecondsSinceEpoch(_hlc.proximo()),
      ref: p.ref,
      minha: true,
      estado: Estado.fila,
    ));
    notifyListeners();
    await _gravar();
    await _enviarFila();
  }

  /// Curte ou desfaz a curtida. Aparece na hora; o aviso vai pelo rádio quando houver nó.
  Future<void> alternarCurtida(Post p) async {
    final ref = p.ref;
    final agora = !curtiu(ref);
    _registrarCurtida(ref, meuId, _hlc.proximo(), agora);
    dados.curtidasPendentes.add(ref);
    notifyListeners();
    await _gravar();
    await _enviarFila();
  }

  // ---------------------------------------------------------------- moderação

  bool get ehModerador => dados.sementeModerador != null;

  /// Guarda a chave do moderador se ela combinar com a chave pública embutida.
  Future<bool> definirModerador(String texto) async {
    final semente = await lerSementeModerador(texto, publica: chaveModerador);
    if (semente == null) return false;
    dados.sementeModerador = paraHex(semente);
    notifyListeners();
    await _gravar();
    return true;
  }

  Future<void> removerModerador() async {
    dados.sementeModerador = null;
    notifyListeners();
    await _gravar();
  }

  /// Assina e emite um comando; ele vale aqui na hora e vai para o grupo (ou espera na fila).
  Future<void> moderar(Sancao sancao, String alvo) async {
    final semente = dados.sementeModerador;
    if (semente == null) throw StateError('Este aparelho não tem a chave do moderador.');
    if (!alvoValido(sancao, alvo)) throw ArgumentError('alvo inválido');
    final h = _hlc.proximo();
    final ass = await assinarComando(sancao, alvo, h, deHex(semente));
    final cmd = <String, dynamic>{'letra': sancao.letra, 'alvo': alvo, 'ass': ass, 'hlc': h, 'enviada': false};
    dados.sancoesEmitidas.add(cmd);
    while (dados.sancoesEmitidas.length > 200) {
      dados.sancoesEmitidas.removeAt(0);
    }
    _aplicarSancao(sancao.letra, alvo, h);
    notifyListeners();
    await _gravar();
    await _enviarFila();
  }

  Future<void> _transmitirSancao(Map<String, dynamic> c) async {
    await rede.enviarTexto(idGrupoFeed, codificarModeracao(c['letra'], c['alvo'], c['ass'], c['hlc']), grupo: true);
    c['enviada'] = true;
  }

  /// Repete os comandos já emitidos (quem estava sem rádio na hora perdeu o aviso).
  Future<int> reenviarSancoes() async {
    for (final c in dados.sancoesEmitidas) {
      c['enviada'] = false;
    }
    await _enviarFila();
    return dados.sancoesEmitidas.where((c) => c['enviada'] == true).length;
  }

  Future<void> _aoReceberModeracao(Evento e) async {
    final h = e.hlc;
    if (h == null) return;
    if (!await comandoValido(e.letra, e.ref, h, e.assinatura, publica: chaveModerador)) return; // falsificado
    if (_fechado) return;
    if (_aplicarSancao(e.letra, e.ref, h)) {
      notifyListeners();
      await _gravar();
    }
  }

  /// Aplica um comando já conferido. Devolve true se mudou alguma coisa.
  bool _aplicarSancao(String letra, String alvo, int h) {
    final sancao = Sancao.daLetra(letra);
    if (sancao == null) return false;
    _hlc.ver(h);
    switch (sancao) {
      case Sancao.apagarPost:
      case Sancao.apagarComentario:
        if (!dados.apagados.add(alvo)) return false;
        for (final p in dados.posts.where((p) => p.ref == alvo).toList()) {
          _apagarArquivo(p.caminhoArquivo);
          dados.posts.remove(p);
        }
        dados.comentarios.removeWhere((c) => c.chave == alvo || c.ref == alvo);
        dados.curtidas.remove(alvo);
        dados.curtidasPendentes.remove(alvo);
        return true;
      case Sancao.bloquear:
      case Sancao.liberar:
        final id = int.parse(alvo, radix: 16);
        final atual = dados.bloqueios[id];
        if (atual != null && atual[0] >= h) return false; // vale o comando mais novo
        dados.bloqueios[id] = [h, sancao == Sancao.bloquear ? 1 : 0];
        return true;
    }
  }

  // --------------------------------------------------------------- gravação

  Future<void> _gravar() async {
    if (_gravando) {
      _gravarDeNovo = true;
      return;
    }
    _gravando = true;
    try {
      do {
        _gravarDeNovo = false;
        dados.relogio = _hlc.ultimo;
        await armazenamento.gravar(jsonEncode(dados.paraJson()));
      } while (_gravarDeNovo);
    } finally {
      _gravando = false;
    }
  }
}
