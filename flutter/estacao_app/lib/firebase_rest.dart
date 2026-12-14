// Acesso ao Firebase pelas APIs REST (sem o SDK): login por e-mail e senha
// (Identity Toolkit) e Firestore. É o mesmo projeto, banco e regras do site
// rede-lora.web.app: só lê quem fez login e tem um documento em /admins/<uid>.
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Projeto do site (site/public/config.js). A apiKey não é segredo: só identifica o projeto.
class ConfigFirebase {
  static const apiKey = 'AIzaSyDJEzz9sh8rUzzfvl_3udx-XeoPNmgbsVs';
  static const projeto = 'rede-lora';
  static const banco = 'default'; // criado como "default", sem parênteses
}

class ErroFirebase implements Exception {
  ErroFirebase(this.codigo, this.mensagem);
  final int codigo;
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Sessão do usuário: o idToken vale 1 h; o refreshToken renova sem pedir a senha.
class Sessao {
  Sessao({required this.uid, required this.email, required this.idToken, required this.refreshToken, required this.expiraEm});
  final String uid, email;
  String idToken, refreshToken;
  DateTime expiraEm;

  Map<String, Object> paraJson() =>
      {'uid': uid, 'email': email, 'idToken': idToken, 'refreshToken': refreshToken, 'expiraEm': expiraEm.toIso8601String()};
  static Sessao deJson(Map<String, dynamic> j) => Sessao(
      uid: j['uid'] as String,
      email: j['email'] as String,
      idToken: j['idToken'] as String,
      refreshToken: j['refreshToken'] as String,
      expiraEm: DateTime.parse(j['expiraEm'] as String));
}

// ------------------------------------------------------------ valores do Firestore

/// Converte um valor REST do Firestore ({"integerValue": "3"}, ...) para Dart.
Object? valorDart(Map<String, dynamic> v) {
  if (v.containsKey('nullValue')) return null;
  if (v.containsKey('booleanValue')) return v['booleanValue'] as bool;
  if (v.containsKey('integerValue')) return int.parse('${v['integerValue']}');
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('timestampValue')) return DateTime.parse(v['timestampValue'] as String);
  if (v.containsKey('stringValue')) return v['stringValue'] as String;
  if (v.containsKey('mapValue')) return camposDart((v['mapValue'] as Map<String, dynamic>)['fields'] as Map<String, dynamic>?);
  if (v.containsKey('arrayValue')) {
    final vs = ((v['arrayValue'] as Map<String, dynamic>)['values'] as List?) ?? const [];
    return [for (final e in vs) valorDart(e as Map<String, dynamic>)];
  }
  return null;
}

Map<String, Object?> camposDart(Map<String, dynamic>? campos) =>
    {for (final e in (campos ?? const {}).entries) e.key: valorDart(e.value as Map<String, dynamic>)};

Map<String, Object> valorFirestore(Object? v) => switch (v) {
      null => {'nullValue': 'NULL_VALUE'},
      bool b => {'booleanValue': b},
      int i => {'integerValue': '$i'},
      double d => {'doubleValue': d},
      DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
      String s => {'stringValue': s},
      _ => throw ArgumentError('tipo não suportado: ${v.runtimeType}'),
    };

// ------------------------------------------------------------ modelos

class Estacao {
  Estacao(this.id, this.campos);
  final String id;
  final Map<String, Object?> campos;
  String get nome => (campos['nome'] as String?)?.isNotEmpty == true ? campos['nome'] as String : id;
  Map<String, double> get ultima => {
        for (final e in ((campos['ultima'] as Map?) ?? const {}).entries)
          if (e.value is num) '${e.key}': (e.value as num).toDouble()
      };
  DateTime? get ultimaEm => campos['ultimaEm'] as DateTime?;
  DateTime? get vistoEm => campos['vistoEm'] as DateTime?;
}

class Leitura {
  Leitura(this.em, this.valores);
  final DateTime em;
  final Map<String, double> valores;
}

