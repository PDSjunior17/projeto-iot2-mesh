// O coração do aplicativo: mantém a conexão com um nó, guarda as conversas e
// cuida do caminho de cada mensagem (fila → enviada → aceita → entregue).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:rede_lora/rede_lora.dart';

import 'modelo.dart';
import '../comum/identidade.dart';
import '../comum/rede.dart';
import '../comum/arquivos.dart';

/// Resumo de uma conversa para a lista inicial.
/// Grupo público do feed (ver feed/modelo.dart): as conversas não mostram.
const int idGrupoDoFeed = 0x00000001;

class Conversa {
  Conversa(this.chave, this.titulo, this.ultima, this.naoLidas, this.grupo, this.cifrada);
  final String chave;
  final String titulo;
  final Mensagem? ultima;
  final int naoLidas;
  final bool grupo;
  final bool cifrada;
}

class Servico extends ChangeNotifier {
  Servico(this.rede, this.armazenamento, {this.pastaArquivos, required this.identidade});

  final Rede rede;
  final Armazenamento armazenamento;
  final Identidade identidade;

  /// Onde salvar os arquivos baixados.
  final String? pastaArquivos;

  Dados dados = Dados();
  ParDeChaves? chaves;
  bool pronto = false;
  bool conectando = false;
  String? conversaAberta;
  final List<StreamSubscription> _subs = [];
  Timer? _relogio;
  bool _gravando = false, _gravarDeNovo = false, _enviandoFila = false, _fechado = false;

  int get meuId => chaves?.id ?? 0;
  String get meuCodigo => chaves?.codigo(dados.meuNome) ?? '';
  bool get conectado => rede.conectado;
  String? get nomeDoNo => rede.nomeDoNo;
  /// Servidor de arquivos descoberto sozinho (o feed o encontra por MQTT): (endereço, token).
  /// Quando existe, vale no lugar do que estiver guardado nos dados.
  (String, String) Function()? servidorAutomatico;

  String get urlArquivos {
    final a = servidorAutomatico?.call();
    return a != null && a.$1.isNotEmpty ? a.$1 : dados.servidorArquivos;
  }

  String get tokenDeArquivos {
    final a = servidorAutomatico?.call();
    return a != null && a.$1.isNotEmpty ? a.$2 : dados.tokenArquivos;
  }

  bool get temServidorDeArquivos => urlArquivos.isNotEmpty;

  /// Carrega os dados, cria a identidade na primeira vez e começa a procurar um nó.
  Future<void> iniciar({bool conectarSozinho = true}) async {
    dados = lerDados(await armazenamento.ler());
    chaves = await identidade.obter();
    await rede.definirIdentidade(chaves!);
    // O "exigir criptografia" vale só para as conversas: o feed é público e sem cifra.
    for (final c in dados.contatos.values) {
      if (c.chave != null) await rede.adicionarContato(deHex(c.chave!));
    }
    for (final g in dados.grupos.values) {
      await _entrarNaRede(g);
    }
    _subs.addAll([
      rede.mensagens.listen(_aoReceber),
      rede.aceitas.listen((id) => _mudarEstado(id, Estado.aceita)),
      rede.entregues.listen((id) => _mudarEstado(id, Estado.entregue)),
      rede.erros.listen((e) {
        if (e.$1 == 3) _mudarEstado(e.$2, Estado.erro); // o nó ficou sem espaço e apagou a mensagem
      }),
      rede.conexao.listen((ok) {
        notifyListeners();
        if (ok) _enviarFila();
      }),
    ]);
    pronto = true;
    notifyListeners();
    if (conectarSozinho) {
      unawaited(_tentarConectar());
      _relogio = Timer.periodic(const Duration(seconds: 12), (_) => _tentarConectar());
    }
  }

