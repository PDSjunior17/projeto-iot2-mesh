// Monta o anúncio e lê o endereço do túnel rápido da Cloudflare.
import 'dart:convert';
import 'dart:io';

/// Corpo da mensagem retida: o aplicativo lê `url` e `token`.
String montarAnuncio(String url, String token) => jsonEncode({'url': url, 'token': token});

/// Mensagem que apaga o anúncio (Last Will): o aplicativo ignora o que não tem `url`.
const anuncioVazio = '{}';

/// Endereço público do túnel, a partir de `{"hostname":"xxx.trycloudflare.com"}`.
String? urlDoTunel(String json) {
  try {
    final h = (jsonDecode(json) as Map<String, dynamic>)['hostname'];
    return h is String && h.isNotEmpty ? 'https://$h' : null;
  } on Object {
    return null;
  }
}

/// Lê o endereço atual do túnel no endpoint de métricas do cloudflared.
Future<String?> lerTunel(String endpoint) async {
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final req = await http.getUrl(Uri.parse(endpoint));
    final resp = await req.close().timeout(const Duration(seconds: 8));
    final corpo = await utf8.decodeStream(resp);
    return resp.statusCode == 200 ? urlDoTunel(corpo) : null;
  } on Object {
    return null;
  } finally {
    http.close(force: true);
  }
}

/// O servidor de arquivos responde em [url]/saude?
Future<bool> responde(String url) async {
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final req = await http.getUrl(Uri.parse('$url/saude'));
    final resp = await req.close().timeout(const Duration(seconds: 10));
    await resp.drain<void>();
    return resp.statusCode == 200;
  } on Object {
    return false;
  } finally {
    http.close(force: true);
  }
}
