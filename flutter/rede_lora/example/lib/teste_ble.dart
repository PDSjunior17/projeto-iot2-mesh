// Teste de bancada da biblioteca Dart com BLE real (Linux ou Android).
//
// O mesmo computador faz dois usuários, cada um ligado a um nó:
//   flutter run -d linux -t lib/teste_ble.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514
// O resultado sai no terminal e o app fecha com código 0 (passou) ou 1 (falhou).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:rede_lora/rede_lora.dart';

const nomeNoA = String.fromEnvironment('NO_A', defaultValue: 'RL-AEA4');
const nomeNoB = String.fromEnvironment('NO_B', defaultValue: 'RL-E514');
const idA = 0xA1, idB = 0xB2, grupo = 0x47;

final _inicio = DateTime.now();
var _falhas = 0;

void log(String s) {
  final t = DateTime.now().difference(_inicio).inMilliseconds / 1000;
  stdout.writeln('[${t.toStringAsFixed(1).padLeft(6)}s] $s');
}

void verificar(bool ok, String descricao) {
  log('${ok ? 'PASSOU' : 'FALHOU'}  $descricao');
  if (!ok) _falhas++;
}

/// Espera até [n] itens de [s] que satisfaçam [teste], ou o tempo acabar.
Future<List<T>> esperar<T>(Stream<T> s, Duration tempo, {int n = 1, bool Function(T)? teste}) async {
  final itens = <T>[];
  final pronto = Completer<void>();
  final sub = s.listen((v) {
    if (teste == null || teste(v)) itens.add(v);
    if (itens.length >= n && !pronto.isCompleted) pronto.complete();
  });
  await pronto.future.timeout(tempo, onTimeout: () {});
  await sub.cancel();
  return itens;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('Teste BLE em andamento (veja o terminal)')))));
  try {
    await roteiro();
  } catch (e, st) {
    log('ERRO: $e\n$st');
    _falhas++;
  }
  log(_falhas == 0 ? 'RESULTADO: tudo passou' : 'RESULTADO: $_falhas falha(s)');
  exit(_falhas == 0 ? 0 : 1);
}

