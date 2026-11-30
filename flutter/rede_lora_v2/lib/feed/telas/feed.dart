// A linha do tempo, no estilo do Twitter/X: foto de perfil, nome, @usuário, tempo,
// texto, mídia arredondada e ações.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../comum/arquivos.dart';
import '../externos.dart' show TipoInternet;
import '../modelo.dart';
import '../moderacao.dart' show Sancao;
import '../servico.dart';
import '../tema.dart';
import 'arquivo.dart';
import 'autor.dart';
import 'comentarios.dart';
import 'moderacao.dart';
import 'novo.dart';
import 'perfil.dart';
import 'widgets.dart';

class TelaFeed extends StatefulWidget {
  const TelaFeed(this.servico, {super.key});
  final ServicoFeed servico;

  @override
  State<TelaFeed> createState() => _TelaFeedState();
}

class _TelaFeedState extends State<TelaFeed> {
  Timer? _tique;
  ServicoFeed get s => widget.servico;
  final _rolagem = ScrollController();

  // A lista que está na tela. Chegou post novo e a pessoa está lendo mais abaixo? Em vez de
  // empurrar tudo, a lista fica parada e aparece o botão "N novos posts" (como no X).
  List<String> _ordem = [];

  @override
  void initState() {
    super.initState();
    // O "5 min" dos posts precisa andar sozinho.
    _tique = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _rolagem.dispose();
    _tique?.cancel();
    super.dispose();
  }

  Future<void> _novo() async {
    await Navigator.push(context, MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => TelaNovoPost(s)));
    if (mounted) await _irAoTopo(); // o post que acabei de publicar aparece no alto
  }

  bool get _noTopo => !_rolagem.hasClients || _rolagem.offset < 60;

  /// Os posts na ordem que a tela mostra, e quantos novos esperam o toque no botão.
  (List<Post>, int) _postsDaTela() {
    final atuais = {for (final p in s.feed) p.ref: p};
    if (_noTopo || _ordem.isEmpty) {
      _ordem = atuais.keys.toList(); // já vem do mais novo para o mais antigo
      return ([for (final k in _ordem) atuais[k]!], 0);
    }
    // Longe do topo: mantém a ordem de antes (sem os apagados) e só conta os novos.
    _ordem.removeWhere((k) => !atuais.containsKey(k));
    final novos = atuais.keys.where((k) => !_ordem.contains(k)).length;
    return ([for (final k in _ordem) atuais[k]!], novos);
  }

  Future<void> _irAoTopo() async {
    setState(() => _ordem = []);
    if (_rolagem.hasClients) await _rolagem.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final cores = CoresX(context);
          final (posts, novos) = _postsDaTela();
          return Scaffold(
            drawer: _Menu(s),
            appBar: AppBar(
              leading: Builder(
                builder: (ctx) => Padding(
                  padding: const EdgeInsets.all(8),
                  child: AvatarUsuario(
                    servico: s,
                    autor: s.meuId,
                    nome: s.dados.meuNome.isEmpty ? '?' : s.dados.meuNome,
                    raio: 16,
                    aoTocar: () => Scaffold.of(ctx).openDrawer(),
                  ),
                ),
              ),
              title: const Icon(Icons.cell_tower_rounded, color: azulX, size: 28),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(70),
                child: Column(children: [
                  Container(
                    height: 46,
                    alignment: Alignment.center,
                    child: Stack(alignment: Alignment.bottomCenter, children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        child: Text('Para você', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: cores.texto)),
                      ),
                      Container(width: 64, height: 4, decoration: BoxDecoration(color: azulX, borderRadius: BorderRadius.circular(4))),
                    ]),
                  ),
                  _Estado(s),
                  const Divider(),
                ]),
              ),
            ),
            body: RefreshIndicator(
              color: azulX,
              onRefresh: s.atualizar,
              child: posts.isEmpty
                  ? ListView(children: [
                      SizedBox(
                        height: 360,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.forum_outlined, size: 48, color: cores.discreto),
                              const SizedBox(height: 12),
                              Text('Nada por aqui ainda', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: cores.texto)),
                              const SizedBox(height: 6),
                              Text('Quando alguém publicar, o post aparece nesta linha do tempo.',
                                  textAlign: TextAlign.center, style: TextStyle(color: cores.discreto)),
                            ]),
                          ),
                        ),
                      ),
                    ])
                  : ListView.separated(
                      controller: _rolagem,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: posts.length,
                      separatorBuilder: (_, _) => const Divider(),
                      // A chave deixa cada cartão no lugar dele quando a lista muda.
                      findItemIndexCallback: (key) {
                        final i = posts.indexWhere((p) => ValueKey(p.ref) == key);
                        return i < 0 ? null : i;
                      },
                      itemBuilder: (_, i) => CartaoPost(s, posts[i], key: ValueKey(posts[i].ref)),
                    ),
            ),
            floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
            floatingActionButton: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (novos > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton.icon(
                    onPressed: _irAoTopo,
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    label: Text(novos == 1 ? '1 novo post' : '$novos novos posts'),
                  ),
                ),
              FloatingActionButton(tooltip: 'Novo post', onPressed: _novo, child: const Icon(Icons.edit_rounded)),
            ]),
          );
        },
      );
}

