// Arquivos recebidos e enviados: tipo, nome curto para a rede e cópia para a pasta pública.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

enum TipoArquivo { imagem, video, outro }

const _imagens = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'};
const _videos = {'mp4', 'm4v', 'mov', '3gp', 'webm', 'mkv'};
const _mimes = {
  'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'gif': 'image/gif', 'webp': 'image/webp',
  'bmp': 'image/bmp', 'mp4': 'video/mp4', 'm4v': 'video/mp4', 'mov': 'video/quicktime', '3gp': 'video/3gpp',
  'webm': 'video/webm', 'mkv': 'video/x-matroska', 'pdf': 'application/pdf', 'txt': 'text/plain',
  'csv': 'text/csv', 'zip': 'application/zip', 'mp3': 'audio/mpeg', 'ogg': 'audio/ogg', 'wav': 'audio/wav',
};

/// Extensão em minúsculas, sem o ponto ('' se não houver).
String extensaoDe(String nome) {
  final base = nome.split(RegExp(r'[/\\]')).last;
  final i = base.lastIndexOf('.');
  return i <= 0 || i == base.length - 1 ? '' : base.substring(i + 1).toLowerCase();
}

TipoArquivo tipoDe(String nome) {
  final e = extensaoDe(nome);
  return _imagens.contains(e) ? TipoArquivo.imagem : (_videos.contains(e) ? TipoArquivo.video : TipoArquivo.outro);
}

String mimeDe(String nome) => _mimes[extensaoDe(nome)] ?? 'application/octet-stream';

/// O nome viaja pela rede em até [limite] bytes: corta o meio e mantém a
/// extensão, para quem recebe saber o tipo do arquivo.
String nomeCurto(String nome, {int limite = 15}) {
  if (utf8.encode(nome).length <= limite) return nome;
  final e = extensaoDe(nome);
  final sufixo = e.isEmpty || e.length > 5 ? '' : '.${nome.substring(nome.length - e.length)}';
  var base = sufixo.isEmpty ? nome : nome.substring(0, nome.length - sufixo.length);
  while (base.isNotEmpty && utf8.encode(base + sufixo).length > limite) {
    base = base.substring(0, base.length - 1);
  }
  return base + sufixo;
}

/// Tipo pelos primeiros bytes do conteúdo (para nomes que chegaram sem extensão).
String? extensaoPorConteudo(List<int> b) {
  bool tem(int pos, List<int> v) {
    if (b.length < pos + v.length) return false;
    for (var i = 0; i < v.length; i++) {
      if (b[pos + i] != v[i]) return false;
    }
    return true;
  }

  if (tem(0, [0xFF, 0xD8, 0xFF])) return 'jpg';
  if (tem(0, [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (tem(0, ascii.encode('GIF8'))) return 'gif';
  if (tem(0, ascii.encode('RIFF')) && tem(8, ascii.encode('WEBP'))) return 'webp';
  if (tem(4, ascii.encode('ftyp'))) return tem(8, ascii.encode('qt')) ? 'mov' : 'mp4';
  if (tem(0, [0x1A, 0x45, 0xDF, 0xA3])) return 'webm';
  if (tem(0, ascii.encode('%PDF'))) return 'pdf';
  return null;
}

/// Acrescenta a extensão descoberta no conteúdo quando o nome não tem uma conhecida.
String nomeComExtensao(String nome, List<int> conteudo) {
  if (_mimes.containsKey(extensaoDe(nome))) return nome;
  final e = extensaoPorConteudo(conteudo);
  return e == null ? nome : '$nome.$e';
}

const _canal = MethodChannel('rede_lora/arquivos');

/// Copia o arquivo para a pasta pública "Download/Rede Lora" e devolve onde ficou
/// (texto para mostrar ao usuário).
Future<String> salvarEmDownloads(String origem, String nome) async {
  nome = nome.replaceAll(RegExp(r'[/\\]'), '_');
  if (Platform.isAndroid) {
    final onde = await _canal.invokeMethod<String>('salvarEmDownloads', {'origem': origem, 'nome': nome, 'mime': mimeDe(nome)});
    return onde ?? 'Download/Rede Lora/$nome';
  }
  final base = (await getDownloadsDirectory())?.path ?? '${Platform.environment['HOME'] ?? '.'}${Platform.pathSeparator}Downloads';
  final pasta = Directory('$base${Platform.pathSeparator}Rede Lora');
  await pasta.create(recursive: true);
  var destino = File('${pasta.path}${Platform.pathSeparator}$nome');
  for (var n = 1; destino.existsSync(); n++) {
    final e = extensaoDe(nome);
    final semExt = e.isEmpty ? nome : nome.substring(0, nome.length - e.length - 1);
    destino = File('${pasta.path}${Platform.pathSeparator}$semExt ($n)${e.isEmpty ? '' : '.$e'}');
  }
  await File(origem).copy(destino.path);
  return destino.path;
}
