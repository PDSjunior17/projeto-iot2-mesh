import 'dart:convert';

import 'package:anunciador_rede_lora/anuncio.dart';
import 'package:test/test.dart';

void main() {
  test('lê o hostname do túnel', () {
    expect(urlDoTunel('{"hostname":"a-b-c.trycloudflare.com"}'), 'https://a-b-c.trycloudflare.com');
    expect(urlDoTunel('{"hostname":""}'), isNull);
    expect(urlDoTunel('lixo'), isNull);
  });
  test('o anúncio tem url e token', () {
    final j = jsonDecode(montarAnuncio('https://x.exemplo', 'tk')) as Map;
    expect(j, {'url': 'https://x.exemplo', 'token': 'tk'});
  });
  test('o aviso de saída não tem url', () {
    expect((jsonDecode(anuncioVazio) as Map).containsKey('url'), isFalse);
  });
}
