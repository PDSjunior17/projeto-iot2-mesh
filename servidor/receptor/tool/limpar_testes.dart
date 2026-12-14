// Apaga do Firestore os dados de teste: comandos criados por testes, uma estação simulada
// (com leituras e mensagens) e documentos /admins de contas de teste.
//
//   dart run tool/limpar_testes.dart [--estacao 000000E5] [--criador teste-claude] [--admin <uid>]   # só lista
//   dart run tool/limpar_testes.dart ... --apagar                                                    # apaga
//
// Usa a chave de serviço do .env (FIREBASE_CHAVE, FIREBASE_BANCO).
import 'dart:io';

import 'package:receptor_rede_lora/firestore.dart';

Future<void> main(List<String> args) async {
  List<String> valores(String nome) => [
        for (var i = 0; i < args.length - 1; i++)
          if (args[i] == nome) args[i + 1]
      ];
  final apagar = args.contains('--apagar');
  final estacoes = valores('--estacao');
  final criadores = valores('--criador');
  final admins = valores('--admin');
  if (estacoes.isEmpty && criadores.isEmpty && admins.isEmpty) {
    stderr.writeln('nada a fazer: use --estacao, --criador ou --admin (e --apagar para apagar)');
    exit(2);
  }

  final env = <String, String>{
    for (final l in File('.env').readAsLinesSync())
      if (l.contains('=') && !l.trimLeft().startsWith('#')) l.substring(0, l.indexOf('=')).trim(): l.substring(l.indexOf('=') + 1).trim()
  };
  final fs = await Firestore.conectar(env['FIREBASE_CHAVE']!, env['FIREBASE_BANCO'] ?? '(default)');
  final alvo = <String>[];
  String rel(Map<String, dynamic> d) => (d['name'] as String).split('/documents/').last;

  for (final c in criadores) {
    final docs = await fs.consultar('comandos', limite: 500, onde: {
      'fieldFilter': {
        'field': {'fieldPath': 'criadoPor'},
        'op': 'EQUAL',
        'value': {'stringValue': c}
      }
    });
    print('comandos criados por $c: ${docs.length}');
    alvo.addAll(docs.map(rel));
  }
  for (final e in estacoes) {
    for (final sub in ['leituras', 'mensagens']) {
      final docs = await fs.listar('estacoes/$e/$sub', limite: 1000);
      print('estacoes/$e/$sub: ${docs.length}');
      alvo.addAll(docs.map(rel));
    }
    final cmds = await fs.consultar('comandos', limite: 500, onde: {
      'fieldFilter': {
        'field': {'fieldPath': 'estacao'},
        'op': 'EQUAL',
        'value': {'stringValue': e}
      }
    });
    print('comandos para $e: ${cmds.length}');
    alvo.addAll(cmds.map(rel));
    alvo.add('estacoes/$e');
  }
  for (final a in admins) {
    alvo.add('admins/$a');
  }
  final unicos = alvo.toSet().toList();
  print('total a apagar: ${unicos.length} documento(s)');
  if (!apagar) {
    print('(só listado; rode de novo com --apagar)');
  } else {
    var n = 0;
    for (final d in unicos) {
      await fs.apagar(d);
      n++;
    }
    print('apagados: $n');
  }
  fs.fechar();
}
