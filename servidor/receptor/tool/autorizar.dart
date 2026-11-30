// Libera uma conta do Firebase Authentication para ver o painel (cria /admins/<uid>).
//   dart run tool/autorizar.dart              lista as contas (uid, criação, e-mail parcial)
//   dart run tool/autorizar.dart <uid>        autoriza a conta
//   dart run tool/autorizar.dart --remover <uid>
// Usa a chave de serviço do .env (FIREBASE_CHAVE, FIREBASE_BANCO).
import 'dart:convert';
import 'dart:io';

import 'package:googleapis_auth/auth_io.dart';

String mascarar(String? email) {
  if (email == null || !email.contains('@')) return '(sem e-mail)';
  final i = email.indexOf('@');
  return '${email.substring(0, 1)}***${email.substring(i)}';
}

Future<void> main(List<String> args) async {
  final env = <String, String>{};
  for (final l in File('.env').readAsLinesSync()) {
    final i = l.indexOf('=');
    if (i > 0 && !l.trimLeft().startsWith('#')) env[l.substring(0, i).trim()] = l.substring(i + 1).trim();
  }
  final chave = jsonDecode(File(env['FIREBASE_CHAVE']!).readAsStringSync()) as Map<String, dynamic>;
  final projeto = chave['project_id'] as String;
  final banco = env['FIREBASE_BANCO'] ?? '(default)';
  final c = await clientViaServiceAccount(ServiceAccountCredentials.fromJson(chave),
      ['https://www.googleapis.com/auth/cloud-platform', 'https://www.googleapis.com/auth/datastore']);
  final doc = Uri.parse('https://firestore.googleapis.com/v1/projects/$projeto/databases/$banco/documents/admins');

  if (args.isEmpty) {
    final r = await c.post(Uri.parse('https://identitytoolkit.googleapis.com/v1/projects/$projeto/accounts:query'),
        headers: {'Content-Type': 'application/json'}, body: jsonEncode({'returnUserInfo': true, 'limit': '50'}));
    if (r.statusCode != 200) {
      stderr.writeln('erro ${r.statusCode}: ${r.body}');
      exit(1);
    }
    final contas = (jsonDecode(r.body)['userInfo'] as List?) ?? [];
    stdout.writeln('${contas.length} conta(s) no Authentication:');
    for (final u in contas) {
      final provedores = ((u['providerUserInfo'] as List?) ?? []).map((p) => p['providerId']).join(',');
      stdout.writeln('  ${u['localId']}  ${mascarar(u['email'] as String?)}  criada ${DateTime.fromMillisecondsSinceEpoch(int.parse(u['createdAt'] as String)).toIso8601String().substring(0, 16)}  [$provedores]');
    }
    final a = await c.get(doc);
    final lista = a.statusCode == 200 ? ((jsonDecode(a.body)['documents'] as List?) ?? []) : [];
    stdout.writeln('${lista.length} autorizada(s) em /admins: ${lista.map((d) => (d['name'] as String).split('/').last).join(', ')}');
  } else if (args.first == '--remover') {
    final r = await c.delete(Uri.parse('$doc/${args[1]}'));
    stdout.writeln(r.statusCode == 200 ? 'removida' : 'erro ${r.statusCode}: ${r.body}');
  } else {
    final uid = args.first;
    final r = await c.patch(Uri.parse('$doc/$uid?updateMask.fieldPaths=autorizadoEm'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'fields': {'autorizadoEm': {'timestampValue': DateTime.now().toUtc().toIso8601String()}}}));
    stdout.writeln(r.statusCode == 200 ? 'conta $uid autorizada' : 'erro ${r.statusCode}: ${r.body}');
  }
  c.close();
}
