import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora_v2/comum/arquivos.dart';

void main() {
  test('nome curto mantém a extensão e cabe em 15 bytes', () {
    expect(nomeCurto('foto.jpg'), 'foto.jpg');
    expect(nomeCurto('IMG_20261116_203015.jpg'), 'IMG_2026111.jpg');
    expect(nomeCurto('relatório de campo final.pdf'), 'relatório .pdf');
    expect(nomeCurto('arquivo_sem_extensao_muito_longo'), 'arquivo_sem_ext');
    for (final n in ['IMG_20261116_203015.jpg', 'relatório de campo final.pdf', 'vídeo çãõ çãõ çãõ.mp4']) {
      expect(utf8.encode(nomeCurto(n)).length, lessThanOrEqualTo(15));
    }
  });

  test('tipo pelo nome e pelo conteúdo', () {
    expect(tipoDe('/a/b/1234-foto.JPG'), TipoArquivo.imagem);
    expect(tipoDe('clipe.mp4'), TipoArquivo.video);
    expect(tipoDe('dados.csv'), TipoArquivo.outro);
    expect(extensaoPorConteudo([0xFF, 0xD8, 0xFF, 0xE0]), 'jpg');
    expect(extensaoPorConteudo([0x89, 0x50, 0x4E, 0x47, 0x0D]), 'png');
    expect(extensaoPorConteudo([0, 0, 0, 0x20, ...ascii.encode('ftypisom')]), 'mp4');
    expect(extensaoPorConteudo(ascii.encode('texto qualquer')), isNull);
  });

  test('nome que chegou cortado ganha a extensão do conteúdo', () {
    expect(nomeComExtensao('IMG_20261116_20', [0xFF, 0xD8, 0xFF]), 'IMG_20261116_20.jpg');
    expect(nomeComExtensao('foto.jpg', [0xFF, 0xD8, 0xFF]), 'foto.jpg');
    expect(nomeComExtensao('notas', ascii.encode('abc')), 'notas');
  });
}
