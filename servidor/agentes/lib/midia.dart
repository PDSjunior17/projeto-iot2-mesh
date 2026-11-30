// Fotos e vídeos de teste dos agentes (gerados por ferramentas/gerar_midias.py).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:rede_lora/src/arquivo.dart';


class ItemMidia {
  ItemMidia(this.id, this.caminho, this.tipo, this.descricao);
  final String id, caminho, tipo, descricao;
}

class Catalogo {
  Catalogo(this.itens, [this.pasta = '']);
  final List<ItemMidia> itens;
  final String pasta;

  static Catalogo ler(String pasta) {
    final f = File('$pasta/catalogo.json');
    if (!f.existsSync()) return Catalogo([], pasta);
    final lista = jsonDecode(f.readAsStringSync()) as List;
    return Catalogo([
      for (final m in lista)
        ItemMidia(m['id'], '$pasta/${m['arquivo']}', m['tipo'], m['descricao']),
    ], pasta);
  }

  ItemMidia? porId(String id) => itens.where((i) => i.id == id).firstOrNull;
  Map<String, String> get descricoes => {for (final i in itens) i.id: '${i.tipo == 'video' ? 'vídeo' : 'foto'}: ${i.descricao}'};
}

/// Cifra e envia o arquivo ao servidor, como o aplicativo faz. O nome (que leva o número de
/// ordem) só entra na referência: o servidor guarda apenas o conteúdo.
Future<ReferenciaArquivo> enviarArquivoAoServidor(String caminho, String url, String token) =>
    ServidorArquivos(url, token: token).enviar('arquivo', File(caminho).readAsBytesSync());

ReferenciaArquivo comNome(ReferenciaArquivo r, String nome) =>
    ReferenciaArquivo(multihash: r.multihash, semente: r.semente, nome: nome);

/// Baixa uma mídia de uma pessoa para a pasta [destino]; devolve (caminho, tipo) ou null.
Future<(String, String)?> baixarMidia(ReferenciaArquivo ref, String url, String destino) async {
  try {
    final Uint8List bytes = await ServidorArquivos(url).baixar(ref);
    final ehVideo = bytes.length > 12 && String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp';
    final ehPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
    final ext = ehVideo ? 'mp4' : (ehPng ? 'png' : 'jpg');
    await Directory(destino).create(recursive: true);
    final arq = File('$destino/${ref.multihashHex.substring(4, 20)}.$ext');
    await arq.writeAsBytes(bytes, flush: true);
    return (arq.path, ehVideo ? 'video' : 'foto');
  } on Object catch (e) {
    stderr.writeln('não consegui baixar a mídia: $e');
    return null;
  }
}
