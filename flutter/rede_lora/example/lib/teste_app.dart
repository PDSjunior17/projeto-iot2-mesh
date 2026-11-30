// Teste do aplicativo com BLE real: dois perfis no mesmo computador, cada um
// ligado a um nó, conversando pela rede LoRa como dois celulares fariam.
//   flutter run -d linux -t lib/teste_app.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514
// Fecha com código 0 (passou) ou 1 (falhou).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'modelo.dart';
import 'rede.dart';
import 'servico.dart';

const nomeNoA = String.fromEnvironment('NO_A', defaultValue: 'RL-AEA4');
const nomeNoB = String.fromEnvironment('NO_B', defaultValue: 'RL-E514');
final _inicio = DateTime.now();
var _falhas = 0;

void log(String s) =>
    stdout.writeln('[${(DateTime.now().difference(_inicio).inMilliseconds / 1000).toStringAsFixed(1).padLeft(6)}s] $s');

void verificar(bool ok, String d) {
  log('${ok ? 'PASSOU' : 'FALHOU'}  $d');
  if (!ok) _falhas++;
}

Future<bool> ate(bool Function() cond, int segundos) async {
  for (var i = 0; i < segundos * 4; i++) {
    if (cond()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  return cond();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('Teste do aplicativo em andamento (veja o terminal)')))));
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
  final armA = ArmazenamentoMemoria(), armB = ArmazenamentoMemoria();
  final ana = Servico(RedeBle(), armA)..dados.ultimoNo = nomeNoA;
  final bia = Servico(RedeBle(), armB)..dados.ultimoNo = nomeNoB;
  // O nó preferido é lido dos dados guardados: grava antes de iniciar.
  armA.texto = '{"ultimoNo": "$nomeNoA", "meuNome": "Ana"}';
  armB.texto = '{"ultimoNo": "$nomeNoB", "meuNome": "Bia"}';
  await ana.iniciar();
  log('iniciando...');
  verificar(await ate(() => ana.conectado && ana.nomeDoNo != null, 40), 'Ana conectou sozinha ao nó preferido (${ana.nomeDoNo})');
  verificar(ana.nomeDoNo == nomeNoA, 'e é o nó $nomeNoA');

  // Bia ainda está "com o celular desligado". Ana cadastra o código dela e escreve.
  await bia.iniciar(conectarSozinho: false);
  final contatoBia = await ana.adicionarPorCodigo(bia.meuCodigo);
  verificar(contatoBia?.nome == 'Bia' && contatoBia!.cifrado, 'Ana adicionou a Bia pelo código de contato');
  final conversaBia = chaveUsuario(bia.meuId);
  await ana.enviarTexto(conversaBia, 'Oi Bia! Mensagem cifrada pelo aplicativo.');
  final longa = List.generate(30, (i) => 'Linha $i de uma mensagem longa do aplicativo. ').join();
  await ana.enviarTexto(conversaBia, longa);
  final msgsAna = ana.mensagensDe(conversaBia);
  verificar(await ate(() => msgsAna.every((m) => m.estado == Estado.aceita), 30), 'as duas mensagens ficaram com ✓ (o nó aceitou)');
  verificar(msgsAna.every((m) => m.cifrada), 'e estão marcadas como cifradas');

  log('aguardando 40 s com a Bia desligada (a rede guarda as mensagens)...');
  await Future<void>.delayed(const Duration(seconds: 40));

  // Bia liga. Ela ainda não tem a chave da Ana: as mensagens chegam ilegíveis.
  bia.dados.ultimoNo = nomeNoB;
  await bia.reconectar();
  verificar(await ate(() => bia.conectado, 40), 'Bia conectou ao nó ${bia.nomeDoNo}');
  final conversaAna = chaveUsuario(ana.meuId);
  verificar(await ate(() => bia.mensagensDe(conversaAna).length == 2, 60), 'Bia recebeu as 2 mensagens guardadas');
  verificar(bia.mensagensDe(conversaAna).every((m) => m.ilegivel), 'sem a chave da Ana elas aparecem como ilegíveis');
  verificar(bia.conversas.single.naoLidas == 2 && bia.conversas.single.titulo == 'ID ${hex8(ana.meuId)}',
      'a conversa aparece na lista com 2 não lidas');
  verificar(await ate(() => msgsAna.every((m) => m.estado == Estado.entregue), 90), 'Ana viu ✓✓ nas duas (ACK voltou pelo LoRa)');

  // Ana manda o código de contato em claro? Não: a Bia cadastra a Ana (como se lesse o QR).
  await bia.adicionarPorCodigo(ana.meuCodigo);
  verificar(bia.dados.contatos[ana.meuId]?.nome == 'Ana', 'Bia adicionou a Ana; a conversa manteve as mensagens');
  await bia.enviarTexto(conversaAna, 'Oi Ana, agora consigo ler e responder!');
  verificar(
      await ate(() => ana.mensagensDe(conversaBia).any((m) => !m.minha && m.texto.startsWith('Oi Ana') && m.cifrada), 60),
      'Ana recebeu a resposta cifrada e legível');
  await ana.enviarTexto(conversaBia, 'Perfeito.');
  verificar(await ate(() => bia.mensagensDe(conversaAna).any((m) => m.texto == 'Perfeito.' && !m.ilegivel), 60),
      'Bia leu a mensagem seguinte da Ana');

  // Grupo privado.
  final ga = await ana.entrarEmGrupoPrivado('bancada', 'senha do teste');
  final gb = await bia.entrarEmGrupoPrivado('bancada', 'senha do teste');
  verificar(ga != null && ga.id == gb?.id, 'as duas entraram no mesmo grupo privado');
  await Future<void>.delayed(const Duration(seconds: 3));
  await ana.enviarTexto(chaveGrupo(ga!.id), 'Mensagem para o grupo privado');
  verificar(await ate(() => bia.mensagensDe(chaveGrupo(ga.id)).any((m) => m.texto == 'Mensagem para o grupo privado' && m.cifrada), 60),
      'Bia recebeu a mensagem do grupo privado');

  // Fila: Ana fica sem nó, escreve, e a mensagem sai quando o nó volta.
  await ana.rede.desconectar();
  await ana.enviarTexto(conversaBia, 'escrita sem nó');
  verificar(ana.mensagensDe(conversaBia).last.estado == Estado.fila, 'sem nó, a mensagem fica na fila (relógio)');
  verificar(await ate(() => ana.conectado, 60), 'Ana reconectou sozinha');
  verificar(await ate(() => bia.mensagensDe(conversaAna).any((m) => m.texto == 'escrita sem nó'), 90),
      'a mensagem da fila foi enviada e chegou à Bia');
  ana.dispose();
  bia.dispose();
}
