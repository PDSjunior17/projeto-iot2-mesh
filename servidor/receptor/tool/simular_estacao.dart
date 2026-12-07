// Simula uma estação pelo MQTT, como se um nó de internet tivesse publicado.
// Usa o mesmo .env do receptor (servidor MQTT, REDE, ID_RECEPTOR).
//
//   dart run tool/simular_estacao.dart "T=23.0;U=63.0;bat=90"
//       manda uma leitura da estação 000000E5 e espera o ACK do receptor (20 s)
//   dart run tool/simular_estacao.dart --estacao E6 "T=22.1;U=58.0"
//       outra estação (ID em hexadecimal)
//   dart run tool/simular_estacao.dart --escutar [--estacao E5] [--intervalo 60]
//       fica no ar como a estação: manda leituras de tempos em tempos e responde aos
//       comandos do site (ler, status, led on/off, intervalo), como o Estacao.h. Ctrl+C sai.
//   --receptor <ID>   ID do receptor, se for diferente do ID_RECEPTOR do .env
//
// O simulador não cifra: com EXIGIR_CRIPTOGRAFIA=sim o receptor descarta o que ele mandar.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:receptor_rede_lora/config.dart';
import 'package:receptor_rede_lora/mqtt.dart';
import 'package:receptor_rede_lora/nucleo.dart' show hex8, lerU32;
import 'package:receptor_rede_lora/rede/compressao.dart';
import 'package:receptor_rede_lora/rede/fragmentacao.dart';
import 'package:receptor_rede_lora/rede/protocolo.dart';

final _rnd = Random.secure();

Future<void> main(List<String> args) async {
  final cfg = Config.carregar();
  if (cfg.mqttServidor.isEmpty || cfg.mqttUsuario.isEmpty) {
    stderr.writeln('falta MQTT_SERVIDOR/MQTT_USUARIO/MQTT_SENHA no .env (veja exemplo.env)');
    exit(2);
  }
  var estacao = 0xE5, receptor = cfg.idReceptor, intervalo = 60;
  var escutar = false;
  String? texto;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--estacao':
        estacao = int.parse(args[++i], radix: 16);
      case '--receptor':
        receptor = int.parse(args[++i], radix: 16);
      case '--intervalo':
        intervalo = int.parse(args[++i]);
      case '--escutar':
        escutar = true;
      default:
        texto = args[i];
    }
  }
  final sim = Simulador(cfg, estacao, receptor);
  await sim.conectar();

  if (!escutar) {
    final t = texto ?? 'T=23.0;U=63.0;bat=90';
    final ok = await sim.enviar(t);
    sim.mqtt.desconectar();
    exit(ok ? 0 : 1);
  }

  stdout.writeln('estação ${hex8(estacao)} no ar; leituras a cada $intervalo s; Ctrl+C para sair');
  sim.intervalo = intervalo;
  unawaited(sim.enviar(sim.leitura()));
  sim.agendar();
  await ProcessSignal.sigint.watch().first;
  sim.mqtt.desconectar();
  exit(0);
}

class Simulador {
  Simulador(this.cfg, this.estacao, this.receptor);

  final Config cfg;
  final int estacao;
  final int receptor;
  final int idNo = 0x51000000 | _rnd.nextInt(0xFFFF); // "nó" que publica
  late final ConexaoMqtt mqtt;
  final _esperando = <int, Completer<void>>{};
  final _remontador = Remontador();
  final _vistas = <int>{};
  Timer? _timer;
  int intervalo = 60;
  bool led = false;
  int enviadas = 0, entregues = 0;

  Future<void> conectar() async {
    mqtt = ConexaoMqtt(cfg,
        idNo: idNo,
        idCliente: 'rl-sim-${idNo.toRadixString(16)}',
        aoReceber: (q) => unawaited(_receber(q)),
        log: (m) => stdout.writeln(m));
    await mqtt.conectar();
  }

