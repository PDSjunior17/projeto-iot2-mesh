// Mostra um arquivo recebido ou enviado: foto e vídeo aparecem aqui mesmo;
// o botão de baixar copia para a pasta "Download/Rede Lora".
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../comum/arquivos.dart';

class TelaArquivo extends StatefulWidget {
  const TelaArquivo({required this.caminho, required this.nome, super.key});
  final String caminho;
  final String nome;

  @override
  State<TelaArquivo> createState() => _TelaArquivoState();
}

class _TelaArquivoState extends State<TelaArquivo> {
  VideoPlayerController? _video;
  String? _erroVideo;
  bool _salvando = false;

  TipoArquivo get _tipo => tipoDe(widget.caminho);

  /// Nome para salvar: o da mensagem, com a extensão do arquivo guardado.
  String get _nomeParaSalvar {
    final e = extensaoDe(widget.caminho);
    final n = widget.nome.isEmpty ? 'arquivo' : widget.nome;
    return e.isEmpty || extensaoDe(n) == e ? n : '$n.$e';
  }

  @override
  void initState() {
    super.initState();
    if (_tipo == TipoArquivo.video) _prepararVideo();
  }

  Future<void> _prepararVideo() async {
    final v = VideoPlayerController.file(File(widget.caminho));
    try {
      await v.initialize();
      v.addListener(() {
        if (mounted) setState(() {});
      });
      if (!mounted) {
        await v.dispose();
        return;
      }
      setState(() => _video = v);
      await v.play();
    } on Object catch (e) {
      await v.dispose();
      if (mounted) setState(() => _erroVideo = '$e');
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  Future<void> _baixar() async {
    setState(() => _salvando = true);
    final avisos = ScaffoldMessenger.of(context);
    try {
      final onde = await salvarEmDownloads(widget.caminho, _nomeParaSalvar);
      avisos.showSnackBar(SnackBar(content: Text('Salvo em $onde')));
    } on Object catch (e) {
      avisos.showSnackBar(SnackBar(content: Text('Não foi possível salvar: $e')));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Widget _generico(IconData icone, String aviso) {
    final tam = File(widget.caminho).existsSync() ? File(widget.caminho).lengthSync() : 0;
    final texto = tam >= 1024 * 1024 ? '${(tam / (1024 * 1024)).toStringAsFixed(1)} MB' : '${(tam / 1024).ceil()} kB';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icone, size: 72, color: Colors.white70),
        const SizedBox(height: 16),
        Text(_nomeParaSalvar, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(texto, style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 16),
        Text(aviso, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
      ]),
    );
  }

  Widget _corpo() {
    switch (_tipo) {
      case TipoArquivo.imagem:
        return InteractiveViewer(
          maxScale: 6,
          child: Center(
            child: Image.file(File(widget.caminho),
                errorBuilder: (_, _, _) => _generico(Icons.broken_image_rounded, 'Não foi possível mostrar esta imagem.')),
          ),
        );
      case TipoArquivo.video:
        final v = _video;
        if (_erroVideo != null) {
          return _generico(Icons.movie_rounded, 'Este aparelho não consegue reproduzir o vídeo aqui. Toque em baixar e abra pela pasta Download/Rede Lora.');
        }
        if (v == null) return const CircularProgressIndicator(color: Colors.white);
        return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(
            child: GestureDetector(
              onTap: () => v.value.isPlaying ? v.pause() : v.play(),
              child: Stack(alignment: Alignment.center, children: [
                AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)),
                if (!v.value.isPlaying) const Icon(Icons.play_circle_fill_rounded, size: 72, color: Colors.white70),
              ]),
            ),
          ),
          VideoProgressIndicator(v, allowScrubbing: true, padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16)),
        ]);
      case TipoArquivo.outro:
        return _generico(Icons.insert_drive_file_rounded, 'Toque em baixar para salvar em Download/Rede Lora e abrir com outro aplicativo.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(_nomeParaSalvar, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: 'Baixar para Download/Rede Lora',
              onPressed: _salvando ? null : _baixar,
              icon: _salvando
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.download_rounded),
            ),
          ],
        ),
        body: SafeArea(child: Center(child: _corpo())),
      );
}
