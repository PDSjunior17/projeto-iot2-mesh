// Teste contra o Firebase de verdade (rede-lora). Só roda com ESTACAO_EMAIL e ESTACAO_SENHA
// no ambiente (conta autorizada em /admins); sem elas é pulado.
import 'dart:io';

import 'package:estacao_app/analise.dart';
import 'package:estacao_app/firebase_rest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final email = Platform.environment['ESTACAO_EMAIL'];
  final senha = Platform.environment['ESTACAO_SENHA'];
  final pular = email == null || senha == null ? 'sem ESTACAO_EMAIL/ESTACAO_SENHA' : null;

  test('login, estações, leituras, análise e comando', () async {
    final fb = FirebaseRest();
    await fb.entrar(email!, senha!);
    expect(await fb.autorizado(), isTrue);
    final es = await fb.estacoes();
    final e8 = es.firstWhere((e) => e.id == '000000E8');
    print('E8 última: ${e8.ultima} em ${e8.ultimaEm}');
    final ls = await fb.leituras('000000E8', DateTime.now().subtract(const Duration(hours: 6)));
    print('${ls.length} leituras em 6 h; luz: min/max/média = '
        '${estatistica(ls, 'luz')?.minimo}/${estatistica(ls, 'luz')?.maximo}/${estatistica(ls, 'luz')?.media.toStringAsFixed(1)}');
    expect(ls, isNotEmpty);
    await fb.enviarComando('000000E8', 'display 3');
    final cs = await fb.comandos('000000E8');
    expect(cs.first.texto, 'display 3');
    print('comando criado: ${cs.first.id} ${cs.first.estado}');
    // As regras recusam o que o site não pode mandar:
    await expectLater(fb.enviarComando('000000E8', 'apagar tudo'), throwsA(isA<ErroFirebase>()));
  }, skip: pular, timeout: const Timeout(Duration(minutes: 2)));
}
