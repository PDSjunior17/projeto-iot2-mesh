// Comentários de um post: o post no alto, os comentários embaixo e a caixa de escrever.
// Tocar em "Responder" num comentário coloca a @menção da pessoa na caixa (como no Instagram).
import 'package:flutter/material.dart';

import '../modelo.dart';
import '../moderacao.dart' show Sancao;
import '../servico.dart';
import '../tema.dart';
import 'feed.dart';
import 'moderacao.dart';
import 'widgets.dart';

class TelaComentarios extends StatefulWidget {
  const TelaComentarios(this.servico, this.ref, {super.key});
  final ServicoFeed servico;

  /// Referência do post (`autor:número`).
  final String ref;

  @override
  State<TelaComentarios> createState() => _TelaComentariosState();
}

class _TelaComentariosState extends State<TelaComentarios> {
  final _texto = TextEditingController();
  final _foco = FocusNode();
  final _rolagem = ScrollController();
  ServicoFeed get s => widget.servico;
  bool _enviando = false;

  @override
  void dispose() {
    _texto.dispose();
    _foco.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  Post? get _post => s.dados.posts.where((p) => p.ref == widget.ref).firstOrNull;

  void _responder(Comentario c) {
    final m = '${arroba(c.nomeAutor.isEmpty ? s.nomeDoAutor(c.autor) : c.nomeAutor, c.autor)} ';
    _texto.value = TextEditingValue(text: m, selection: TextSelection.collapsed(offset: m.length));
    _foco.requestFocus();
  }

  Future<void> _enviar(Post p) async {
    final t = _texto.text.trim();
    if (t.isEmpty || _enviando) return;
    setState(() => _enviando = true);
    try {
      await s.comentar(p, t);
      _texto.clear();
      if (_rolagem.hasClients) {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        if (_rolagem.hasClients) _rolagem.animateTo(_rolagem.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    } on StateError catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final cores = CoresX(context);
          final p = _post;
          if (p == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Post')),
              body: Center(child: Text('Este post não está mais aqui.', style: TextStyle(color: cores.discreto))),
            );
          }
          final comentarios = s.comentariosDe(widget.ref);
          return Scaffold(
            appBar: AppBar(title: const Text('Post', style: TextStyle(fontWeight: FontWeight.w800)), centerTitle: false),
            body: Column(children: [
              Expanded(
                child: ListView(controller: _rolagem, padding: const EdgeInsets.only(bottom: 16), children: [
                  CartaoPost(s, p, semAbrirPost: true),
                  const Divider(),
                  if (comentarios.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 40, 32, 24),
                      child: Column(children: [
                        Icon(Icons.mode_comment_outlined, size: 40, color: cores.discreto),
                        const SizedBox(height: 10),
                        Text('Nenhum comentário ainda', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cores.texto)),
                        const SizedBox(height: 4),
                        Text('Seja a primeira pessoa a responder.', style: TextStyle(color: cores.discreto)),
                      ]),
                    )
                  else
                    for (final c in comentarios) ...[_Comentario(s, c, aoResponder: () => _responder(c)), const Divider()],
                ]),
              ),
              const Divider(),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    AvatarUsuario(servico: s, autor: s.meuId, nome: s.dados.meuNome.isEmpty ? '?' : s.dados.meuNome, raio: 17),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _texto,
                        focusNode: _foco,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: maxTextoPost,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Poste sua resposta',
                          counterText: '',
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: cores.borda)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: cores.borda)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: azulX, width: 1.4)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    FilledButton(
                      onPressed: _texto.text.trim().isEmpty || _enviando ? null : () => _enviar(p),
                      style: FilledButton.styleFrom(minimumSize: const Size(64, 40), padding: const EdgeInsets.symmetric(horizontal: 16)),
                      child: const Text('Postar'),
                    ),
                  ]),
                ),
              ),
            ]),
          );
        },
      );
}

class _Comentario extends StatelessWidget {
  const _Comentario(this.s, this.c, {required this.aoResponder});
  final ServicoFeed s;
  final Comentario c;
  final VoidCallback aoResponder;

  String get _situacao => switch (c.estado) {
        Estado.fila => 'Esperando um nó',
        Estado.enviada => 'Enviado ao nó',
        Estado.aceita => 'No ar',
        Estado.erro => 'Erro no envio',
      };

  @override
  Widget build(BuildContext context) {
    final cores = CoresX(context);
    final nome = c.minha ? (s.dados.meuNome.isEmpty ? 'Você' : s.dados.meuNome) : (c.nomeAutor.isNotEmpty ? c.nomeAutor : s.nomeDoAutor(c.autor));
    return InkWell(
      onLongPress: s.ehModerador
          ? () => confirmarSancao(context, s, Sancao.apagarComentario, c.chave, 'Apagar este comentário de todos os celulares?')
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AvatarUsuario(servico: s, autor: c.autor, nome: nome, raio: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  flex: 3,
                  child: Text(nome, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: cores.texto)),
                ),
                const SizedBox(width: 4),
                Flexible(
                  flex: 2,
                  child: Text(arroba(nome, c.autor), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: cores.discreto)),
                ),
                Text(' · ${tempoRelativo(c.quando)}', maxLines: 1, style: TextStyle(fontSize: 14, color: cores.discreto)),
              ]),
              const SizedBox(height: 2),
              TextoComMencoes(c.texto),
              Row(children: [
                InkResponse(
                  onTap: aoResponder,
                  radius: 20,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('Responder', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cores.discreto)),
                  ),
                ),
                if (c.minha) ...[
                  const SizedBox(width: 16),
                  Text(_situacao, style: TextStyle(fontSize: 12, color: c.estado == Estado.erro ? vermelhoX : cores.discreto)),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
