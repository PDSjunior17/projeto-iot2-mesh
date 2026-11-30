// Acesso ao servidor de arquivos que não depende do DNS do aparelho: se o sistema
// não achar o endereço ("No address associated with hostname", comum com os
// endereços temporários do túnel), o nome é resolvido por DNS sobre HTTPS e a
// conexão vai direto ao IP, com o certificado ainda conferido pelo nome.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:rede_lora/rede_lora.dart';

/// Resolve [nome] (IPv4) pelo Cloudflare e, se não der, pelo Google. Null se nenhum responder.
Future<String?> resolverPorDoh(String nome) async {
  for (final url in ['https://1.1.1.1/dns-query?name=$nome&type=A', 'https://8.8.8.8/resolve?name=$nome&type=A']) {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await http.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.acceptHeader, 'application/dns-json');
      final resp = await req.close().timeout(const Duration(seconds: 8));
      final corpo = await utf8.decodeStream(resp);
      final j = jsonDecode(corpo) as Map<String, dynamic>;
      for (final r in (j['Answer'] as List? ?? const [])) {
        if (r is Map && r['type'] == 1 && r['data'] is String) return r['data'] as String;
      }
    } on Object {
      // tenta o próximo
    } finally {
      http.close(force: true);
    }
  }
  return null;
}

/// Cliente HTTP que cai no DNS sobre HTTPS quando o do sistema falha.
/// [semDnsDoSistema] só existe para os testes.
HttpClient clienteResiliente({bool semDnsDoSistema = false}) {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  c.connectionFactory = (uri, proxyHost, proxyPort) {
    final host = proxyHost ?? uri.host;
    final porta = proxyPort ?? uri.port;
    final socket = () async {
      Socket? bruto;
      if (!semDnsDoSistema) {
        try {
          bruto = await Socket.connect(host, porta, timeout: const Duration(seconds: 15));
        } on SocketException {
          // cai para o DNS sobre HTTPS
        }
      }
      if (bruto == null) {
        final ip = await resolverPorDoh(host);
        if (ip == null) throw SocketException('não consegui resolver $host (nem por DNS sobre HTTPS)');
        bruto = await Socket.connect(ip, porta, timeout: const Duration(seconds: 15));
      }
      // O HttpClient não faz o TLS sobre um socket vindo da fábrica: faz aqui,
      // conferindo o certificado pelo nome (e não pelo IP).
      return uri.scheme == 'https' ? await SecureSocket.secure(bruto, host: host) : bruto;
    }();
    return Future.value(ConnectionTask.fromSocket(socket, () {}));
  };
  return c;
}

/// Servidor de arquivos usando [clienteResiliente]. Mesma cifra e mesmo protocolo do original.
class ServidorResiliente extends ServidorArquivos {
  ServidorResiliente(super.url, {super.token, this.semDnsDoSistema = false});
  final bool semDnsDoSistema;

  @override
  Future<ReferenciaArquivo> enviar(String nome, List<int> dados) async {
    final cif = await cifrarArquivo(dados);
    final http = clienteResiliente(semDnsDoSistema: semDnsDoSistema);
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

  @override
  Future<Uint8List> baixar(ReferenciaArquivo ref) async {
    final http = clienteResiliente(semDnsDoSistema: semDnsDoSistema);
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

Uint8List _deHex(String h) =>
    Uint8List.fromList([for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);

/// Testa se o servidor responde (GET /saude), também sem o DNS do sistema.
Future<bool> servidorRespondeResiliente(String url) async {
  final http = clienteResiliente();
  try {
    final req = await http.getUrl(Uri.parse('$url/saude'));
    final resp = await req.close().timeout(const Duration(seconds: 15));
    await resp.drain<void>();
    return resp.statusCode == 200;
  } on Object {
    return false;
  } finally {
    http.close(force: true);
  }
}
