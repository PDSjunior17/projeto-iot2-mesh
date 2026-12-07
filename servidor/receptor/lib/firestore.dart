// Firestore pela API REST (v1), autenticado com a chave de serviço do Firebase.
// A chave de serviço ignora as regras do banco: nunca vai ao git, ao site ou ao chat.
import 'dart:convert';
import 'dart:io';

import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;

import 'leitura.dart';
import 'nucleo.dart';

const escopoDatastore = 'https://www.googleapis.com/auth/datastore';
const escopoNuvem = 'https://www.googleapis.com/auth/cloud-platform';

class ErroFirestore implements Exception {
  ErroFirestore(this.status, this.corpo);
  final int status;
  final String corpo;

  String get mensagem {
    try {
      return (jsonDecode(corpo) as Map)['error']['message'] as String;
    } catch (_) {
      return corpo.length > 300 ? '${corpo.substring(0, 300)}...' : corpo;
    }
  }

  @override
  String toString() => 'Firestore $status: $mensagem';
}

/// Converte um valor Dart para o formato de valor do Firestore.
Map<String, Object?> valorFirestore(Object? v) => switch (v) {
      null => {'nullValue': null},
      bool b => {'booleanValue': b},
      int i => {'integerValue': '$i'},
      double d => {'doubleValue': d},
      String s => {'stringValue': s},
      DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
      Map m => {
          'mapValue': {
            'fields': {for (final e in m.entries) '${e.key}': valorFirestore(e.value)}
          }
        },
      List l => {
          'arrayValue': {'values': [for (final x in l) valorFirestore(x)]}
        },
      _ => throw ArgumentError('tipo não suportado no Firestore: ${v.runtimeType}'),
    };

Map<String, Object?> camposFirestore(Map<String, Object?> m) => {for (final e in m.entries) e.key: valorFirestore(e.value)};

/// Converte um valor do Firestore para Dart.
Object? valorDart(Map<String, dynamic> v) {
  if (v.containsKey('stringValue')) return v['stringValue'] as String;
  if (v.containsKey('integerValue')) return int.parse('${v['integerValue']}');
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('booleanValue')) return v['booleanValue'] as bool;
  if (v.containsKey('timestampValue')) return DateTime.parse(v['timestampValue'] as String);
  if (v.containsKey('mapValue')) {
    final f = (v['mapValue'] as Map)['fields'] as Map<String, dynamic>? ?? {};
    return {for (final e in f.entries) e.key: valorDart(e.value as Map<String, dynamic>)};
  }
  if (v.containsKey('arrayValue')) {
    final l = (v['arrayValue'] as Map)['values'] as List? ?? [];
    return [for (final x in l) valorDart(x as Map<String, dynamic>)];
  }
  return null;
}

Map<String, Object?> camposDart(Map<String, dynamic>? doc) {
  final f = doc?['fields'] as Map<String, dynamic>? ?? {};
  return {for (final e in f.entries) e.key: valorDart(e.value as Map<String, dynamic>)};
}

class Firestore {
  Firestore._(this._http, this.projeto, this.banco);

  /// [arquivoChave]: o .json da conta de serviço. [banco]: ID do banco, normalmente "(default)".
  static Future<Firestore> conectar(String arquivoChave, String banco,
      {List<String> escopos = const [escopoDatastore]}) async {
    final f = File(arquivoChave);
    if (!f.existsSync()) throw FileSystemException('chave do Firebase não encontrada', arquivoChave);
    final json = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    final projeto = json['project_id'] as String?;
    if (projeto == null) throw const FormatException('o .json não parece uma chave de conta de serviço (falta project_id)');
    final cliente = await clientViaServiceAccount(ServiceAccountCredentials.fromJson(json), escopos);
    return Firestore._(cliente, projeto, banco);
  }

  final http.Client _http;
  final String projeto;
  final String banco;

  http.Client get cliente => _http;
  String get base => 'projects/$projeto/databases/$banco';
  String get raiz => '$base/documents';

  Uri _url(String caminho, [Map<String, dynamic>? q]) => Uri.https('firestore.googleapis.com', '/v1/$caminho', q);

  Future<dynamic> _pedir(Future<http.Response> pedido) async {
    final r = await pedido.timeout(const Duration(seconds: 30));
    if (r.statusCode < 200 || r.statusCode >= 300) throw ErroFirestore(r.statusCode, r.body);
    return r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
  }

  static const _json = {'content-type': 'application/json; charset=utf-8'};

  /// Grava várias alterações de uma vez (todas ou nenhuma).
  Future<void> commit(List<Map<String, Object?>> escritas) =>
      _pedir(_http.post(_url('$raiz:commit'), headers: _json, body: jsonEncode({'writes': escritas})));

