// Publica as regras do Firestore (site/firestore.rules) pela API de regras do Firebase,
// com a chave de serviço do .env. Alternativa ao `firebase deploy --only firestore:rules`
// para quem não tem o login do Firebase na máquina.
//
//   dart run tool/publicar_regras.dart [caminho do .rules]
import 'dart:convert';
import 'dart:io';

import 'package:receptor_rede_lora/config.dart';
import 'package:receptor_rede_lora/firestore.dart';

Future<void> main(List<String> args) async {
  final cfg = Config.carregar();
  final arquivo = File(args.isNotEmpty ? args.first : '../../site/firestore.rules');
  if (!arquivo.existsSync()) {
    stderr.writeln('não achei ${arquivo.path}');
    exit(2);
  }
  final fs = await Firestore.conectar(cfg.firebaseChave, cfg.firebaseBanco, escopos: const [escopoNuvem]);
  final api = fs.cliente;
  const json = {'content-type': 'application/json; charset=utf-8'};
  final projeto = 'projects/${fs.projeto}';
  Uri url(String caminho) => Uri.https('firebaserules.googleapis.com', '/v1/$caminho');

  try {
    // 1. cria o conjunto de regras (a API confere a sintaxe aqui)
    final r1 = await api.post(url('$projeto/rulesets'),
        headers: json,
        body: jsonEncode({
          'source': {
            'files': [
              {'name': 'firestore.rules', 'content': await arquivo.readAsString()}
            ]
          }
        }));
    if (r1.statusCode != 200) throw ErroFirestore(r1.statusCode, r1.body);
    final ruleset = (jsonDecode(r1.body) as Map)['name'] as String;

    // 2. aponta a publicação do banco para ele
    final nomeRelease = cfg.firebaseBanco == '(default)'
        ? '$projeto/releases/cloud.firestore'
        : '$projeto/releases/cloud.firestore/${cfg.firebaseBanco}';
    var r2 = await api.patch(url(nomeRelease),
        headers: json,
        body: jsonEncode({
          'release': {'name': nomeRelease, 'rulesetName': ruleset}
        }));
    if (r2.statusCode == 404) {
      r2 = await api.post(url('$projeto/releases'),
          headers: json, body: jsonEncode({'name': nomeRelease, 'rulesetName': ruleset}));
    }
    if (r2.statusCode != 200) throw ErroFirestore(r2.statusCode, r2.body);
    stdout.writeln('regras publicadas em ${fs.projeto} (banco ${cfg.firebaseBanco}): ${arquivo.path}');
  } on ErroFirestore catch (e) {
    stderr.writeln('erro: ${e.mensagem}');
    exit(1);
  } finally {
    fs.fechar();
  }
}