/// Linha fina com a situação do rádio e da internet.
class _Estado extends StatelessWidget {
  const _Estado(this.s);
  final ServicoFeed s;

  @override
  Widget build(BuildContext context) {
    final cor = CoresX(context).discreto;
    final rotulo = s.conectado ? 'Nó ${s.nomeDoNo}' : (s.conectando ? 'Procurando nó…' : 'Sem nó');
    final pendentes = s.midiasPendentes;
    Widget item(IconData i, String t, {bool ok = true}) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 14, color: ok ? const Color(0xFF00BA7C) : cor),
          const SizedBox(width: 4),
          Text(t, style: TextStyle(fontSize: 12, color: cor)),
        ]);
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      child: Row(children: [
        item(s.conectado ? Icons.cell_tower_rounded : Icons.portable_wifi_off_rounded, rotulo, ok: s.conectado),
        const SizedBox(width: 14),
        item(s.temInternet ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
            s.temInternet ? (s.temServidor ? 'Internet' : 'Internet · sem servidor') : 'Sem internet',
            ok: s.temInternet),
        if (pendentes > 0) ...[const Spacer(), Text('$pendentes a baixar', style: TextStyle(fontSize: 12, color: cor))],
      ]),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu(this.s);
  final ServicoFeed s;

  @override
  Widget build(BuildContext context) {
    final cores = CoresX(context);
    final nome = s.dados.meuNome.isEmpty ? 'Sem nome' : s.dados.meuNome;
    return Drawer(
      child: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 16), children: [
          Align(alignment: Alignment.centerLeft, child: AvatarUsuario(servico: s, autor: s.meuId, nome: nome, raio: 28)),
          const SizedBox(height: 10),
          Text(nome, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: cores.texto)),
          Text(arroba(s.dados.meuNome, s.meuId), style: TextStyle(color: cores.discreto)),
          const SizedBox(height: 16),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.person_outline_rounded, color: cores.texto, size: 26),
            title: Text('Perfil', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: cores.texto)),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TelaPerfil(s)));
            },
          ),
          if (s.ehModerador)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.shield_outlined, color: azulX, size: 26),
              title: Text('Moderação', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: cores.texto)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TelaModeracao(s)));
              },
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.settings_outlined, color: cores.texto, size: 26),
            title: Text('Configurações', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: cores.texto)),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TelaPerfil(s, nasConfiguracoes: true)));
            },
          ),
        ]),
      ),
    );
  }
}

class CartaoPost extends StatelessWidget {
  const CartaoPost(this.s, this.p, {super.key, this.semAbrirAutor = false, this.semAbrirPost = false});
  final ServicoFeed s;
  final Post p;

  final bool semAbrirAutor;

  /// Dentro da tela de comentários, tocar no post não abre a mesma tela de novo.
  final bool semAbrirPost;

  String get _situacao {
    switch (p.estado) {
      case Estado.fila:
        return 'Esperando um nó';
      case Estado.enviada:
        return 'Enviado ao nó';
      case Estado.aceita:
        return 'No ar';
      case Estado.erro:
        return 'Erro no envio';
    }
  }

