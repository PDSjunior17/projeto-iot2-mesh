import 'package:receptor_rede_lora/leitura.dart';
import 'package:test/test.dart';

void main() {
  test('leituras válidas', () {
    expect(Leitura.ler('T=23.5;U=61.0')!.valores, {'T': 23.5, 'U': 61.0});
    expect(Leitura.ler('bat=87')!.valores['bat'], isA<int>());
    expect(Leitura.ler(' T = -4.2 ; U=10; ')!.valores, {'T': -4.2, 'U': 10});
    expect(Leitura.ler('temperatura_ext=1')!.valores.keys, ['temperatura_ext']);
  });

  test('não são leituras', () {
    for (final t in ['', 'ok led on', 'led=on;intervalo=60', 'T=', 'T=1;;U=2', '1T=2', 'T=1.', 'T=1e5', 'chave_com_mais_de_16=1', '_idade=5']) {
      expect(Leitura.ler(t), isNull, reason: t);
    }
  });

  test('chaves de controle e hora da medição', () {
    final l = Leitura.ler('T=20.0;_idade=600;_seq=12')!;
    expect(l.valores, {'T': 20.0});
    expect(l.controle, {'_idade': 600, '_seq': 12});
    final chegada = DateTime.utc(2026, 12, 7, 12);
    expect(l.medidoEm(chegada), DateTime.utc(2026, 12, 7, 11, 50));
    expect(Leitura.ler('T=1')!.medidoEm(chegada), isNull);
  });
}
