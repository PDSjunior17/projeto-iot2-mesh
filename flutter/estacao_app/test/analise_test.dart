import 'package:estacao_app/analise.dart';
import 'package:estacao_app/firebase_rest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 13, 10);
  Leitura l(int min, double luz) => Leitura(t0.add(Duration(minutes: min)), {'luz': luz});

  test('mínimo, máximo, média e desvio', () {
    final s = estatistica([l(0, 10), l(10, 20), l(20, 30)], 'luz')!;
    expect(s.n, 3);
    expect(s.minimo, 10);
    expect(s.maximo, 30);
    expect(s.media, 20);
    expect(s.desvio, closeTo(10, 1e-9));
    expect(s.maximoEm, t0.add(const Duration(minutes: 20)));
  });

  test('tendência: +10 a cada 10 min = +60 por hora, subindo', () {
    final s = estatistica([l(20, 30), l(0, 10), l(10, 20)], 'luz')!; // fora de ordem
    expect(s.tendenciaPorHora, closeTo(60, 1e-9));
    expect(s.tendencia, 'subindo');
  });

  test('constante é estável; variável ausente dá null', () {
    expect(estatistica([l(0, 5), l(5, 5)], 'luz')!.tendencia, 'estável');
    expect(estatistica([l(0, 5)], 'T'), isNull);
  });

  test('valores REST do Firestore', () {
    final c = camposDart({
      'n': {'integerValue': '7'},
      'x': {'doubleValue': 1.5},
      's': {'stringValue': 'oi'},
      't': {'timestampValue': '2026-12-13T10:00:00Z'},
      'm': {
        'mapValue': {
          'fields': {
            'luz': {'integerValue': '83'}
          }
        }
      },
    });
    expect(c['n'], 7);
    expect(c['x'], 1.5);
    expect(c['s'], 'oi');
    expect(c['t'], DateTime.utc(2026, 12, 13, 10));
    expect((c['m'] as Map)['luz'], 83);
    expect(valorFirestore(3), {'integerValue': '3'});
    expect(valorFirestore(null), {'nullValue': 'NULL_VALUE'});
  });
}