class Comando {
  Comando(this.id, this.c);
  final String id;
  final Map<String, Object?> c;
  String get texto => '${c['texto'] ?? ''}';
  String get estado => '${c['estado'] ?? ''}';
  String? get resposta => c['resposta'] as String?;
  DateTime? get criadoEm => c['criadoEm'] as DateTime?;
}

// ------------------------------------------------------------ cliente

class FirebaseRest {
  FirebaseRest({http.Client? cliente}) : _http = cliente ?? http.Client();
  final http.Client _http;
  Sessao? sessao;

  static const _json = {'content-type': 'application/json; charset=utf-8'};
  String get _raiz => 'projects/${ConfigFirebase.projeto}/databases/${ConfigFirebase.banco}/documents';

  dynamic _decodificar(http.Response r) {
    final corpo = r.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode >= 200 && r.statusCode < 300) return corpo;
    final erro = corpo is Map ? corpo['error'] : null;
    final msg = erro is Map ? '${erro['message'] ?? erro['status'] ?? r.statusCode}' : 'HTTP ${r.statusCode}';
    throw ErroFirebase(r.statusCode, _traduzir(msg));
  }

  static String _traduzir(String m) {
    if (m.contains('INVALID_LOGIN_CREDENTIALS') || m.contains('INVALID_PASSWORD') || m.contains('EMAIL_NOT_FOUND')) {
      return 'E-mail ou senha incorretos.';
    }
    if (m.contains('INVALID_EMAIL')) return 'E-mail inválido.';
    if (m.contains('TOO_MANY_ATTEMPTS')) return 'Muitas tentativas. Espere um pouco e tente de novo.';
    if (m.contains('PERMISSION_DENIED') || m.contains('insufficient permissions')) {
      return 'Sem permissão: esta conta não está autorizada (falta /admins).';
    }
    return m;
  }

  /// Login por e-mail e senha.
  Future<Sessao> entrar(String email, String senha) async {
    final r = await _http.post(
        Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:signInWithPassword', {'key': ConfigFirebase.apiKey}),
        headers: _json,
        body: jsonEncode({'email': email, 'password': senha, 'returnSecureToken': true}));
    final j = _decodificar(r) as Map<String, dynamic>;
    return sessao = Sessao(
        uid: j['localId'] as String,
        email: j['email'] as String? ?? email,
        idToken: j['idToken'] as String,
        refreshToken: j['refreshToken'] as String,
        expiraEm: DateTime.now().add(Duration(seconds: int.parse('${j['expiresIn']}') - 120)));
  }

  Future<String> _token() async {
    final s = sessao;
    if (s == null) throw ErroFirebase(401, 'Faça login.');
    if (DateTime.now().isBefore(s.expiraEm)) return s.idToken;
    final r = await _http.post(Uri.https('securetoken.googleapis.com', '/v1/token', {'key': ConfigFirebase.apiKey}),
        headers: {'content-type': 'application/x-www-form-urlencoded'},
        body: {'grant_type': 'refresh_token', 'refresh_token': s.refreshToken});
    final j = _decodificar(r) as Map<String, dynamic>;
    s
      ..idToken = j['id_token'] as String
      ..refreshToken = j['refresh_token'] as String
      ..expiraEm = DateTime.now().add(Duration(seconds: int.parse('${j['expires_in']}') - 120));
    return s.idToken;
  }

  Future<Map<String, String>> _cab() async => {..._json, 'authorization': 'Bearer ${await _token()}'};

  Future<dynamic> _get(String caminho, [Map<String, String>? q]) async =>
      _decodificar(await _http.get(Uri.https('firestore.googleapis.com', '/v1/$_raiz/$caminho', q), headers: await _cab()));

  Future<List<Map<String, dynamic>>> _consulta(Map<String, Object?> consulta, {String pai = ''}) async {
    final caminho = pai.isEmpty ? '/v1/$_raiz:runQuery' : '/v1/$_raiz/$pai:runQuery';
    final r = await _http.post(Uri.https('firestore.googleapis.com', caminho),
        headers: await _cab(), body: jsonEncode({'structuredQuery': consulta}));
    final lista = _decodificar(r) as List;
    return [
      for (final e in lista)
        if ((e as Map<String, dynamic>)['document'] != null) e['document'] as Map<String, dynamic>
    ];
  }

  static String _id(Map<String, dynamic> doc) => (doc['name'] as String).split('/').last;

  /// A conta está em /admins? (é o que as regras exigem para ler qualquer coisa)
  Future<bool> autorizado() async {
    try {
      await _get('admins/${sessao!.uid}');
      return true;
    } on ErroFirebase catch (e) {
      if (e.codigo == 404 || e.codigo == 403) return false;
      rethrow;
    }
  }

  Future<List<Estacao>> estacoes() async {
    // Consulta (como o site): o endpoint de listagem do REST é recusado pelas regras.
    final docs = await _consulta({
      'from': [
        {'collectionId': 'estacoes'}
      ],
      'limit': 50,
    });
    return [
      for (final d in docs) Estacao(_id(d as Map<String, dynamic>), camposDart(d['fields'] as Map<String, dynamic>?))
    ];
  }

  /// Leituras desde [desde], da mais nova para a mais antiga (no máximo [limite]).
  Future<List<Leitura>> leituras(String estacao, DateTime desde, {int limite = 300}) async {
    final docs = await _consulta({
      'from': [
        {'collectionId': 'leituras'}
      ],
      'where': {
        'fieldFilter': {
          'field': {'fieldPath': 'recebidoEm'},
          'op': 'GREATER_THAN_OR_EQUAL',
          'value': valorFirestore(desde),
        }
      },
      'orderBy': [
        {
          'field': {'fieldPath': 'recebidoEm'},
          'direction': 'DESCENDING'
        }
      ],
      'limit': limite,
    }, pai: 'estacoes/$estacao');
    final saida = <Leitura>[];
    for (final d in docs) {
      final c = camposDart(d['fields'] as Map<String, dynamic>?);
      final em = c['recebidoEm'];
      final v = c['valores'];
      if (em is! DateTime || v is! Map) continue;
      saida.add(Leitura(em, {for (final e in v.entries) if (e.value is num) '${e.key}': (e.value as num).toDouble()}));
    }
    return saida;
  }

  /// Últimos comandos da estação (só filtro de igualdade: não precisa de índice; a ordem é feita aqui).
  Future<List<Comando>> comandos(String estacao) async {
    final docs = await _consulta({
      'from': [
        {'collectionId': 'comandos'}
      ],
      'where': {
        'fieldFilter': {
          'field': {'fieldPath': 'estacao'},
          'op': 'EQUAL',
          'value': valorFirestore(estacao),
        }
      },
      'limit': 50,
    });
    final lista = [for (final d in docs) Comando(_id(d), camposDart(d['fields'] as Map<String, dynamic>?))];
    lista.sort((a, b) => (b.criadoEm ?? DateTime(0)).compareTo(a.criadoEm ?? DateTime(0)));
    return lista.take(10).toList();
  }

  /// Cria o pedido de comando, como o site: estado "pendente", criadoEm = hora do servidor.
  Future<void> enviarComando(String estacao, String texto) async {
    final id = 'app-${DateTime.now().microsecondsSinceEpoch}';
    final r = await _http.post(Uri.https('firestore.googleapis.com', '/v1/$_raiz:commit'),
        headers: await _cab(),
        body: jsonEncode({
          'writes': [
            {
              'update': {
                'name': '$_raiz/comandos/$id',
                'fields': {
                  'estacao': valorFirestore(estacao),
                  'texto': valorFirestore(texto),
                  'estado': valorFirestore('pendente'),
                  'criadoPor': valorFirestore(sessao!.uid),
                },
              },
              'currentDocument': {'exists': false},
              'updateTransforms': [
                {'fieldPath': 'criadoEm', 'setToServerValue': 'REQUEST_TIME'}
              ],
            }
          ]
        }));
    _decodificar(r);
  }
}