Future<void> roteiro() async {
  log('procurando $nomeNoA e $nomeNoB...');
  final nos = await ClienteRedeLoRa.procurarNos(tempo: const Duration(seconds: 8));
  log('encontrados: ${nos.map((n) => '${n.nome} (${n.rssi} dBm)').join(', ')}');
  final noA = nos.where((n) => n.nome == nomeNoA).firstOrNull;
  final noB = nos.where((n) => n.nome == nomeNoB).firstOrNull;
  verificar(noA != null && noB != null, 'busca encontrou os dois nós');
  if (noA == null || noB == null) return;

  // 1. A conecta e manda duas mensagens para B, que ainda está desconectado.
  final a = ClienteRedeLoRa(id: idA);
  final regA = esperar(a.registrado, const Duration(seconds: 10));
  await a.conectar(noA);
  verificar((await regA).isNotEmpty, 'A conectou e registrou em $nomeNoA');

  const curta = 'ola B, mensagem curta pelo app Flutter';
  final longa = List.generate(60, (i) => 'linha $i da mensagem longa enviada pelo Flutter; ').join();
  final aceitas = esperar(a.aceitas, const Duration(seconds: 20), n: 2);
  final idCurta = await a.enviarTexto(idB, curta);
  final idLonga = await a.enviarTexto(idB, longa);
  log('A enviou curta ${hex(idCurta)} e longa ${hex(idLonga)} (${longa.length} B)');
  final ac = await aceitas;
  verificar(ac.contains(idCurta) && ac.contains(idLonga), 'nó A aceitou as duas mensagens');

  log('aguardando 45 s para as mensagens atravessarem o LoRa...');
  final entregues = esperar(a.entregues, const Duration(seconds: 150), n: 2);
  await Future<void>.delayed(const Duration(seconds: 45));

  // 2. B conecta no outro nó e recebe as guardadas.
  final b = ClienteRedeLoRa(id: idB);
  final regB = esperar(b.registrado, const Duration(seconds: 10));
  final recebidasB = esperar(b.mensagens, const Duration(seconds: 60), n: 2, teste: (m) => m.remetente == idA);
  await b.conectar(noB);
  final rb = await regB;
  verificar(rb.isNotEmpty, 'B conectou e registrou em $nomeNoB (${rb.firstOrNull} pendentes)');
  final msgs = await recebidasB;
  final mCurta = msgs.where((m) => m.msgId == idCurta).firstOrNull;
  final mLonga = msgs.where((m) => m.msgId == idLonga).firstOrNull;
  verificar(mCurta?.texto == curta, 'B recebeu a curta íntegra');
  verificar(mLonga?.texto == longa, 'B recebeu a longa íntegra (${mLonga?.dados.length ?? 0} B)');

  // 3. O ACK volta pelo LoRa até A.
  final en = await entregues;
  verificar(en.contains(idCurta) && en.contains(idLonga), 'A recebeu a confirmação de entrega das duas');

  // 4. B responde; A está conectado e recebe na hora.
  const resposta = 'resposta de B para A';
  final recebidasA = esperar(a.mensagens, const Duration(seconds: 60), teste: (m) => m.remetente == idB);
  final idResp = await b.enviarTexto(idA, resposta);
  log('B enviou resposta ${hex(idResp)}');
  final ra = await recebidasA;
  verificar(ra.isNotEmpty && ra.first.texto == resposta, 'A recebeu a resposta ao vivo');

  // 5. Grupo: B entra no grupo e A manda para o grupo.
  await b.adicionarGrupo(grupo);
  await Future<void>.delayed(const Duration(seconds: 2));
  const textoGrupo = 'mensagem para o grupo 47';
  final recebidasGrupo = esperar(b.mensagens, const Duration(seconds: 60), teste: (m) => m.grupo);
  final idGrupo = await a.enviarTexto(grupo, textoGrupo, grupo: true);
  log('A enviou ao grupo ${hex(idGrupo)}');
  final rg = await recebidasGrupo;
  verificar(rg.isNotEmpty && rg.first.texto == textoGrupo && rg.first.destino == grupo, 'B recebeu a mensagem do grupo');

  // 6. Criptografia nível 1: cada um ganha um par de chaves (o ID passa a vir
  //    da chave) e conhece a chave pública do outro, como se tivesse lido o QR.
  final ka = await ParDeChaves.gerar(), kb = await ParDeChaves.gerar();
  final regA2 = esperar(a.registrado, const Duration(seconds: 10));
  final regB2 = esperar(b.registrado, const Duration(seconds: 10));
  await a.definirIdentidade(ka);
  await b.definirIdentidade(kb);
  await a.adicionarContato(kb.publica);
  verificar((await regA2).isNotEmpty && (await regB2).isNotEmpty, 'A e B registraram os IDs derivados das chaves');
  const segredo = 'mensagem cifrada ponta a ponta';
  final cifradasB = esperar(b.mensagens, const Duration(seconds: 60), n: 1, teste: (m) => m.remetente == ka.id);
  final entregueCif = esperar(a.entregues, const Duration(seconds: 90));
  final idCif = await a.enviarTexto(kb.id, segredo);
  // B ainda não tem a chave de A: a primeira chega ilegível.
  final c1 = await cifradasB;
  verificar(c1.isNotEmpty && c1.first.cifrada && c1.first.ilegivel, 'sem a chave do remetente, B recebe como ilegível');
  verificar((await entregueCif).contains(idCif), 'A recebeu a confirmação da cifrada');
  await b.adicionarContato(ka.publica);
  final longaCif = List.generate(40, (i) => 'linha $i cifrada e em blocos; ').join();
  final cifradasB2 = esperar(b.mensagens, const Duration(seconds: 90), n: 2, teste: (m) => m.remetente == ka.id);
  await a.enviarTexto(kb.id, segredo);
  await a.enviarTexto(kb.id, longaCif);
  final c2 = await cifradasB2;
  verificar(c2.any((m) => m.cifrada && !m.ilegivel && m.texto == segredo), 'B abriu a mensagem cifrada curta');
  verificar(c2.any((m) => m.cifrada && m.texto == longaCif), 'B abriu a cifrada longa (${longaCif.length} B em blocos)');
  final cifradasA = esperar(a.mensagens, const Duration(seconds: 60), teste: (m) => m.remetente == kb.id);
  await b.enviarTexto(ka.id, 'resposta cifrada');
  final c3 = await cifradasA;
  verificar(c3.isNotEmpty && c3.first.cifrada && c3.first.texto == 'resposta cifrada', 'A abriu a resposta cifrada');

  // 7. Grupo privado: mesma senha = mesmo ID e mesma chave.
  final ga = await GrupoPrivado.entrar('bancada', 'senha de teste');
  final gb = await GrupoPrivado.entrar('bancada', 'senha de teste');
  await a.entrarEmGrupoPrivado(ga);
  await b.entrarEmGrupoPrivado(gb);
  await Future<void>.delayed(const Duration(seconds: 2));
  final privadas = esperar(b.mensagens, const Duration(seconds: 60), teste: (m) => m.grupo && m.destino == gb.id);
  await a.enviarTexto(ga.id, 'so quem tem a senha le', grupo: true);
  final gp = await privadas;
  verificar(ga.id == gb.id && gp.isNotEmpty && gp.first.cifrada && gp.first.texto == 'so quem tem a senha le',
      'B abriu a mensagem do grupo privado');

  await a.fechar();
  await b.fechar();
}

String hex(int v) => v.toRadixString(16).toUpperCase().padLeft(8, '0');
