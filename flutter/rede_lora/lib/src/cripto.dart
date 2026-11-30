/// Criptografia ponta a ponta (segurança nível 1). Ver docs/criptografia.md.
///
/// Igual, byte a byte, a arduino/RedeLoRa/src/cripto.cpp: os dois são testados
/// com os mesmos vetores (test_vectors/cripto.json).
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'protocolo.dart';

const int tamChave = 32;
const int sobraIndividual = 32 + 16; // chave efêmera + autenticador
const int sobraGrupo = 24 + 16; // nonce + autenticador

final _x25519 = X25519();
final _aead = Xchacha20.poly1305Aead();
final _blake256 = Blake2b(hashLengthInBytes: 32);
final _aleatorio = Random.secure();

Uint8List _sortear(int n) => Uint8List.fromList(List.generate(n, (_) => _aleatorio.nextInt(256)));

Future<Uint8List> _h256(List<List<int>> partes) async =>
    Uint8List.fromList((await _blake256.hash([for (final p in partes) ...p])).bytes);

int _u32(List<int> b) => b[0] | (b[1] << 8) | (b[2] << 16) | (b[3] << 24);

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

Uint8List _ad(int remetente, int destino, int flags) => (ByteData(9)
      ..setUint32(0, remetente, Endian.little)
      ..setUint32(4, destino, Endian.little)
      ..setUint8(8, flags & Flags.mascara))
    .buffer
    .asUint8List();

Future<Uint8List> _dh(Uint8List privada, Uint8List publica) async {
  final par = await _x25519.newKeyPairFromSeed(privada);
  final segredo = await _x25519.sharedSecretKey(
      keyPair: par, remotePublicKey: SimplePublicKey(publica, type: KeyPairType.x25519));
  return Uint8List.fromList(await segredo.extractBytes());
}

bool _tudoZero(List<int> b) => b.every((x) => x == 0);

/// Par de chaves X25519 do usuário. A privada nunca sai do aparelho.
class ParDeChaves {
  ParDeChaves._(this.privada, this.publica, this.id);

  final Uint8List privada;
  final Uint8List publica;

  /// ID do usuário na rede: 4 primeiros bytes do BLAKE2b-256 da chave pública.
  final int id;

  /// Sorteia um par novo (o ID nunca é 0).
  static Future<ParDeChaves> gerar() async {
    while (true) {
      final par = await daPrivada(_sortear(tamChave));
      if (par.id != 0) return par;
    }
  }

  /// Reconstrói o par a partir da chave privada guardada.
  static Future<ParDeChaves> daPrivada(List<int> privada) async {
    final priv = Uint8List.fromList(privada);
    final par = await _x25519.newKeyPairFromSeed(priv);
    final pub = Uint8List.fromList((await par.extractPublicKey()).bytes);
    return ParDeChaves._(priv, pub, await idDaChave(pub));
  }

  /// Código para QR code ou copiar e colar.
  String codigo([String nome = '']) => codigoDeContato(publica, nome);
}

Future<int> idDaChave(List<int> publica) async => _u32(await _h256([publica]));

Future<Uint8List> _chaveDaMensagem(Uint8List dhE, Uint8List dhS, List<int> e, List<int> s, List<int> r) =>
    _h256([utf8.encode('RedeLoRa-n1-msg'), dhE, dhS, e, s, r]);

/// Cifra [dados] para o dono de [pubDestino]. Saída: efêmera(32) cifrado mac(16).
/// [efemera] só é passada nos testes; em uso normal é sorteada.
Future<Uint8List> cifrar(ParDeChaves meu, List<int> pubDestino, int remetente, int destino, int flags, List<int> dados,
    {List<int>? efemera}) async {
  final e = Uint8List.fromList(efemera ?? _sortear(32));
  final dest = Uint8List.fromList(pubDestino);
  final ePub = Uint8List.fromList((await (await _x25519.newKeyPairFromSeed(e)).extractPublicKey()).bytes);
  final dhE = await _dh(e, dest), dhS = await _dh(meu.privada, dest);
  if (_tudoZero(dhE) || _tudoZero(dhS)) throw ArgumentError('chave pública inválida');
  final k = await _chaveDaMensagem(dhE, dhS, ePub, meu.publica, dest);
  // Nonce fixo: a chave nunca se repete (efêmera nova a cada mensagem).
  final caixa = await _aead.encrypt(dados,
      secretKey: SecretKey(k), nonce: Uint8List(24), aad: _ad(remetente, destino, flags));
  return Uint8List.fromList([...ePub, ...caixa.cipherText, ...caixa.mac.bytes]);
}

