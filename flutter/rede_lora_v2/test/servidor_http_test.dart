// Fala de verdade com o túnel, forçando o caminho do DNS sobre HTTPS. Pulado se não houver internet.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora_v2/feed/servidor_http.dart';

void main() {
  setUpAll(() => HttpOverrides.global = null); // o flutter test bloqueia a rede por padrão
  test('resolve um nome por DNS sobre HTTPS', () async {
    final ip = await resolverPorDoh('example.com');
    if (ip == null) markTestSkipped('sem internet');
    expect(ip, matches(RegExp(r'^\d+\.\d+\.\d+\.\d+$')));
  });

  test('HTTPS sem usar o DNS do sistema (certificado conferido pelo nome)', () async {
    final c = clienteResiliente(semDnsDoSistema: true);
    try {
      final req = await c.getUrl(Uri.parse('https://example.com/'));
      final resp = await req.close();
      await resp.drain<void>();
      expect(resp.statusCode, 200);
    } on SocketException {
      markTestSkipped('sem internet');
    } finally {
      c.close(force: true);
    }
  });
}
