// Publica site/firestore.rules no banco, pela API de regras do Firebase, com a chave de serviço do .env.
// (O `firebase deploy --only firestore` exige permissões que a chave do receptor não tem.)
//   dart run tool/publicar_regras.dart [caminho do firestore.rules]
import 'dart:convert';
import 'dart:io';

import 'package:googleapis_auth/auth_io.dart';

Future<void> main(List<String> args) async {
  final env = <String, String>{};
  for (final l in File('.env').readAsLinesSync()) {
    final i = l.indexOf('=');
    if (i > 0 && !l.trimLeft().startsWith('#')) env[l.substring(0, i).trim()] = l.substring(i + 1).trim();
  }
  final chave = jsonDecode(File(env['FIREBASE_CHAVE']!).readAsStringSync()) as Map<String, dynamic>;
  final projeto = chave['project_id'] as String;
  final banco = env['FIREBASE_BANCO'] ?? '(default)';
  final regras = File(args.isEmpty ? '../../site/firestore.rules' : args.first).readAsStringSync();
  final c = await clientViaServiceAccount(ServiceAccountCredentials.fromJson(chave), ['https://www.googleapis.com/auth/cloud-platform']);
  const json = {'Content-Type': 'application/json'};
  final base = 'https://firebaserules.googleapis.com/v1/projects/$projeto';

  final novo = await c.post(Uri.parse('$base/rulesets'),
      headers: json, body: jsonEncode({'source': {'files': [{'name': 'firestore.rules', 'content': regras}]}}));
  if (novo.statusCode != 200) {
    stderr.writeln('regras recusadas (${novo.statusCode}): ${novo.body}');
    exit(1);
  }
  final nome = jsonDecode(novo.body)['name'] as String;
  final release = 'projects/$projeto/releases/cloud.firestore/$banco';
  final r = await c.patch(Uri.parse('https://firebaserules.googleapis.com/v1/$release'),
      headers: json, body: jsonEncode({'release': {'name': release, 'rulesetName': nome}}));
  stdout.writeln(r.statusCode == 200 ? 'regras publicadas: $nome' : 'erro ${r.statusCode}: ${r.body}');
  c.close();
  if (r.statusCode != 200) exit(1);
}