  void _abrirAutor(BuildContext context) {
    if (semAbrirAutor) return;
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => p.minha ? TelaPerfil(s) : TelaAutor(s, p.autor)));
  }

  Future<void> _abrirMidia(BuildContext context) async {
    if (!s.midiaDisponivel(p)) return;
    await Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => TelaArquivo(caminho: p.caminhoArquivo!, nome: p.nomeArquivo ?? 'arquivo')));
  }

  @override
  Widget build(BuildContext context) {
    final cores = CoresX(context);
    final nome = s.nomeDe(p);
    final arrobaAutor = arroba(nome, p.autor);
    return InkWell(
      onTap: semAbrirPost ? null : () => _abrirComentarios(context),
      onLongPress: () => _menu(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AvatarUsuario(servico: s, autor: p.autor, nome: nome, raio: 21, aoTocar: () => _abrirAutor(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                // Nome, @usuário e tempo ocupam o que sobra; só o "..." tem largura fixa.
                Expanded(
                  child: Row(children: [
                    Flexible(
                      flex: 3,
                      child: GestureDetector(
                        onTap: () => _abrirAutor(context),
                        child: Text(nome, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: cores.texto)),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      flex: 2,
                      child: Text(arrobaAutor, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: cores.discreto)),
                    ),
                    Text(' · ${tempoRelativo(p.quando)}', maxLines: 1, style: TextStyle(fontSize: 15, color: cores.discreto)),
                  ]),
                ),
                InkResponse(
                  onTap: () => _menu(context),
                  radius: 18,
                  child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.more_horiz_rounded, size: 20, color: cores.discreto)),
                ),
              ]),
              if (p.texto.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: TextoComMencoes(p.texto)),
              if (p.temMidia) Padding(padding: const EdgeInsets.only(top: 10, right: 4), child: _midia(context, cores)),
              _acoes(context, cores),
            ]),
          ),
        ]),
      ),
    );
  }

  void _abrirComentarios(BuildContext context) {
    if (semAbrirPost) return;
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TelaComentarios(s, p.ref)));
  }

  Widget _acoes(BuildContext context, CoresX cores) {
    Widget acao(IconData icone, int? numero, VoidCallback aoTocar, {Color? cor}) => InkResponse(
          onTap: aoTocar,
          radius: 22,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icone, size: 19, color: cor ?? cores.discreto),
              // O número fica sempre ao lado do ícone; sem número, o espaço continua reservado.
              SizedBox(
                width: 30,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(numero == null || numero == 0 ? '' : '$numero',
                      maxLines: 1, style: TextStyle(fontSize: 13, color: cor ?? cores.discreto)),
                ),
              ),
            ]),
          ),
        );
    final erro = p.minha && p.estado == Estado.erro;
    final curtiu = s.curtiu(p.ref);
    return Row(children: [
      Expanded(child: Align(alignment: Alignment.centerLeft, child: acao(Icons.mode_comment_outlined, s.numComentarios(p.ref), () => _abrirComentarios(context)))),
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: acao(curtiu ? Icons.favorite_rounded : Icons.favorite_border_rounded, s.numCurtidas(p.ref), () => s.alternarCurtida(p),
              cor: curtiu ? const Color(0xFFF91880) : null),
        ),
      ),
      if (p.minha)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(p.estado == Estado.aceita ? Icons.check_circle_rounded : (erro ? Icons.error_outline_rounded : Icons.schedule_rounded),
              size: 15, color: erro ? vermelhoX : (p.estado == Estado.aceita ? const Color(0xFF00BA7C) : cores.discreto)),
          const SizedBox(width: 4),
          Text(_situacao, style: TextStyle(fontSize: 12.5, color: erro ? vermelhoX : cores.discreto)),
          if (erro) TextButton(onPressed: () => s.reenviar(p), child: const Text('Tentar de novo')),
        ]),
    ]);
  }

  Widget _midia(BuildContext context, CoresX cores) {
    BoxDecoration moldura([Color? cor]) => BoxDecoration(
          color: cor ?? cores.superficie,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cores.borda),
        );
    Widget caixa(Widget filho, {Color? cor, double altura = 190}) => Container(
          height: altura,
          width: double.infinity,
          decoration: moldura(cor),
          child: Center(child: filho),
        );
    final video = tipoDe(p.caminhoArquivo ?? p.nomeArquivo ?? '') == TipoArquivo.video;
    if (s.midiaDisponivel(p)) {
      if (tipoDe(p.caminhoArquivo!) == TipoArquivo.imagem) {
        return GestureDetector(
          onTap: () => _abrirMidia(context),
          child: Container(
            decoration: moldura(),
            clipBehavior: Clip.antiAlias,
            constraints: const BoxConstraints(maxHeight: 360),
            child: Image.file(File(p.caminhoArquivo!),
                cacheWidth: 1000,
                fit: BoxFit.cover,
                width: double.infinity,
                errorBuilder: (_, _, _) => SizedBox(height: 120, child: Center(child: Icon(Icons.broken_image_rounded, color: cores.discreto)))),
          ),
        );
      }
      return GestureDetector(
        onTap: () => _abrirMidia(context),
        child: caixa(
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
            child: const Icon(Icons.play_arrow_rounded, size: 38, color: Colors.white),
          ),
          cor: const Color(0xFF0F1419),
        ),
      );
    }
    final discreto = TextStyle(color: cores.discreto, fontSize: 13.5);
    final icone = video ? Icons.movie_outlined : Icons.image_outlined;
    switch (p.midia) {
      case Midia.baixando:
        return caixa(Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5)),
          const SizedBox(height: 10),
          Text('Baixando…', style: discreto),
        ]));
      case Midia.erro:
        return caixa(Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 30, color: cores.discreto),
          const SizedBox(height: 6),
          Text(s.temInternet ? 'Não baixou; vou tentar de novo' : 'Aguardando internet', style: discreto),
          if (p.erroMidia != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(p.erroMidia!, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: cores.discreto)),
            ),
          TextButton(onPressed: () => s.baixarAgora(p), child: const Text('Tentar agora')),
        ]));
      case Midia.pronta: // o arquivo sumiu do aparelho: baixa de novo
      case Midia.pendente:
      case Midia.nenhuma:
        final motivo = !s.temInternet
            ? 'Aguardando internet'
            : (!s.temServidor
                ? 'Aguardando o endereço do servidor'
                : (s.dados.somenteWifi && s.internet != TipoInternet.wifi ? 'Aguardando Wi-Fi' : 'Na fila para baixar'));
        return caixa(Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 30, color: cores.discreto),
          const SizedBox(height: 6),
          Text(motivo, style: discreto),
          if (p.midia == Midia.pronta) TextButton(onPressed: () => s.baixarAgora(p), child: const Text('Baixar de novo')),
        ]));
    }
  }

  void _menu(BuildContext context) {
    final cores = CoresX(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cores.fundo,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(alignment: Alignment.centerLeft, child: Text(dataCompleta(p.quando), style: TextStyle(color: cores.discreto))),
          ),
          if (p.texto.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.content_copy_rounded),
              title: const Text('Copiar texto'),
              onTap: () {
                Clipboard.setData(ClipboardData(text: p.texto));
                Navigator.pop(ctx);
              },
            ),
          if (s.ehModerador) ...[
            ListTile(
              leading: const Icon(Icons.delete_forever_rounded, color: vermelhoX),
              title: const Text('Apagar para todos', style: TextStyle(color: vermelhoX)),
              subtitle: const Text('Comando assinado: some de todos os aparelhos.'),
              onTap: () {
                Navigator.pop(ctx);
                confirmarSancao(context, s, Sancao.apagarPost, p.ref, 'Apagar este post de todos os celulares?');
              },
            ),
            if (!p.minha)
              ListTile(
                leading: const Icon(Icons.block_rounded, color: vermelhoX),
                title: Text('Bloquear ${s.nomeDe(p)}', style: const TextStyle(color: vermelhoX)),
                subtitle: const Text('Nenhum aparelho mostra mais o que essa pessoa publicar.'),
                onTap: () {
                  Navigator.pop(ctx);
                  confirmarSancao(context, s, Sancao.bloquear, hex8(p.autor), 'Bloquear ${s.nomeDe(p)} em todos os celulares?');
                },
              ),
          ],
          if (!p.minha)
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: Text('Ocultar posts de ${s.nomeDe(p)}'),
              subtitle: const Text('Só neste aparelho; dá para desfazer no perfil da pessoa.'),
              onTap: () {
                s.ocultarAutor(p.autor);
                Navigator.pop(ctx);
              },
            ),
        ]),
      ),
    );
  }
}
