// Publica (retido) o endereço do servidor de arquivos em redelora/<rede>/arquivos.
// Configuração por variáveis de ambiente (ver exemplo.env).
import 'dart:async';
import 'dart:io';

import 'package:anunciador_rede_lora/anuncio.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

void log(String m) => stdout.writeln('${DateTime.now().toIso8601String()} $m');

Future<void> main() async {
  final c = Platform.environment;
  for (final k in ['MQTT_SERVIDOR', 'MQTT_USUARIO', 'MQTT_SENHA', 'TOKEN']) {
    if ((c[k] ?? '').isEmpty) {
      stderr.writeln('falta $k (veja exemplo.env)');
      exit(2);
    }
  }
  final topico = 'redelora/${c['REDE'] ?? 'campus'}/arquivos';
  final tunel = c['TUNEL'] ?? 'http://localhost:20241/quicktunnel';
  final fixa = c['URL_FIXA']; // se houver endereço fixo (túnel nomeado), usa em vez de ler o túnel rápido
  final intervalo = Duration(seconds: int.parse(c['INTERVALO'] ?? '60'));

  final mqtt = MqttServerClient.withPort(c['MQTT_SERVIDOR']!, 'rl-anunciador', int.parse(c['MQTT_PORTA'] ?? '8883'))
    ..secure = true
    ..securityContext = SecurityContext.defaultContext
    ..keepAlivePeriod = 30
    ..autoReconnect = true
    ..logging(on: false)
    ..setProtocolV311()
    ..connectionMessage = MqttConnectMessage()
        .authenticateAs(c['MQTT_USUARIO'], c['MQTT_SENHA'])
        .withClientIdentifier('rl-anunciador')
        .withWillTopic(topico)
        .withWillMessage(anuncioVazio)
        .withWillRetain()
        .withWillQos(MqttQos.atLeastOnce);

  String? publicado;
  Future<void> publicar(String url) async {
    final b = MqttClientPayloadBuilder()..addUTF8String(montarAnuncio(url, c['TOKEN']!));
    mqtt.publishMessage(topico, MqttQos.atLeastOnce, b.payload!, retain: true);
    publicado = url;
    log('anunciado $url em $topico');
  }

  mqtt.onAutoReconnected = () {
    log('MQTT reconectado');
    final u = publicado;
    if (u != null) unawaited(publicar(u)); // a mensagem retida some se o Will disparou
  };
  await mqtt.connect();
  log('MQTT conectado');

  Future<void> ciclo() async {
    if (mqtt.connectionStatus?.state != MqttConnectionState.connected) return;
    final url = fixa ?? await lerTunel(tunel);
    if (url == null) {
      log('túnel sem endereço ainda');
      return;
    }
    if (url == publicado) return;
    if (!await responde(url)) {
      log('$url ainda não responde em /saude');
      return;
    }
    await publicar(url);
  }

  await ciclo();
  Timer.periodic(intervalo, (_) => unawaited(ciclo()));
  ProcessSignal.sigterm.watch().listen((_) async {
    mqtt.disconnect();
    exit(0);
  });
  await Completer<void>().future;
}