  void agendar() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: intervalo), (_) => unawaited(enviar(leitura())));
  }

  String leitura() {
    final h = DateTime.now().millisecondsSinceEpoch / 3600e3;
    final t = 23 + 3 * sin(h / 24 * 2 * pi) + (_rnd.nextDouble() - 0.5) * 0.4;
    final u = 60 - 6 * sin(h / 24 * 2 * pi) + (_rnd.nextDouble() - 0.5) * 2;
    return 'T=${t.toStringAsFixed(1)};U=${u.toStringAsFixed(1)};bat=${90 - enviadas % 10}';
  }

  /// Manda [texto] para o receptor e espera o ACK (até 20 s).
  Future<bool> enviar(String texto) async {
    final msgId = _rnd.nextInt(0xFFFFFFFF) + 1;
    var flags = 0;
    var carga = Uint8List.fromList(utf8.encode(texto));
    final comp = comprimir(carga);
    if (comp.length < carga.length) {
      flags |= Flags.comprimido;
      carga = comp;
    }
    final espera = _esperando[msgId] = Completer<void>();
    final pacotes = fragmentar(Envelope(msgId: msgId, destino: receptor, remetente: estacao, flags: flags), carga);
    for (final p in pacotes) {
      mqtt.publicar(p);
    }
    enviadas++;
    stdout.writeln('enviado ${hex8(msgId)} de ${hex8(estacao)} para ${hex8(receptor)}: $texto');
    try {
      await espera.future.timeout(const Duration(seconds: 20));
      entregues++;
      stdout.writeln('  CONFIRMADO pelo receptor');
      return true;
    } on TimeoutException {
      stdout.writeln('  SEM CONFIRMACAO em 20 s (receptor parado? REDE ou ID_RECEPTOR diferentes?)');
      return false;
    } finally {
      _esperando.remove(msgId);
    }
  }

  Future<void> _receber(Uint8List q) async {
    if (q.length <= 4 || lerU32(q) == idNo) return;
    final p = Pacote.decodificar(q.sublist(4));
    if (p == null) return;
    if (p.idi == Idi.ack) {
      final c = _esperando[p.msgId];
      if (c != null && !c.isCompleted) c.complete();
      return;
    }
    if (p.idi != Idi.bloco && (p.destino != estacao || p.grupo)) return;
    final mc = _remontador.alimentar(p);
    if (mc == null || mc.env.destino != estacao) return;
    // Na rede de verdade, quem confirma é o nó ao entregar por Bluetooth.
    mqtt.publicar(Pacote(idi: Idi.ack, msgId: mc.env.msgId).codificar());
    if (!_vistas.add(mc.env.msgId)) return; // repetida
    if (mc.env.flags & Flags.nivel1 != 0) {
      stdout.writeln('comando cifrado recebido: o simulador não decifra (ignorado)');
      return;
    }
    var dados = mc.dados;
    if (mc.env.flags & Flags.comprimido != 0) dados = descomprimir(dados);
    final cmd = utf8.decode(dados, allowMalformed: true);
    if (mc.env.remetente != receptor) {
      stdout.writeln('mensagem de ${hex8(mc.env.remetente)} ignorada (só a central manda): $cmd');
      return;
    }
    final resposta = executar(cmd);
    stdout.writeln('comando "$cmd" -> "$resposta"');
    await enviar(resposta);
  }

  /// O mesmo que Estacao::executar (arduino/RedeLoRa/examples/estacao_sensor/Estacao.h).
  String executar(String comando) {
    if (comando == 'ler') return leitura();
    if (comando == 'led on' || comando == 'led off') {
      led = comando == 'led on';
      return led ? 'ok led on' : 'ok led off';
    }
    if (comando.startsWith('intervalo ')) {
      final s = int.tryParse(comando.substring(10).trim()) ?? 0;
      if (s < 10 || s > 86400) return 'erro: intervalo de 10 a 86400';
      intervalo = s;
      agendar();
      return 'ok intervalo $s';
    }
    if (comando == 'status') {
      return 'led=${led ? 'on' : 'off'};intervalo=$intervalo;enviadas=$enviadas;entregues=$entregues';
    }
    return 'erro: comando desconhecido';
  }
}
