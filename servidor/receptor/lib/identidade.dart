// Criptografia nível 1 do receptor (opcional): chave própria e contatos das estações.
// Ver docs/criptografia.md.
import 'dart:io';
import 'dart:typed_data';

import 'rede/cripto.dart';

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// Lê a chave privada de [caminho] (64 dígitos hexadecimais) ou gera uma nova e guarda.
Future<ParDeChaves> carregarOuCriarChave(String caminho, {void Function(String)? log}) async {
  final f = File(caminho);
  if (f.existsSync()) {
    final h = f.readAsStringSync().trim();
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(h)) {
      throw FormatException('$caminho não tem uma chave válida (64 dígitos hexadecimais)');
    }
    final priv = Uint8List.fromList([for (var i = 0; i < 64; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
    return ParDeChaves.daPrivada(priv);
  }
  final par = await ParDeChaves.gerar();
  f.parent.createSync(recursive: true);
  f.writeAsStringSync('${_hex(par.privada)}\n');
  if (!Platform.isWindows) {
    await Process.run('chmod', ['600', f.path]);
  }
  log?.call('chave nova gerada em $caminho (guarde uma cópia: sem ela as estações precisam ser reconfiguradas)');
  return par;
}

/// Códigos "RL1:..." das estações → mapa ID → chave pública.
Future<Map<int, Uint8List>> lerContatos(List<String> codigos, {void Function(String)? log}) async {
  final saida = <int, Uint8List>{};
  for (final c in codigos) {
    final lido = lerCodigoDeContato(c);
    if (lido == null) {
      log?.call('AVISO: código de contato inválido ignorado: $c');
      continue;
    }
    saida[await idDaChave(lido.publica)] = lido.publica;
  }
  return saida;
}
