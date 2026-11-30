// Teste de ponta a ponta com o servidor de arquivos de verdade (servidor/ipfs):
//   dart run tool/teste_ipfs.dart http://localhost:8090 <token> [tamanho_em_MB]
// Envia um arquivo cifrado, baixa pela referência (como o destinatário faria) e confere.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:rede_lora/src/arquivo.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln('uso: dart run tool/teste_ipfs.dart <url> <token>');
    exit(2);
  }
  var falhas = 0;
  void verificar(bool ok, String d) {
    stdout.writeln('${ok ? 'PASSOU' : 'FALHOU'}  $d');
    if (!ok) falhas++;
  }

  final servidor = ServidorArquivos(args[0], token: args[1]);
  final tamanho = args.length > 2 ? (double.parse(args[2]) * 1024 * 1024).round() : 200000;
  final r = Random(7);
  final arquivo = Uint8List.fromList(List.generate(tamanho, (_) => r.nextInt(256)));
  final ref = await servidor.enviar('foto de teste.jpg', arquivo);
  verificar(ref.multihash[0] == 0x12 && ref.nome == 'foto de teste.j', 'envio devolveu a referência (${ref.multihashHex.substring(0, 16)}...)');

  // A referência atravessa a rede como bytes; do outro lado só existe ela.
  final doOutroLado = ReferenciaArquivo.ler(ref.codificar())!;
  final baixado = await ServidorArquivos(args[0]).baixar(doOutroLado);
  verificar(baixado.length == arquivo.length && _iguais(baixado, arquivo), 'download sem token + decifragem: conteúdo idêntico');

  // No servidor só existem bytes cifrados.
  final http = HttpClient();
  final resp = await (await http.getUrl(Uri.parse('${args[0]}/arquivos/${ref.multihashHex}'))).close();
  final cru = BytesBuilder();
  await resp.forEach(cru.add);
  http.close();
  final bytes = cru.takeBytes();
  verificar(bytes.length == arquivo.length + 16 && !_iguais(bytes.sublist(0, 64), arquivo.sublist(0, 64)),
      'o servidor guarda o arquivo cifrado (${bytes.length} B)');

  // Semente errada: não abre.
  final errada = ReferenciaArquivo(multihash: ref.multihash, semente: Uint8List(16), nome: ref.nome);
  var recusou = false;
  try {
    await servidor.baixar(errada);
  } on FormatException {
    recusou = true;
  }
  verificar(recusou, 'referência com a semente errada não abre o arquivo');

  // Token errado: o envio é recusado.
  var negado = false;
  try {
    await ServidorArquivos(args[0], token: 'errado').enviar('x', [1, 2, 3]);
  } on HttpException {
    negado = true;
  }
  verificar(negado, 'envio com token errado é recusado');
  stdout.writeln(falhas == 0 ? 'RESULTADO: tudo passou' : 'RESULTADO: $falhas falha(s)');
  exit(falhas == 0 ? 0 : 1);
}

bool _iguais(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
