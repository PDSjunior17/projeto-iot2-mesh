// lib/rede/ é cópia de flutter/rede_lora/lib/src/ (ver lib/rede/LEIAME.md).
// Falha se as duas versões ficarem diferentes, para o protocolo não divergir.
import 'dart:io';

import 'package:test/test.dart';

void main() {
  const origem = '../../flutter/rede_lora/lib/src';
  for (final f in ['protocolo', 'fragmentacao', 'compressao', 'cripto']) {
    test('lib/rede/$f.dart igual ao do aplicativo', () {
      final original = File('$origem/$f.dart');
      if (!original.existsSync()) {
        markTestSkipped('pasta do aplicativo não está aqui (cópia isolada do receptor)');
        return;
      }
      expect(File('lib/rede/$f.dart').readAsStringSync(), original.readAsStringSync(),
          reason: 'rode ./iniciar.sh (ou copie de $origem) para atualizar a cópia');
    });
  }
}