  /// Escrita para [commit]. Com [mascara], só esses campos mudam (o resto do documento fica).
  Map<String, Object?> escrita(String doc, Map<String, Object?> campos, {List<String>? mascara}) => {
        'update': {'name': '$raiz/$doc', 'fields': camposFirestore(campos)},
        if (mascara != null) 'updateMask': {'fieldPaths': mascara},
      };

  /// Altera só os campos dados (cria o documento se não existir).
  Future<void> atualizar(String doc, Map<String, Object?> campos) => _pedir(_http.patch(
      _url('$raiz/$doc', {'updateMask.fieldPaths': campos.keys.toList()}),
      headers: _json,
      body: jsonEncode({'fields': camposFirestore(campos)})));

  Future<void> apagar(String doc) => _pedir(_http.delete(_url('$raiz/$doc')));

  /// Documentos de uma coleção de primeiro nível (até [limite]).
  Future<List<Map<String, dynamic>>> listar(String colecao, {int limite = 300}) async {
    final r = await _pedir(_http.get(_url('$raiz/$colecao', {'pageSize': '$limite'}))) as Map<String, dynamic>?;
    return [for (final d in (r?['documents'] as List? ?? [])) d as Map<String, dynamic>];
  }

  /// Consulta simples em uma coleção de primeiro nível.
  Future<List<Map<String, dynamic>>> consultar(String colecao, {Map<String, Object?>? onde, int limite = 50}) async {
    final consulta = <String, Object?>{
      'from': [
        {'collectionId': colecao}
      ],
      if (onde != null) 'where': onde,
      'limit': limite,
    };
    final r = await _pedir(
        _http.post(_url('$raiz:runQuery'), headers: _json, body: jsonEncode({'structuredQuery': consulta}))) as List;
    return [
      for (final item in r)
        if ((item as Map)['document'] != null) item['document'] as Map<String, dynamic>
    ];
  }

  void fechar() => _http.close();
}

/// Onde o receptor grava (modelo em docs/estacao_monitoramento.md, seção 3).
class FirestoreBanco implements Banco {
  FirestoreBanco(this.fs);
  final Firestore fs;

  @override
  Future<void> gravarLeitura(String estacao, String msgId, Leitura leitura,
      {required bool cifrada, required DateTime recebidoEm}) {
    final medidoEm = leitura.medidoEm(recebidoEm);
    return fs.commit([
      fs.escrita('estacoes/$estacao/leituras/$msgId', {
        'recebidoEm': recebidoEm,
        'texto': leitura.texto,
        'cifrada': cifrada,
        'valores': leitura.valores,
        if (medidoEm != null) 'medidoEm': medidoEm,
        if (leitura.controle.isNotEmpty) 'controle': leitura.controle,
      }),
      // Só estes campos: `nome` e `limites` (editados pelo site) ficam como estão.
      fs.escrita(
          'estacoes/$estacao',
          {'id': estacao, 'vistoEm': recebidoEm, 'ultima': leitura.valores, 'ultimaEm': medidoEm ?? recebidoEm},
          mascara: ['id', 'vistoEm', 'ultima', 'ultimaEm']),
    ]);
  }

  @override
  Future<void> gravarMensagem(String estacao, String msgId, String texto,
      {required bool cifrada, required bool ilegivel, required DateTime recebidoEm}) {
    return fs.commit([
      fs.escrita('estacoes/$estacao/mensagens/$msgId', {
        'recebidoEm': recebidoEm,
        'texto': texto,
        'cifrada': cifrada,
        if (ilegivel) 'ilegivel': true,
      }),
      fs.escrita('estacoes/$estacao',
          {'id': estacao, 'vistoEm': recebidoEm, 'ultimaMensagem': ilegivel ? '(ilegível)' : texto},
          mascara: ['id', 'vistoEm', 'ultimaMensagem']),
    ]);
  }

  @override
  Future<List<Comando>> comandos(List<String> estados) async {
    final onde = estados.length == 1
        ? {
            'fieldFilter': {
              'field': {'fieldPath': 'estado'},
              'op': 'EQUAL',
              'value': valorFirestore(estados.first),
            }
          }
        : {
            'fieldFilter': {
              'field': {'fieldPath': 'estado'},
              'op': 'IN',
              'value': valorFirestore(estados),
            }
          };
    final docs = await fs.consultar('comandos', onde: onde, limite: 50);
    final saida = <Comando>[];
    for (final d in docs) {
      final c = camposDart(d);
      final msg = c['msgId'];
      saida.add(Comando(
        id: (d['name'] as String).split('/').last,
        estacao: '${c['estacao'] ?? ''}',
        texto: '${c['texto'] ?? ''}',
        estado: '${c['estado'] ?? ''}',
        msgId: msg is String ? int.tryParse(msg, radix: 16) : null,
        enviadoEm: c['enviadoEm'] is DateTime ? c['enviadoEm'] as DateTime : null,
      ));
    }
    return saida;
  }

  @override
  Future<void> atualizarComando(String id, Map<String, Object?> campos) => fs.atualizar('comandos/$id', campos);
}
