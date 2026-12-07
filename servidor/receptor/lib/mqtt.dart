// Conexão com o servidor MQTT dos nós de internet (tópico redelora/<rede>/p).
// Usada pelo receptor e pelo simulador de estação.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:typed_data/typed_buffers.dart';

import 'config.dart';
import 'nucleo.dart' show quadro;

class ConexaoMqtt {
  ConexaoMqtt(this.cfg, {required this.idNo, required this.idCliente, required this.aoReceber, void Function(String)? log})
      : _log = log ?? print;

  final Config cfg;

  /// Vai nos 4 primeiros bytes de cada publicação (os nós ignoram o que eles mesmos publicaram).
  final int idNo;
  final String idCliente;

  /// Conteúdo de cada mensagem recebida no tópico (quadro completo, com os 4 bytes).
  final void Function(Uint8List quadro) aoReceber;
  final void Function(String) _log;

  late final MqttServerClient _cliente;
  StreamSubscription<dynamic>? _assinatura;

  bool get conectado => _cliente.connectionStatus?.state == MqttConnectionState.connected;

  Future<void> conectar() async {
    _cliente = MqttServerClient.withPort(cfg.mqttServidor, idCliente, cfg.mqttPorta)
      ..keepAlivePeriod = 30
      ..autoReconnect = true
      ..logging(on: false)
      ..setProtocolV311()
      ..connectionMessage = MqttConnectMessage()
          .authenticateAs(cfg.mqttUsuario, cfg.mqttSenha)
          .withClientIdentifier(idCliente)
          .startClean();
    if (cfg.mqttTls) {
      _cliente
        ..secure = true
        ..securityContext = SecurityContext.defaultContext;
    }
    _cliente.onDisconnected = () => _log('MQTT caiu; reconectando...');
    _cliente.onAutoReconnected = () {
      _log('MQTT conectado (reconexão)');
      _ouvir();
    };

    final estado = await _cliente.connect();
    if (estado?.state != MqttConnectionState.connected) {
      throw StateError('MQTT não conectou: ${estado?.returnCode}');
    }
    _cliente.subscribe(cfg.topico, MqttQos.atLeastOnce);
    _ouvir();
    _log('MQTT conectado (${cfg.mqttServidor}:${cfg.mqttPorta}, ${cfg.topico})');
  }

  void _ouvir() {
    _assinatura?.cancel();
    _assinatura = _cliente.updates?.listen((msgs) {
      for (final m in msgs) {
        final pub = m.payload;
        if (pub is! MqttPublishMessage || m.topic != cfg.topico) continue;
        aoReceber(Uint8List.fromList(pub.payload.message as List<int>));
      }
    });
  }

  /// Publica um pacote da rede, com o prefixo id_do_no.
  void publicar(List<int> pacote) {
    if (!conectado) {
      _log('MQTT desconectado: pacote não publicado (a rede ou o próximo reenvio cobre)');
      return;
    }
    final b = MqttClientPayloadBuilder()..addBuffer(Uint8Buffer()..addAll(quadro(idNo, pacote)));
    _cliente.publishMessage(cfg.topico, MqttQos.atLeastOnce, b.payload!);
  }

  void desconectar() {
    _assinatura?.cancel();
    _cliente.autoReconnect = false;
    _cliente.disconnect();
  }
}
