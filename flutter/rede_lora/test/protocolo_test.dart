import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora/rede_lora.dart';

// Os mesmos vetores usados pelo teste nativo C++ (tools/gerar_vetores.py).
final vetores = jsonDecode(File('../../test_vectors/vetores.json').readAsStringSync()) as Map<String, dynamic>;

Uint8List deHex(String h) =>
    Uint8List.fromList([for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
String paraHex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  group('vetores', () {
    for (final v in (vetores['validos'] as List).cast<Map<String, dynamic>>()) {
      test('válido: ${v['nome']}', () {
        final p = Pacote.decodificar(deHex(v['hex']))!;
        expect(p.idi.index, v['idi']);
        expect(p.flags, v['flags']);
        expect(p.ttl, v['ttl']);
        expect(p.msgId, v['msg_id']);
        if (v.containsKey('destino')) expect(p.destino, v['destino']);
        if (v.containsKey('remetente')) expect(p.remetente, v['remetente']);
        if (v.containsKey('n_blocos')) expect(p.nBlocos, v['n_blocos']);
        if (v.containsKey('bloco')) expect(p.bloco, v['bloco']);
        if (v.containsKey('parte')) expect(p.parte, v['parte']);
        if (v.containsKey('total_partes')) expect(p.totalPartes, v['total_partes']);
        if (v.containsKey('n_pendentes')) expect(p.nPendentes, v['n_pendentes']);
        if (v.containsKey('dados')) expect(paraHex(p.dados), v['dados']);
        if (v.containsKey('faltando')) {
          final faltando = [for (var i = 0; i < 256; i++) if (p.faltando(i)) i];
          expect(faltando, v['faltando']);
        }
        expect(paraHex(p.codificar()), v['hex']);
      });
    }
    for (final v in (vetores['invalidos'] as List).cast<Map<String, dynamic>>()) {
      test('inválido: ${v['nome']}', () => expect(Pacote.decodificar(deHex(v['hex'])), isNull));
    }
  });

  group('fragmentação', () {
    for (final tam in [0, 1, 114, 115, 121, 242, 243, 1000, maxMensagem]) {
      test('$tam bytes', () {
        final dados = Uint8List.fromList(List.generate(tam, (i) => (i * 7) ^ (i >> 3)));
        final pacotes = fragmentar(const Envelope(msgId: 0xDEADBEEF, destino: 2, remetente: 1), dados);
        expect(pacotes.length, tam <= maxDadosMsg ? 1 : 1 + (tam + tamBloco - 1) ~/ tamBloco);
        final r = Remontador();
        MensagemCompleta? m;
        for (final p in pacotes.reversed) {
          expect(p.length, lessThanOrEqualTo(maxPacote));
          m ??= r.alimentar(Pacote.decodificar(p)!);
          r.alimentar(Pacote.decodificar(p)!); // duplicata
        }
        expect(m!.dados, dados);
        expect(r.pendentes, 0);
      });
    }
    test('grande demais', () {
      expect(() => fragmentar(const Envelope(msgId: 1, destino: 2, remetente: 3), Uint8List(maxMensagem + 1)),
          throwsArgumentError);
    });
  });

  group('compressão', () {
    test('lê deflate cru gerado pela zlib (mesmo formato do ESP32)', () {
      final v = (vetores['compressao'] as List).first as Map<String, dynamic>;
      expect(utf8.decode(descomprimir(deHex(v['deflate_cru']))), v['texto']);
    });
    test('ida e volta', () {
      final r = Random(42);
      for (final dados in [Uint8List(0), utf8.encode('Olá rede LoRa! ' * 50), Uint8List.fromList(List.generate(5000, (_) => r.nextInt(256)))]) {
        expect(descomprimir(comprimir(dados), maxSaida: 1 << 20), dados);
      }
    });
    test('inválido', () => expect(() => descomprimir([0xFF, 0xFF, 0xFF]), throwsFormatException));
  });
}
