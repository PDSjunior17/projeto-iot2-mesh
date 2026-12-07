// Receptor da estação de monitoramento: destinatário da rede (ID_RECEPTOR).
// Recebe os pacotes do MQTT, grava as leituras no Firestore, confirma (ACK) e
// envia para as estações os comandos que o site pôs na fila `comandos`.
// Configuração: .env (modelo em exemplo.env). Ver README.md.
import 'dart:async';
import 'dart:io';

import 'package:receptor_rede_lora/config.dart';
import 'package:receptor_rede_lora/firestore.dart';
import 'package:receptor_rede_lora/identidade.dart';
import 'package:receptor_rede_lora/mqtt.dart';
import 'package:receptor_rede_lora/nucleo.dart';
import 'package:receptor_rede_lora/rede/cripto.dart';

void log(String m) => stdout.writeln('${DateTime.now().toIso8601String()} $m');

Future<void> main() async {
  // Qualquer erro não tratado derruba o processo com código 1: o Docker reinicia,
  // e a causa fica no log (antes, saídas com código 0 não explicavam nada).
  await runZonedGuarded(_principal, (e, st) {
    log('ERRO fatal: $e\n$st');
    exit(1);
  });
}

Future<void> _principal() async {
  final cfg = Config.carregar();
  final faltam = cfg.faltando();
  if (faltam.isNotEmpty) {
    log('falta ${faltam.join(', ')} no .env (veja exemplo.env)');
    exit(2);
  }

  // Criptografia nível 1 (opcional): com ARQUIVO_CHAVE o ID do receptor vem da chave.
  ParDeChaves? identidade;
  final arquivoChave = cfg.arquivoChave;
  if (arquivoChave != null) identidade = await carregarOuCriarChave(arquivoChave, log: log);
  final idReceptor = identidade?.id ?? cfg.idReceptor;
  final contatos = await lerContatos(cfg.contatos, log: log);
  log('receptor ${hex8(idReceptor)} na rede "${cfg.rede}"'
      '${identidade != null ? ', nível 1 com ${contatos.length} contato(s)' : ''}'
      '${cfg.exigirCriptografia ? ', só aceita mensagens cifradas' : ''}');
  if (identidade != null) {
    log('código de contato do receptor (CONTATO_CENTRAL nas estações): ${identidade.codigo('receptor')}');
    if (cfg.idReceptor != idReceptor) {
      log('AVISO: com ARQUIVO_CHAVE o ID é ${hex8(idReceptor)} (ID_RECEPTOR=${hex8(cfg.idReceptor)} é ignorado)');
    }
  }

  // Firestore: confere já na partida se a chave e o banco estão certos.
  final fs = await Firestore.conectar(cfg.firebaseChave, cfg.firebaseBanco);
  try {
    await fs.consultar('comandos', limite: 1);
  } on ErroFirestore catch (e) {
    log('ERRO no Firestore (projeto ${fs.projeto}, banco ${cfg.firebaseBanco}): ${e.mensagem}');
    if (e.status == 404) log('confira FIREBASE_BANCO: o ID do banco aparece no console do Firebase, em Firestore');
    exit(1);
  }
  log('Firestore ok (projeto ${fs.projeto}, banco ${cfg.firebaseBanco})');

  // Tudo o que mexe no estado do núcleo passa por esta fila, um de cada vez.
  var fila = Future<void>.value();
  void naFila(Future<void> Function() tarefa) {
    fila = fila.then((_) => tarefa()).catchError((Object e, StackTrace st) => log('ERRO: $e\n$st'));
  }

  late final ConexaoMqtt mqtt;
  final nucleo = Nucleo(
    idReceptor: idReceptor,
    banco: FirestoreBanco(fs),
    publicar: (p) => mqtt.publicar(p),
    identidade: identidade,
    contatos: contatos,
    exigirCriptografia: cfg.exigirCriptografia,
    comandoValidade: cfg.comandoValidade,
    log: log,
  );
  mqtt = ConexaoMqtt(
    cfg,
    idNo: idReceptor,
    // ID fixo: um segundo receptor com o mesmo ID derruba o primeiro (só um por rede).
    idCliente: 'rl-receptor-${hex8(idReceptor)}',
    aoReceber: (q) => naFila(() => nucleo.receberQuadro(q)),
    log: log,
  );
  await mqtt.conectar();

  Timer.periodic(const Duration(minutes: 1), (_) => naFila(() async => nucleo.limpar()));
  if (cfg.comandos) {
    naFila(nucleo.retomarComandos);
    Timer.periodic(cfg.comandosIntervalo, (_) => naFila(nucleo.verificarComandos));
    log('comandos do site: consulta a cada ${cfg.comandosIntervalo.inSeconds} s');
  } else {
    log('comandos do site desligados (COMANDOS=nao)');
  }

  if (!Platform.isWindows) {
    for (final s in [ProcessSignal.sigterm, ProcessSignal.sigint]) {
      s.watch().listen((_) {
        log('encerrando (sinal ${s.toString()})');
        mqtt.desconectar();
        fs.fechar();
        exit(0);
      });
    }
  }
  await Completer<void>().future; // roda até receber um sinal
}
