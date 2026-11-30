// Moderação do feed: o moderador assina comandos com a chave privada Ed25519 e todo
// aplicativo confere a assinatura com a chave pública embutida. Como o grupo é público e
// o remetente pode ser falsificado, só a assinatura vale; o firmware não participa.
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'modelo.dart';

/// Chave pública do moderador (32 bytes, hex). Pode ser trocada na compilação com
/// `--dart-define=MOD_PUB=<hex>`.
const String chavePublicaModerador =
    String.fromEnvironment('MOD_PUB', defaultValue: 'cf811f530bf292ced9eca27961f409fd2f0af74cf61765d38391d0a38c750c27');

/// O que o moderador pode fazer. A letra é a que viaja na mensagem.
enum Sancao {
  apagarPost('p'),
  apagarComentario('c'),
  bloquear('b'),
  liberar('u');

  const Sancao(this.letra);
  final String letra;

  static Sancao? daLetra(String l) => values.where((s) => s.letra == l).firstOrNull;
}

final _ed = Ed25519();

/// O que é assinado: o tipo do comando, o alvo e o número de ordem (impede reaproveitar
/// uma assinatura em outro comando; o número também decide qual de dois comandos é o mais novo).
List<int> _carga(String letra, String alvo, int hlc) => utf8.encode('rede-lora-mod1|$letra|$alvo|${hlcParaTexto(hlc)}');

String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');
List<int>? _deB64(String s) {
  try {
    return base64Url.decode(base64Url.normalize(s));
  } on FormatException {
    return null;
  }
}

/// Alvo válido para o tipo: referência de post/comentário ou ID de usuário (8 dígitos hex).
bool alvoValido(Sancao s, String alvo) =>
    (s == Sancao.bloquear || s == Sancao.liberar) ? RegExp(r'^[0-9A-F]{8}$').hasMatch(alvo) : refValida(alvo);

/// Assina um comando. [semente] é a chave privada do moderador (32 bytes).
Future<String> assinarComando(Sancao s, String alvo, int hlc, List<int> semente) async {
  final par = await _ed.newKeyPairFromSeed(semente);
  final ass = await _ed.sign(_carga(s.letra, alvo, hlc), keyPair: par);
  return _b64(ass.bytes);
}

/// A assinatura confere com a chave pública do moderador?
Future<bool> comandoValido(String letra, String alvo, int hlc, String assinatura, {String publica = chavePublicaModerador}) async {
  final bytes = _deB64(assinatura);
  if (bytes == null || bytes.length != 64) return false;
  final sancao = Sancao.daLetra(letra);
  if (sancao == null || !alvoValido(sancao, alvo)) return false;
  return _ed.verify(
    _carga(letra, alvo, hlc),
    signature: Signature(bytes, publicKey: SimplePublicKey(_hex(publica), type: KeyPairType.ed25519)),
  );
}

List<int> _hex(String h) => [for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];

/// Chave pública (hex) de uma semente.
Future<String> publicaDaSemente(List<int> semente) async {
  final par = await _ed.newKeyPairFromSeed(semente);
  return (await par.extractPublicKey()).bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
}

/// Uma semente digitada pelo moderador: 64 caracteres hex, que precisam combinar com a chave pública embutida.
Future<Uint8List?> lerSementeModerador(String texto, {String publica = chavePublicaModerador}) async {
  final t = texto.trim().toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(t)) return null;
  final semente = Uint8List.fromList(_hex(t));
  return await publicaDaSemente(semente) == publica ? semente : null;
}
