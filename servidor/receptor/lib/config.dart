// Configuração do receptor: arquivo .env (modelo em exemplo.env) + variáveis de ambiente.
// As variáveis de ambiente valem mais que o .env: é assim que o Docker troca o
// caminho da chave do Firebase dentro do contêiner.
import 'dart:io';

/// Lê um arquivo .env simples: CHAVE=valor, linhas com # são comentários.
Map<String, String> lerEnv(String caminho) {
  final f = File(caminho);
  if (!f.existsSync()) return {};
  final saida = <String, String>{};
  for (final bruta in f.readAsLinesSync()) {
    final linha = bruta.trim();
    if (linha.isEmpty || linha.startsWith('#')) continue;
    final i = linha.indexOf('=');
    if (i <= 0) continue;
    var valor = linha.substring(i + 1).trim();
    if (valor.length >= 2 &&
        ((valor.startsWith('"') && valor.endsWith('"')) || (valor.startsWith("'") && valor.endsWith("'")))) {
      valor = valor.substring(1, valor.length - 1);
    }
    saida[linha.substring(0, i).trim()] = valor;
  }
  return saida;
}

class Config {
  Config(this._v);

  /// `.env` do diretório atual + ambiente (o ambiente ganha).
  factory Config.carregar([String arquivo = '.env']) => Config({...lerEnv(arquivo), ...Platform.environment});

  final Map<String, String> _v;

  String? _txt(String k) {
    final v = _v[k]?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  bool _sim(String k, bool padrao) {
    final v = _txt(k)?.toLowerCase();
    if (v == null) return padrao;
    return const {'sim', 's', 'yes', 'true', '1'}.contains(v);
  }

  String get mqttServidor => _txt('MQTT_SERVIDOR') ?? '';
  int get mqttPorta => int.parse(_txt('MQTT_PORTA') ?? '8883');
  String get mqttUsuario => _txt('MQTT_USUARIO') ?? '';
  String get mqttSenha => _txt('MQTT_SENHA') ?? '';

  /// TLS ligado por padrão. `MQTT_TLS=nao` só para teste com um servidor local.
  bool get mqttTls => _sim('MQTT_TLS', true);
  String get rede => _txt('REDE') ?? 'campus';
  String get topico => 'redelora/$rede/p';

  /// ID de usuário do receptor (hexadecimal). Com ARQUIVO_CHAVE, o ID vem da chave.
  int get idReceptor => int.parse(_txt('ID_RECEPTOR') ?? 'C0', radix: 16);
  String get firebaseChave => _txt('FIREBASE_CHAVE') ?? '';
  String get firebaseBanco => _txt('FIREBASE_BANCO') ?? '(default)';
  String? get arquivoChave => _txt('ARQUIVO_CHAVE');
  List<String> get contatos =>
      (_txt('CONTATOS') ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  bool get exigirCriptografia => _sim('EXIGIR_CRIPTOGRAFIA', false);

  /// Comandos do site: `COMANDOS=nao` desliga a consulta (economiza leituras do Firestore).
  bool get comandos => _sim('COMANDOS', true);
  Duration get comandosIntervalo => Duration(seconds: int.parse(_txt('COMANDOS_INTERVALO_S') ?? '15'));

  /// Depois deste tempo sem confirmação da estação, o comando vira "erro".
  Duration get comandoValidade => Duration(hours: int.parse(_txt('COMANDO_VALIDADE_H') ?? '24'));

  /// Lista do que falta para rodar (vazia = ok).
  List<String> faltando() => [
        for (final k in ['MQTT_SERVIDOR', 'MQTT_USUARIO', 'MQTT_SENHA', 'FIREBASE_CHAVE'])
          if (_txt(k) == null) k,
      ];
}
