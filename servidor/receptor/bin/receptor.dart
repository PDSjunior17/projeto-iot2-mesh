// Receptor das estações: assina o servidor MQTT dos nós de internet, monta as
// mensagens endereçadas a ele, grava no Firestore e confirma a entrega.
//   dart run bin/receptor.dart [arquivo .env]      (padrão: .env nesta pasta)
import 'dart:async';
import 'dart:io';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:receptor_rede_lora/firestore.dart';
import 'package:receptor_rede_lora/nucleo.dart';
import 'package:rede_lora/src/cripto.dart';

/// ID com que o receptor se apresenta no servidor MQTT (os nós ignoram o próprio ID).
const idNoReceptor = 0x52435054;

void log(String s) => stdout.writeln('${DateTime.now().toIso8601String().substring(0, 19)} $s');

Map<String, String> lerEnv(String caminho) {
  // O arquivo .env vale por padrão; variáveis de ambiente (ex.: do docker compose) têm prioridade.
  final c = <String, String>{};
  final f = File(caminho);
  if (f.existsSync()) {
    for (var l in f.readAsLinesSync()) {
      l = l.trim();
      final i = l.indexOf('=');
      if (l.isEmpty || l.startsWith('#') || i <= 0) continue;
      c[l.substring(0, i).trim()] = l.substring(i + 1).trim();
    }
  }
  c.addAll(Platform.environment);
  return c;
}

Future<Receptor> montarReceptor(Map<String, String> c) async {
  final exigir = (c['EXIGIR_CRIPTOGRAFIA'] ?? 'nao').toLowerCase() == 'sim';
  final contatos = <int, List<int>>{};
  for (final codigo in (c['CONTATOS'] ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty)) {
    final lido = lerCodigoDeContato(codigo);
    if (lido == null) throw FormatException('código de contato inválido: $codigo');
    contatos[await idDaChave(lido.publica)] = lido.publica;
  }
  final arq = c['ARQUIVO_CHAVE'];
  if (arq == null || arq.isEmpty) {
    return Receptor(id: int.parse(c['ID_RECEPTOR'] ?? 'C0', radix: 16), contatos: contatos, exigirCriptografia: exigir);
  }
  // Nível 1: a chave fica num arquivo e o ID vem dela.
  final f = File(arq);
  final ParDeChaves par;
  if (f.existsSync()) {
    final h = f.readAsStringSync().trim();
    par = await ParDeChaves.daPrivada([for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
  } else {
    par = await ParDeChaves.gerar();
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(par.privada.map((b) => b.toRadixString(16).padLeft(2, '0')).join());
    Process.runSync('chmod', ['600', f.path]);
  }
  log('código de contato do receptor (use nas estações): ${par.codigo('receptor')}');
  return Receptor(id: par.id, identidade: par, contatos: contatos, exigirCriptografia: exigir);
}

Future<void> main(List<String> args) async {
  final c = lerEnv(args.isEmpty ? '.env' : args.first);
  for (final k in ['MQTT_SERVIDOR', 'MQTT_USUARIO', 'MQTT_SENHA', 'FIREBASE_CHAVE']) {
    if ((c[k] ?? '').isEmpty) {
      stderr.writeln('falta $k (veja exemplo.env)');
      exit(2);
    }
  }
  final receptor = await montarReceptor(c);
  final banco = await Firestore.abrir(c['FIREBASE_CHAVE']!, banco: c['FIREBASE_BANCO'] ?? '(default)');
  final topico = 'redelora/${c['REDE'] ?? 'publica'}/p';
  log('receptor ${hex8(receptor.id)}; projeto ${banco.projeto}, banco ${banco.banco}; tópico $topico');

  final mqtt = MqttServerClient.withPort(c['MQTT_SERVIDOR']!, 'rl-receptor-${hex8(receptor.id)}', int.parse(c['MQTT_PORTA'] ?? '8883'))
    ..secure = true
    ..securityContext = SecurityContext.defaultContext
    ..keepAlivePeriod = 30
    ..autoReconnect = true
    ..resubscribeOnAutoReconnect = true
    ..logging(on: false)
    ..setProtocolV311();
  mqtt.onConnected = () => log('MQTT conectado');
  mqtt.onAutoReconnect = () => log('MQTT caiu; reconectando...');
  mqtt.onAutoReconnected = () => log('MQTT reconectado');

  Future<void> aoChegar(List<int> carga) async {
    if (carga.length <= 4) return;
    final origem = carga[0] | (carga[1] << 8) | (carga[2] << 16) | (carga[3] << 24);
    if (origem == idNoReceptor) return; // o que o próprio receptor publicou
    final r = await receptor.tratar(carga.sublist(4));
    final m = r.nova;
    if (m != null) {
      final estacao = hex8(m.remetente), agora = DateTime.now();
      try {
        await banco.gravar('estacoes/$estacao/${m.ehLeitura ? 'leituras' : 'mensagens'}/${hex8(m.msgId)}', {
          'recebidoEm': agora,
          'texto': m.texto,
          'cifrada': m.cifrada,
          if (m.ilegivel) 'ilegivel': true,
          if (m.ehLeitura) 'valores': Map<String, Object?>.of(m.valores),
        });
        await banco.gravar('estacoes/$estacao', {
          'id': estacao,
          'vistoEm': agora,
          if (m.ehLeitura) 'ultima': Map<String, Object?>.of(m.valores),
          if (m.ehLeitura) 'ultimaEm': agora,
          if (!m.ehLeitura && !m.ilegivel) 'ultimaMensagem': m.texto,
        });
        log('${m.ehLeitura ? 'LEITURA' : 'MENSAGEM'} $estacao ${hex8(m.msgId)}${m.cifrada ? ' (cifrada)' : ''}: ${m.ilegivel ? '<ilegível>' : m.texto}');
      } on Object catch (e) {
        // Sem gravar não confirma: o nó reenvia e a leitura não se perde.
        log('ERRO ao gravar ${hex8(m.msgId)}: $e');
        receptor.esquecer(m.msgId);
        return;
      }
    }
    if (r.ack != null && mqtt.connectionStatus?.state == MqttConnectionState.connected) {
      final b = MqttClientPayloadBuilder();
      envelopar(idNoReceptor, r.ack!).forEach(b.addByte);
      mqtt.publishMessage(topico, MqttQos.atMostOnce, b.payload!);
    }
  }

  await mqtt.connect(c['MQTT_USUARIO'], c['MQTT_SENHA']);
  mqtt.subscribe(topico, MqttQos.atMostOnce);
  // Um pacote por vez, na ordem de chegada.
  var fila = Future<void>.value();
  mqtt.updates!.listen((lote) {
    for (final m in lote) {
      final carga = List<int>.of((m.payload as MqttPublishMessage).payload.message);
      fila = fila.then((_) => aoChegar(carga)).catchError((Object e) => log('ERRO: $e'));
    }
  });
  ProcessSignal.sigint.watch().listen((_) {
    log('encerrando');
    mqtt.disconnect();
    banco.fechar();
    exit(0);
  });
}
