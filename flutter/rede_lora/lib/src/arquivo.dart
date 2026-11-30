/// Arquivos grandes: o conteúdo vai cifrado para um servidor IPFS e só a
/// referência (onde está + a semente da chave) viaja pela rede LoRa, num pacote
/// IDI 3. Ver docs/arquivos_ipfs.md. Igual a arduino/RedeLoRa/src/arquivo.cpp.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const int tamMultihash = 34; // 0x12 0x20 + SHA-256 (o CID v0 em binário)
const int tamSemente = 16;
const int maxNomeArquivo = 15; // cabe num pacote mesmo com a criptografia nível 1

final _aead = Xchacha20.poly1305Aead();
final _aleatorio = Random.secure();

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
Uint8List _deHex(String h) =>
    Uint8List.fromList([for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);

Future<SecretKey> _chave(List<int> semente) async =>
    SecretKey((await Blake2b(hashLengthInBytes: 32).hash([...utf8.encode('RedeLoRa-arquivo'), ...semente])).bytes);

/// O que viaja pela rede no lugar do arquivo.
class ReferenciaArquivo {
  ReferenciaArquivo({required List<int> multihash, required List<int> semente, String nome = ''})
      : multihash = Uint8List.fromList(multihash),
        semente = Uint8List.fromList(semente),
        nome = _cortar(nome) {
    if (this.multihash.length != tamMultihash || this.multihash[0] != 0x12 || this.multihash[1] != 0x20) {
      throw ArgumentError('multihash inválido');
    }
    if (this.semente.length != tamSemente) throw ArgumentError('semente inválida');
  }

  final Uint8List multihash;
  final Uint8List semente;

  /// Nome do arquivo (cortado em 15 bytes UTF-8).
  final String nome;

  /// Identificador para a URL do servidor.
  String get multihashHex => _hex(multihash);

  static String _cortar(String nome) {
    var b = utf8.encode(nome);
    while (b.length > maxNomeArquivo) {
      nome = nome.substring(0, nome.length - 1);
      b = utf8.encode(nome);
    }
    return nome;
  }

  /// versão(1)=1 multihash(34) semente(16) nome(0..15)
  Uint8List codificar() => Uint8List.fromList([1, ...multihash, ...semente, ...utf8.encode(nome)]);

  /// null se os bytes não forem uma referência válida.
  static ReferenciaArquivo? ler(List<int> d) {
    const fixo = 1 + tamMultihash + tamSemente;
    if (d.length < fixo || d.length > fixo + maxNomeArquivo || d[0] != 1 || d[1] != 0x12 || d[2] != 0x20) return null;
    return ReferenciaArquivo(
        multihash: d.sublist(1, 1 + tamMultihash),
        semente: d.sublist(1 + tamMultihash, fixo),
        nome: utf8.decode(d.sublist(fixo), allowMalformed: true));
  }
}

/// Arquivo cifrado, pronto para subir, e a semente da chave.
class ArquivoCifrado {
  ArquivoCifrado(this.dados, this.semente);
  final Uint8List dados; // cifrado ‖ mac(16)
  final Uint8List semente;
}

/// Cifra com uma chave derivada de uma semente sorteada. [semente] só é
/// passada nos testes.
Future<ArquivoCifrado> cifrarArquivo(List<int> dados, {List<int>? semente}) async {
  final s = Uint8List.fromList(semente ?? List.generate(tamSemente, (_) => _aleatorio.nextInt(256)));
  final caixa = await _aead.encrypt(dados, secretKey: await _chave(s), nonce: Uint8List(24));
  // Sem [...a, ...b]: com centenas de MB isso criaria uma lista de milhões de elementos.
  final saida = Uint8List(caixa.cipherText.length + caixa.mac.bytes.length)
    ..setRange(0, caixa.cipherText.length, caixa.cipherText)
    ..setRange(caixa.cipherText.length, caixa.cipherText.length + caixa.mac.bytes.length, caixa.mac.bytes);
  return ArquivoCifrado(saida, s);
}

/// null = arquivo adulterado ou referência errada.
Future<Uint8List?> decifrarArquivo(List<int> semente, List<int> dados) async {
  if (dados.length < 16) return null;
  final n = dados.length - 16;
  try {
    return Uint8List.fromList(await _aead.decrypt(
        SecretBox(dados.sublist(0, n), nonce: Uint8List(24), mac: Mac(dados.sublist(n))),
        secretKey: await _chave(semente)));
  } on SecretBoxAuthenticationError {
    return null;
  }
}

/// Servidor de arquivos da rede (servidor/ipfs).
class ServidorArquivos {
  /// [url] sem barra no fim, ex.: `http://192.168.0.10:8090`. O [token] só é
  /// necessário para enviar.
  ServidorArquivos(this.url, {this.token = ''});

  final String url;
  final String token;

  /// Cifra, envia e devolve a referência para mandar pela rede.
  Future<ReferenciaArquivo> enviar(String nome, List<int> dados) async {
    final cif = await cifrarArquivo(dados);
    final http = HttpClient();
    try {
      final req = await http.postUrl(Uri.parse('$url/arquivos'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.binary;
      req.contentLength = cif.dados.length;
      req.add(cif.dados);
      final resp = await req.close();
      final corpo = await utf8.decodeStream(resp);
      if (resp.statusCode != 201) throw HttpException('servidor de arquivos: ${resp.statusCode} $corpo');
      final mh = (jsonDecode(corpo) as Map<String, dynamic>)['mh'] as String;
      return ReferenciaArquivo(multihash: _deHex(mh), semente: cif.semente, nome: nome);
    } finally {
      http.close();
    }
  }

  /// Baixa e decifra. Lança se o arquivo não existir ou tiver sido alterado.
  Future<Uint8List> baixar(ReferenciaArquivo ref) async {
    final http = HttpClient();
    try {
      final req = await http.getUrl(Uri.parse('$url/arquivos/${ref.multihashHex}'));
      final resp = await req.close();
      final cifrado = BytesBuilder(copy: false);
      await resp.forEach(cifrado.add);
      if (resp.statusCode != 200) throw HttpException('servidor de arquivos: ${resp.statusCode}');
      final claro = await decifrarArquivo(ref.semente, cifrado.takeBytes());
      if (claro == null) throw const FormatException('arquivo alterado ou referência errada');
      return claro;
    } finally {
      http.close();
    }
  }
}
