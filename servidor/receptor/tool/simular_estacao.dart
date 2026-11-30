// Publica uma leitura no servidor MQTT como se um nó de internet a tivesse
// transmitido, para testar o receptor sem placas, e espera a confirmação (ACK).
//   dart run tool/simular_estacao.dart [texto] [arquivo .env]
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:receptor_rede_lora/nucleo.dart';
import 'package:rede_lora/src/fragmentacao.dart';
import 'package:rede_lora/src/protocolo.dart';

const idNoFalso = 0x53494D55, idEstacao = 0x000000E5;

Future<void> main(List<String> args) async {
  final texto = args.isNotEmpty ? args[0] : 'T=${(20 + Random().nextInt(100) / 10).toStringAsFixed(1)};U=${(50 + Random().nextInt(300) / 10).toStringAsFixed(1)}';
  final c = <String, String>{};
  for (final l in File(args.length > 1 ? args[1] : '.env').readAsLinesSync()) {
    final i = l.indexOf('=');
    if (i > 0 && !l.trimLeft().startsWith('#')) c[l.substring(0, i).trim()] = l.substring(i + 1).trim();
  }
  final topico = 'redelora/${c['REDE'] ?? 'publica'}/p';
  final destino = int.parse(c['ID_RECEPTOR'] ?? 'C0', radix: 16);
  final msgId = 1 + Random.secure().nextInt(0xFFFFFFFE);
  final mqtt = MqttServerClient.withPort(c['MQTT_SERVIDOR']!, 'rl-simulador-${hex8(msgId)}', int.parse(c['MQTT_PORTA'] ?? '8883'))
    ..secure = true
    ..securityContext = SecurityContext.defaultContext
    ..logging(on: false)
    ..setProtocolV311();
  await mqtt.connect(c['MQTT_USUARIO'], c['MQTT_SENHA']);
  final confirmou = Completer<void>();
  mqtt.subscribe(topico, MqttQos.atMostOnce);
  mqtt.updates!.listen((lote) {
    for (final m in lote) {
      final b = List<int>.of((m.payload as MqttPublishMessage).payload.message);
      final p = b.length > 4 ? Pacote.decodificar(b.sublist(4)) : null;
      if (p != null && p.idi == Idi.ack && p.msgId == msgId && !confirmou.isCompleted) confirmou.complete();
    }
  });
  await Future<void>.delayed(const Duration(seconds: 1));
  for (final p in fragmentar(Envelope(msgId: msgId, destino: destino, remetente: idEstacao), Uint8List.fromList(utf8.encode(texto)))) {
    final b = MqttClientPayloadBuilder();
    envelopar(idNoFalso, p).forEach(b.addByte);
    mqtt.publishMessage(topico, MqttQos.atMostOnce, b.payload!);
  }
  stdout.writeln('enviado ${hex8(msgId)} de ${hex8(idEstacao)} para ${hex8(destino)}: $texto');
  try {
    await confirmou.future.timeout(const Duration(seconds: 20));
    stdout.writeln('CONFIRMADO pelo receptor');
  } on TimeoutException {
    stdout.writeln('SEM CONFIRMACAO em 20 s');
    exitCode = 1;
  }
  mqtt.disconnect();
  exit(exitCode);
}
