// Gravação no Firestore pela API REST, com a chave de serviço do Firebase.
import 'dart:convert';
import 'dart:io';

import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;

class Firestore {
  Firestore._(this.projeto, this.banco, this._cliente);
  final String projeto;

  /// ID do banco: "(default)" no padrão do Firebase; o console também permite criar com outro ID.
  final String banco;
  final http.Client _cliente;

  static Future<Firestore> abrir(String caminhoDaChave, {String banco = '(default)'}) async {
    final j = jsonDecode(await File(caminhoDaChave).readAsString()) as Map<String, dynamic>;
    final cliente = await clientViaServiceAccount(
        ServiceAccountCredentials.fromJson(j), ['https://www.googleapis.com/auth/datastore']);
    return Firestore._(j['project_id'] as String, banco, cliente);
  }

  static Object _valor(Object? v) => switch (v) {
        null => {'nullValue': null},
        bool b => {'booleanValue': b},
        int i => {'integerValue': '$i'},
        double d => {'doubleValue': d},
        String s => {'stringValue': s},
        DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
        Map<String, Object?> m => {
            'mapValue': {'fields': m.map((k, x) => MapEntry(k, _valor(x)))}
          },
        _ => throw ArgumentError('tipo não suportado: ${v.runtimeType}'),
      };

  /// Grava os [campos] no documento [caminho] ("colecao/doc/..."). Os campos
  /// que não forem citados continuam como estavam.
  Future<void> gravar(String caminho, Map<String, Object?> campos) async {
    final mascara = campos.keys.map((k) => 'updateMask.fieldPaths=${Uri.encodeQueryComponent(k)}').join('&');
    final url = Uri.parse('https://firestore.googleapis.com/v1/projects/$projeto/databases/$banco/documents/$caminho?$mascara');
    final r = await _cliente
        .patch(url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'fields': campos.map((k, v) => MapEntry(k, _valor(v)))}))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw HttpException('Firestore ${r.statusCode}: ${r.body}');
  }

  void fechar() => _cliente.close();
}