  @override
  void dispose() {
    _fechado = true;
    _relogio?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _entrarNaRede(Grupo g) async {
    if (g.chave != null) {
      await rede.entrarEmGrupoPrivado(await GrupoPrivado.daChave(g.nome, deHex(g.chave!)));
    } else {
      await rede.entrarEmGrupo(g.id);
    }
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

  /// Procura de novo agora (botão "tentar").
  Future<void> reconectar({bool esquecerPreferido = false}) async {
    if (esquecerPreferido) dados.ultimoNo = null;
    if (rede.conectado) await rede.desconectar();
    await _tentarConectar();
  }

  // ---------------------------------------------------------------- conversas

  String nomeDe(int id) => id == meuId ? 'Você' : dados.contatos[id]?.nome ?? 'ID ${hex8(id)}';

  List<Mensagem> mensagensDe(String conversa) => [for (final m in dados.mensagens) if (m.conversa == conversa) m];

  List<Conversa> get conversas {
    final ultimas = <String, Mensagem>{};
    final total = <String, int>{};
    for (final m in dados.mensagens) {
      ultimas[m.conversa] = m;
      total[m.conversa] = (total[m.conversa] ?? 0) + 1;
    }
    final lista = <Conversa>[];
    void adicionar(String chave, String titulo, bool grupo, bool cifrada) {
      final naoLidas = chave == conversaAberta ? 0 : (total[chave] ?? 0) - (dados.lidasAte[chave] ?? 0);
      lista.add(Conversa(chave, titulo, ultimas[chave], naoLidas < 0 ? 0 : naoLidas, grupo, cifrada));
    }

    for (final c in dados.contatos.values) {
      adicionar(chaveUsuario(c.id), c.nome, false, c.cifrado);
    }
    for (final g in dados.grupos.values) {
      adicionar(chaveGrupo(g.id), g.nome, true, g.privado);
    }
    // As mais recentes primeiro; quem ainda não tem mensagem vai para o fim, por nome.
    lista.sort((a, b) {
      if (a.ultima == null && b.ultima == null) return a.titulo.toLowerCase().compareTo(b.titulo.toLowerCase());
      if (a.ultima == null) return 1;
      if (b.ultima == null) return -1;
      return b.ultima!.quando.compareTo(a.ultima!.quando);
    });
    return lista;
  }

  void abrir(String? conversa) {
    conversaAberta = conversa;
    if (conversa != null) {
      dados.lidasAte[conversa] = dados.mensagens.where((m) => m.conversa == conversa).length;
      unawaited(_gravar());
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- contatos e grupos

  /// Adiciona pelo código de contato (QR ou colado). Devolve o contato, ou null se o código for inválido.
  Future<Contato?> adicionarPorCodigo(String codigo, {String? nome}) async {
    final lido = lerCodigoDeContato(codigo);
    if (lido == null) return null;
    final id = await idDaChave(lido.publica);
    if (id == meuId) return null;
    final escolhido = (nome != null && nome.trim().isNotEmpty) ? nome.trim() : lido.nome;
    final c = dados.contatos[id] ?? Contato(id: id, nome: escolhido.isEmpty ? 'ID ${hex8(id)}' : escolhido);
    if (escolhido.isNotEmpty) c.nome = escolhido;
    c.chave = paraHex(lido.publica);
    dados.contatos[id] = c;
    await rede.adicionarContato(lido.publica);
    await _gravar();
    notifyListeners();
    return c;
  }

  /// Contato só com o ID (por exemplo, um ESP32 sem criptografia): mensagens em claro.
  Future<Contato?> adicionarPorId(int id, String nome) async {
    if (id <= 0 || id > 0xFFFFFFFF || id == meuId) return null;
    final c = dados.contatos[id] ?? Contato(id: id, nome: nome.trim().isEmpty ? 'ID ${hex8(id)}' : nome.trim());
    if (nome.trim().isNotEmpty) c.nome = nome.trim();
    dados.contatos[id] = c;
    await _gravar();
    notifyListeners();
    return c;
  }

  Future<void> renomearContato(int id, String nome) async {
    final c = dados.contatos[id];
    if (c == null || nome.trim().isEmpty) return;
    c.nome = nome.trim();
    await _gravar();
    notifyListeners();
  }

  /// Grupo público: quem souber o ID participa; as mensagens não são cifradas.
  Future<Grupo?> entrarEmGrupoPublico(int id, String nome) async {
    if (id <= 0 || id > 0xFFFFFFFF || dados.grupos.length >= 8) return null;
    final g = dados.grupos[id] ?? Grupo(id: id, nome: nome.trim().isEmpty ? 'Grupo ${hex8(id)}' : nome.trim());
    dados.grupos[id] = g;
    await rede.entrarEmGrupo(id);
    await _gravar();
    notifyListeners();
    return g;
  }

  /// Grupo privado: nome + senha. Quem digitar os mesmos entra no mesmo grupo.
  Future<Grupo?> entrarEmGrupoPrivado(String nome, String senha) async {
    if (nome.trim().isEmpty || senha.isEmpty || dados.grupos.length >= 8) return null;
    final gp = await GrupoPrivado.entrar(nome.trim(), senha);
    final g = Grupo(id: gp.id, nome: nome.trim(), chave: paraHex(gp.chave));
    dados.grupos[g.id] = g;
    await rede.entrarEmGrupoPrivado(gp);
    await _gravar();
    notifyListeners();
    return g;
  }

  Future<void> apagarConversa(String conversa) async {
    dados.mensagens.removeWhere((m) => m.conversa == conversa);
    dados.lidasAte.remove(conversa);
    final id = int.parse(conversa.substring(2), radix: 16);
    if (conversa.startsWith('u:')) {
      dados.contatos.remove(id);
    } else {
      dados.grupos.remove(id); // o nó deixa de entregar o grupo na próxima conexão
    }
    await _gravar();
    notifyListeners();
  }

  Future<void> salvarPerfil({String? nome, String? servidor, String? token, bool? exigir}) async {
    if (nome != null) dados.meuNome = nome.trim();
    if (servidor != null) dados.servidorArquivos = servidor.trim().replaceAll(RegExp(r'/+$'), '');
    if (token != null) dados.tokenArquivos = token.trim();
    if (exigir != null) dados.exigirCriptografia = exigir;
    await _gravar();
    notifyListeners();
  }

  // ---------------------------------------------------------------- envio

  /// Põe a mensagem na conversa e tenta enviar. Sem nó, ela espera na fila.
  Future<void> enviarTexto(String conversa, String texto) async {
    texto = texto.trim();
    if (texto.isEmpty) return;
    dados.mensagens.add(Mensagem(
        conversa: conversa, minha: true, remetente: meuId, texto: texto, quando: DateTime.now(), estado: Estado.fila));
    dados.lidasAte[conversa] = mensagensDe(conversa).length;
    notifyListeners();
    await _gravar();
    await _enviarFila();
  }

  /// Cifra e envia o arquivo ao servidor, depois avisa o destinatário pela rede.
  Future<void> enviarArquivo(String conversa, String caminho) async {
    final nome = caminho.split(Platform.pathSeparator).last;
    final servidor = ServidorArquivos(urlArquivos, token: tokenDeArquivos);
    final ref = await servidor.enviar(nomeCurto(nome), await File(caminho).readAsBytes());
    dados.mensagens.add(Mensagem(
        conversa: conversa,
        minha: true,
        remetente: meuId,
        texto: nome,
        quando: DateTime.now(),
        estado: Estado.fila,
        arquivo: paraHex(ref.codificar()),
        nomeArquivo: nome,
        caminhoArquivo: caminho));
    dados.lidasAte[conversa] = mensagensDe(conversa).length;
    notifyListeners();
    await _gravar();
    await _enviarFila();
  }

  /// Baixa e decifra o arquivo de uma mensagem recebida; devolve onde salvou.
  Future<String> baixarArquivo(Mensagem m) async {
    final ref = ReferenciaArquivo.ler(deHex(m.arquivo!))!;
    final bytes = await ServidorArquivos(urlArquivos).baixar(ref);
    final pasta = Directory(pastaArquivos ?? Directory.systemTemp.path);
    await pasta.create(recursive: true);
    // O nome pode ter chegado cortado e sem extensão: o tipo sai do conteúdo.
    final nome = nomeComExtensao(
        ref.nome.isEmpty ? 'arquivo-${hex8(m.msgId)}' : ref.nome.replaceAll(RegExp(r'[/\\]'), '_'), bytes);
    final destino = File('${pasta.path}${Platform.pathSeparator}${hex8(m.msgId)}-$nome');
    await destino.writeAsBytes(bytes, flush: true);
    m.caminhoArquivo = destino.path;
    await _gravar();
    notifyListeners();
    return destino.path;
  }

  Future<void> _enviarFila() async {
    if (_enviandoFila || !rede.conectado) return;
    _enviandoFila = true;
    try {
      for (final m in List<Mensagem>.of(dados.mensagens)) {
        if (!m.minha || m.estado != Estado.fila) continue;
        if (!rede.conectado) break;
        final grupo = m.conversa.startsWith('g:');
        final destino = int.parse(m.conversa.substring(2), radix: 16);
        final temChave = grupo ? (dados.grupos[destino]?.privado ?? false) : (dados.contatos[destino]?.cifrado ?? false);
        if (dados.exigirCriptografia && !temChave) {
          m.estado = Estado.erro; // não sai em claro; insistir não adianta
          notifyListeners();
          continue;
        }
        try {
          if (m.ehArquivo) {
            m.msgId = await rede.enviarArquivo(destino, ReferenciaArquivo.ler(deHex(m.arquivo!))!, grupo: grupo);
          } else {
            m.msgId = await rede.enviarTexto(destino, m.texto, grupo: grupo);
          }
          m.estado = Estado.enviada;
          m.cifrada = temChave;
        } on ArgumentError {
          m.estado = Estado.erro; // grande demais
        } on Object {
          break; // a conexão caiu no meio: fica na fila
        }
        notifyListeners();
      }
    } finally {
      _enviandoFila = false;
      await _gravar();
    }
  }

  /// Tenta de novo uma mensagem que deu erro.
  Future<void> reenviar(Mensagem m) async {
    if (!m.minha || m.estado != Estado.erro) return;
    m.estado = Estado.fila;
    notifyListeners();
    await _enviarFila();
  }

  void _mudarEstado(int msgId, Estado novo) {
    for (final m in dados.mensagens.reversed) {
      if (m.minha && m.msgId == msgId && msgId != 0) {
        // O estado só avança (o "aceita" pode chegar depois do "entregue").
        if (novo == Estado.erro || novo.index > m.estado.index) m.estado = novo;
        notifyListeners();
        unawaited(_gravar());
        return;
      }
    }
  }

  // ---------------------------------------------------------------- recebimento

  void _aoReceber(Recebida r) {
    if (r.grupo && r.destino == idGrupoDoFeed) return; // o feed cuida desse grupo
    if (dados.exigirCriptografia && !r.cifrada && !r.ilegivel) return; // qualquer um forja o remetente em claro
    final String conversa;
    if (r.grupo) {
      conversa = chaveGrupo(r.destino);
      if (!dados.grupos.containsKey(r.destino)) return; // saí do grupo
    } else {
      conversa = chaveUsuario(r.remetente);
      // Quem escreve pela primeira vez vira um contato sem nome.
      dados.contatos.putIfAbsent(r.remetente, () => Contato(id: r.remetente, nome: 'ID ${hex8(r.remetente)}'));
    }
    if (dados.mensagens.any((m) => !m.minha && m.msgId == r.msgId && m.conversa == conversa)) return; // repetida
    final ref = r.arquivo;
    dados.mensagens.add(Mensagem(
      conversa: conversa,
      minha: false,
      remetente: r.remetente,
      texto: r.ilegivel ? '' : (ref != null ? ref.nome : utf8.decode(r.dados, allowMalformed: true)),
      quando: DateTime.now(),
      msgId: r.msgId,
      cifrada: r.cifrada,
      ilegivel: r.ilegivel,
      arquivo: ref == null ? null : paraHex(ref.codificar()),
      nomeArquivo: ref?.nome,
    ));
    if (conversa == conversaAberta) dados.lidasAte[conversa] = mensagensDe(conversa).length;
    notifyListeners();
    unawaited(_gravar());
  }

  // ---------------------------------------------------------------- gravação

  Future<void> _gravar() async {
    // Uma gravação por vez; pedidos durante a gravação viram mais uma no fim.
    if (_gravando) {
      _gravarDeNovo = true;
      return;
    }
    _gravando = true;
    try {
      do {
        _gravarDeNovo = false;
        await armazenamento.gravar(jsonEncode(dados.paraJson()));
      } while (_gravarDeNovo);
    } finally {
      _gravando = false;
    }
  }
}
