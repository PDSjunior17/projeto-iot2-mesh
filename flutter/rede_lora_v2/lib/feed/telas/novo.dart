// Escrever um post (tela cheia, como no Twitter/X), com foto ou vídeo opcional.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../comum/arquivos.dart';
import '../externos.dart';
import '../modelo.dart';
import '../servico.dart';
import '../tema.dart';
import 'widgets.dart';

class TelaNovoPost extends StatefulWidget {
  const TelaNovoPost(this.servico, {super.key, this.textoInicial = ''});
  final ServicoFeed servico;
  final String textoInicial;

  @override
  State<TelaNovoPost> createState() => _TelaNovoPostState();
}

class _TelaNovoPostState extends State<TelaNovoPost> {
  late final _texto = TextEditingController(text: widget.textoInicial);
  late final _nome = TextEditingController(text: widget.servico.dados.meuNome);
  String? _anexo;
  String? _etapa;
  String? _erro;

  ServicoFeed get s => widget.servico;
  bool get _semNome => s.dados.meuNome.trim().isEmpty;

  @override
  void dispose() {
    _texto.dispose();
    _nome.dispose();
    super.dispose();
  }

  Future<void> _escolher() async {
    final r = await FilePicker.pickFiles(type: FileType.media);
    final caminho = r.isEmpty ? null : r.first.path;
    if (caminho != null) setState(() => _anexo = caminho);
  }

  Future<void> _publicar() async {
    if (_semNome) {
      if (_nome.text.trim().isEmpty) {
        setState(() => _erro = 'Escolha um nome para aparecer nos seus posts.');
        return;
      }
      await s.salvarPerfil(nome: _nome.text);
    }
    setState(() {
      _erro = null;
      _etapa = 'Publicando…';
    });
    try {
      final midia = await s.publicar(_texto.text, anexo: _anexo, aoProgresso: (e) {
        if (mounted) setState(() => _etapa = e);
      });
      if (!mounted) return;
      if (midia != null && midia.tamanhoFinal < midia.tamanhoOriginal) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Mídia reduzida de ${_mb(midia.tamanhoOriginal)} para ${_mb(midia.tamanhoFinal)}.')));
      }
      Navigator.pop(context);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = switch (e) {
          MidiaRecusada() => e.motivo,
          StateError() => e.message,
          _ => 'Não foi possível publicar: $e',
        };
        _etapa = null;
      });
    }
  }

  static String _mb(int b) => b >= 1048576 ? '${(b / 1048576).toStringAsFixed(1)} MB' : '${(b / 1024).ceil()} kB';

  @override
  Widget build(BuildContext context) {
    final cores = CoresX(context);
    final ocupado = _etapa != null;
    return ListenableBuilder(
      listenable: _texto,
      builder: (context, _) {
        final n = _texto.text.characters.length;
        final podePublicar = !ocupado && (_texto.text.trim().isNotEmpty || _anexo != null) && n <= maxTextoPost;
        final proporcao = (n / maxTextoPost).clamp(0.0, 1.0);
        final corContador = n > maxTextoPost ? vermelhoX : (n > maxTextoPost - 20 ? amareloX : azulX);
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: ocupado ? null : () => Navigator.pop(context)),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton(onPressed: podePublicar ? _publicar : null, child: const Text('Publicar')),
              ),
            ],
          ),
          body: Column(children: [
            if (ocupado) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
                if (_semNome) ...[
                  TextField(
                    controller: _nome,
                    maxLength: maxNomeAutor,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Seu nome (aparece nos posts)'),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AvatarUsuario(servico: s, autor: s.meuId, nome: s.dados.meuNome.isEmpty ? '?' : s.dados.meuNome, raio: 21),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _texto,
                      enabled: !ocupado,
                      autofocus: true,
                      maxLines: null,
                      minLines: 4,
                      style: TextStyle(fontSize: 20, color: cores.texto),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'O que está acontecendo?',
                        hintStyle: TextStyle(fontSize: 20, color: cores.discreto),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.only(top: 10),
                      ),
                    ),
                  ),
                ]),
                if (_anexo != null) _Previa(caminho: _anexo!, aoRemover: ocupado ? null : () => setState(() => _anexo = null)),
                if (_anexo != null && !s.temInternet)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 54),
                    child: Text('Sem internet agora: foto e vídeo só podem ser enviados com internet.',
                        style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13)),
                  ),
                if (_etapa != null)
                  Padding(padding: const EdgeInsets.only(top: 12, left: 54), child: Text(_etapa!, style: TextStyle(color: cores.discreto))),
                if (_erro != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12, left: 54),
                    child: Text(_erro!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
              ]),
            ),
            const Divider(),
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(8, 4, 16, 4 + MediaQuery.of(context).viewInsets.bottom * 0),
                child: Row(children: [
                  IconButton(
                    tooltip: 'Foto ou vídeo',
                    onPressed: ocupado ? null : _escolher,
                    icon: const Icon(Icons.image_outlined, color: azulX),
                  ),
                  const Spacer(),
                  if (n > maxTextoPost - 20)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Text('${maxTextoPost - n}', style: TextStyle(color: n > maxTextoPost ? vermelhoX : cores.discreto, fontSize: 13)),
                    ),
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      value: proporcao,
                      strokeWidth: 2.6,
                      color: corContador,
                      backgroundColor: cores.borda,
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }
}

class _Previa extends StatelessWidget {
  const _Previa({required this.caminho, required this.aoRemover});
  final String caminho;
  final VoidCallback? aoRemover;

  @override
  Widget build(BuildContext context) {
    final cores = CoresX(context);
    final video = tipoDe(caminho) == TipoArquivo.video;
    final nome = caminho.split(Platform.pathSeparator).last;
    return Padding(
      padding: const EdgeInsets.only(top: 12, left: 54),
      child: Stack(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: video
              ? Container(
                  height: 160,
                  width: double.infinity,
                  color: const Color(0xFF0F1419),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.play_circle_fill_rounded, size: 52, color: Colors.white70),
                    const SizedBox(height: 6),
                    Text('Vídeo · até ${LimitesMidia.duracaoMaximaVideo} s, reduzido para 540p',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                  ]),
                )
              : Image.file(File(caminho),
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  cacheWidth: 900,
                  errorBuilder: (_, _, _) => Container(height: 100, color: cores.superficie, child: Center(child: Text(nome)))),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: InkResponse(
            onTap: aoRemover,
            child: Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
              child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
            ),
          ),
        ),
      ]),
    );
  }
}