/// Devolve o conteúdo, ou null se não é para mim, foi adulterado ou não veio
/// de [pubRemetente].
Future<Uint8List?> decifrar(
    ParDeChaves meu, List<int> pubRemetente, int remetente, int destino, int flags, List<int> dados) async {
  if (dados.length < sobraIndividual) return null;
  final n = dados.length - sobraIndividual;
  final ePub = Uint8List.fromList(dados.sublist(0, 32));
  final rem = Uint8List.fromList(pubRemetente);
  final dhE = await _dh(meu.privada, ePub), dhS = await _dh(meu.privada, rem);
  if (_tudoZero(dhE) || _tudoZero(dhS)) return null;
  final k = await _chaveDaMensagem(dhE, dhS, ePub, rem, meu.publica);
  try {
    final claro = await _aead.decrypt(
        SecretBox(dados.sublist(32, 32 + n), nonce: Uint8List(24), mac: Mac(dados.sublist(32 + n))),
        secretKey: SecretKey(k),
        aad: _ad(remetente, destino, flags));
    return Uint8List.fromList(claro);
  } on SecretBoxAuthenticationError {
    return null;
  }
}

/// Grupo privado: quem sabe o nome e a senha chega à mesma chave e ao mesmo ID.
class GrupoPrivado {
  GrupoPrivado._(this.nome, this.chave, this.id);

  final String nome;
  final Uint8List chave;
  final int id;

  /// Lento de propósito (Argon2id, 32 kB, 4 passadas): calcule uma vez e guarde.
  static Future<GrupoPrivado> entrar(String nome, String senha) async {
    final sal = (await Blake2b(hashLengthInBytes: 16).hash(utf8.encode('RedeLoRa-grupo:$nome'))).bytes;
    final argon = Argon2id(parallelism: 1, memory: 32, iterations: 4, hashLength: 32);
    final k = await argon.deriveKey(secretKey: SecretKey(utf8.encode(senha)), nonce: sal);
    return daChave(nome, await k.extractBytes());
  }

  /// A partir da chave já calculada e guardada.
  static Future<GrupoPrivado> daChave(String nome, List<int> chave) async {
    final id = _u32(await _h256([utf8.encode('RedeLoRa-grupo-id'), chave]));
    return GrupoPrivado._(nome, Uint8List.fromList(chave), id == 0 ? 1 : id);
  }

  /// Saída: nonce(24) cifrado mac(16). [nonce] só é passado nos testes.
  Future<Uint8List> cifrar(int remetente, int flags, List<int> dados, {List<int>? nonce}) async {
    final n = Uint8List.fromList(nonce ?? _sortear(24));
    final caixa = await _aead.encrypt(dados, secretKey: SecretKey(chave), nonce: n, aad: _ad(remetente, id, flags));
    return Uint8List.fromList([...n, ...caixa.cipherText, ...caixa.mac.bytes]);
  }

  Future<Uint8List?> decifrar(int remetente, int flags, List<int> dados) async {
    if (dados.length < sobraGrupo) return null;
    final n = dados.length - sobraGrupo;
    try {
      final claro = await _aead.decrypt(
          SecretBox(dados.sublist(24, 24 + n), nonce: dados.sublist(0, 24), mac: Mac(dados.sublist(24 + n))),
          secretKey: SecretKey(chave),
          aad: _ad(remetente, id, flags));
      return Uint8List.fromList(claro);
    } on SecretBoxAuthenticationError {
      return null;
    }
  }
}

/// "RL1:" + chave pública em hexadecimal + opcionalmente ":" + nome.
String codigoDeContato(List<int> publica, [String nome = '']) => 'RL1:${_hex(publica)}${nome.isEmpty ? '' : ':$nome'}';

class ContatoLido {
  ContatoLido(this.publica, this.nome);
  final Uint8List publica;
  final String nome;
}

/// null se o código for inválido.
ContatoLido? lerCodigoDeContato(String codigo) {
  final m = RegExp(r'^RL1:([0-9a-fA-F]{64})(?::(.*))?$', dotAll: true).firstMatch(codigo.trim());
  if (m == null) return null;
  final h = m.group(1)!;
  final pub = Uint8List.fromList([for (var i = 0; i < 64; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
  return ContatoLido(pub, m.group(2) ?? '');
}
