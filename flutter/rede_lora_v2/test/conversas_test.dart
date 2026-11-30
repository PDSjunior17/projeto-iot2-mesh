// Testes do aplicativo com uma rede falsa no lugar do Bluetooth.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora/rede_lora.dart';
import 'package:rede_lora_v2/comum/identidade.dart';
import 'package:rede_lora_v2/conversas/modelo.dart';
import 'package:rede_lora_v2/comum/rede.dart';
import 'package:rede_lora_v2/conversas/servico.dart';
import 'package:rede_lora_v2/conversas/telas/inicio.dart';
import 'package:rede_lora_v2/conversas/tema.dart' show quandoCurto, dia;
import 'package:rede_lora_v2/feed/tema.dart' show tema;

class RedeFalsa extends Rede {
  final _mensagens = StreamController<Recebida>.broadcast(sync: true);
  final _aceitas = StreamController<int>.broadcast(sync: true);
  final _entregues = StreamController<int>.broadcast(sync: true);
  final _erros = StreamController<(int, int)>.broadcast(sync: true);
  final _conexao = StreamController<bool>.broadcast(sync: true);
  bool ligado = false;
  bool temNo = true;
  int proximoId = 100;
  final enviados = <(int destino, String texto, bool grupo, int msgId)>[];
  final contatos = <String>[];
  final grupos = <int>[];
  ParDeChaves? identidade;

  @override
  Stream<Recebida> get mensagens => _mensagens.stream;
  @override
  Stream<int> get aceitas => _aceitas.stream;
  @override
  Stream<int> get entregues => _entregues.stream;
  @override
  Stream<(int, int)> get erros => _erros.stream;
  @override
  Stream<bool> get conexao => _conexao.stream;
  @override
  bool get conectado => ligado;
  @override
  String? get nomeDoNo => ligado ? 'RL-TESTE' : null;

  @override
  Future<void> definirIdentidade(ParDeChaves par) async => identidade = par;
  @override
  Future<void> adicionarContato(List<int> chavePublica) async => contatos.add(paraHex(chavePublica));
  @override
  Future<void> entrarEmGrupo(int id) async => grupos.add(id);
  @override
  Future<void> entrarEmGrupoPrivado(GrupoPrivado grupo) async => grupos.add(grupo.id);

  @override
  Future<String?> conectar({String? preferido}) async {
    if (!temNo) return null;
    ligado = true;
    _conexao.add(true);
    return 'RL-TESTE';
  }

  @override
  Future<void> desconectar() async => cair();

  void cair() {
    ligado = false;
    _conexao.add(false);
  }

  @override
  Future<int> enviarTexto(int destino, String texto, {bool grupo = false}) async {
    if (!ligado) throw Exception('desconectado');
    final id = proximoId++;
    enviados.add((destino, texto, grupo, id));
    return id;
  }

  @override
  Future<int> enviarArquivo(int destino, ReferenciaArquivo ref, {bool grupo = false}) async {
    final id = proximoId++;
    enviados.add((destino, 'arquivo:${ref.nome}', grupo, id));
    return id;
  }

  void chegar(int remetente, String texto,
          {int msgId = 0, int? grupo, bool cifrada = false, bool ilegivel = false, int para = 0}) =>
      _mensagens.add(Recebida(
          msgId: msgId == 0 ? proximoId++ : msgId,
          remetente: remetente,
          destino: grupo ?? para,
          grupo: grupo != null,
          dados: Uint8List.fromList(utf8.encode(texto)),
          cifrada: cifrada,
          ilegivel: ilegivel));
  void aceitar(int id) => _aceitas.add(id);
  void entregar(int id) => _entregues.add(id);
  void erro(int codigo, int id) => _erros.add((codigo, id));
}

Future<(Servico, RedeFalsa, ArmazenamentoMemoria)> criar({ArmazenamentoMemoria? arm, bool ligado = true}) async {
  final rede = RedeFalsa()..ligado = ligado;
  final a = arm ?? ArmazenamentoMemoria();
  final s = Servico(rede, a, identidade: _ids[a] ??= Identidade(null));
  await s.iniciar(conectarSozinho: false);
  return (s, rede, a);
}

/// A identidade pertence ao armazenamento: reabrir com o mesmo armazenamento mantém o ID.
final _ids = Expando<Identidade>();

void main() {
  group('serviço', () {
    test('primeiro uso cria a identidade e ela é mantida', () async {
      final (s, rede, arm) = await criar();
      expect(s.meuId, isNot(0));
      expect(rede.identidade!.id, s.meuId);
      expect(s.meuCodigo, startsWith('RL1:'));
      final (s2, _, _) = await criar(arm: arm);
      expect(s2.meuId, s.meuId);
    });

    test('mensagem: fila sem nó, depois enviada, aceita e entregue', () async {
      final (s, rede, _) = await criar(ligado: false);
      await s.adicionarPorId(0xE5, 'Estação');
      final conversa = chaveUsuario(0xE5);
      await s.enviarTexto(conversa, 'led on');
      await s.enviarTexto(conversa, '  status  ');
      var msgs = s.mensagensDe(conversa);
      expect(msgs.map((m) => m.estado), [Estado.fila, Estado.fila]);
      expect(rede.enviados, isEmpty);

      await rede.conectar(); // o nó apareceu: a fila sai sozinha, na ordem
      await Future<void>.delayed(Duration.zero);
      expect(rede.enviados.map((e) => e.$2), ['led on', 'status']);
      expect(rede.enviados.first.$1, 0xE5);
      expect(msgs.map((m) => m.estado), [Estado.enviada, Estado.enviada]);

      final id = rede.enviados.first.$4;
      rede.aceitar(id);
      expect(msgs[0].estado, Estado.aceita);
      rede.entregar(id);
      expect(msgs[0].estado, Estado.entregue);
      rede.aceitar(id); // um "aceita" atrasado não rebaixa a entregue
      expect(msgs[0].estado, Estado.entregue);
      rede.erro(3, rede.enviados[1].$4); // o nó ficou sem espaço
      expect(msgs[1].estado, Estado.erro);
      await s.reenviar(msgs[1]);
      expect(msgs[1].estado, Estado.enviada);
      expect(rede.enviados.length, 3);
    });

    test('conexão cai no meio: o que não saiu continua na fila', () async {
      final (s, rede, _) = await criar();
      await s.adicionarPorId(7, 'Sete');
      rede.cair();
      await s.enviarTexto(chaveUsuario(7), 'uma');
      expect(s.mensagensDe(chaveUsuario(7)).single.estado, Estado.fila);
      await rede.conectar();
      await Future<void>.delayed(Duration.zero);
      expect(s.mensagensDe(chaveUsuario(7)).single.estado, Estado.enviada);
    });

    test('recebidas: contato novo, repetidas, não lidas e grupos', () async {
      final (s, rede, _) = await criar();
      rede.chegar(0xAA, 'oi', msgId: 5);
      rede.chegar(0xAA, 'oi', msgId: 5); // a rede entregou duas vezes
      rede.chegar(0xAA, 'tudo bem?');
      expect(s.dados.contatos[0xAA]!.nome, 'ID 000000AA');
      var c = s.conversas.single;
      expect(c.naoLidas, 2);
      expect(c.ultima!.texto, 'tudo bem?');
      s.abrir(c.chave);
      expect(s.conversas.single.naoLidas, 0);
      rede.chegar(0xAA, 'chegou com a conversa aberta');
      expect(s.conversas.single.naoLidas, 0);
      s.abrir(null);
      rede.chegar(0xAA, 'mais uma');
      expect(s.conversas.single.naoLidas, 1);

      rede.chegar(0xBB, 'no grupo', grupo: 0x47); // não estou nesse grupo
      expect(s.conversas.length, 1);
      await s.entrarEmGrupoPublico(0x47, 'Vizinhos');
      expect(rede.grupos, contains(0x47));
      rede.chegar(0xBB, 'no grupo', grupo: 0x47);
      final g = s.conversas.firstWhere((x) => x.grupo);
      expect(g.titulo, 'Vizinhos');
      expect(g.ultima!.remetente, 0xBB);
      await s.enviarTexto(g.chave, 'para todos');
      expect(rede.enviados.last.$3, isTrue);
    });

    test('contato pelo código: cifrado; código inválido e o próprio são recusados', () async {
      final (s, rede, _) = await criar();
      final outro = await ParDeChaves.gerar();
      expect(await s.adicionarPorCodigo('RL1:abc'), isNull);
      expect(await s.adicionarPorCodigo(s.meuCodigo), isNull);
      final c = await s.adicionarPorCodigo(outro.codigo('Bia'));
      expect(c!.nome, 'Bia');
      expect(c.id, outro.id);
      expect(c.cifrado, isTrue);
      expect(rede.contatos, [paraHex(outro.publica)]);
      // Quem já existia só pelo ID ganha a chave e mantém a conversa.
      final leo = await ParDeChaves.gerar();
      await s.adicionarPorId(leo.id, 'Leo');
      rede.chegar(leo.id, 'antes da chave');
      await s.adicionarPorCodigo(leo.codigo());
      expect(s.dados.contatos[leo.id]!.cifrado, isTrue);
      expect(s.dados.contatos[leo.id]!.nome, 'Leo');
      expect(s.mensagensDe(chaveUsuario(leo.id)).length, 1);
    });

    test('grupo privado: mesmo nome e senha dão o mesmo grupo; limite de 8', () async {
      final (s, rede, _) = await criar();
      final (s2, _, _) = await criar();
      final g1 = await s.entrarEmGrupoPrivado('familia', 'segredo');
      final g2 = await s2.entrarEmGrupoPrivado('familia', 'segredo');
      expect(g1!.id, g2!.id);
      expect(g1.privado, isTrue);
      expect(rede.grupos, contains(g1.id));
      expect(await s.entrarEmGrupoPrivado('', 'x'), isNull);
      for (var i = 1; i <= 7; i++) {
        expect(await s.entrarEmGrupoPublico(i, ''), isNotNull);
      }
      expect(await s.entrarEmGrupoPublico(99, 'nono'), isNull);
    });

    test('tudo é guardado e volta ao reabrir', () async {
      final (s, rede, arm) = await criar();
      final outro = await ParDeChaves.gerar();
      await s.adicionarPorCodigo(outro.codigo('Bia'));
      await s.entrarEmGrupoPrivado('familia', 'segredo');
      await s.salvarPerfil(nome: 'Paulo', servidor: 'http://srv:8090/', token: 't', exigir: true);
      await s.enviarTexto(chaveUsuario(outro.id), 'guardada');
      rede.entregar(rede.enviados.single.$4);
      rede.chegar(outro.id, 'resposta', cifrada: true);
      await Future<void>.delayed(Duration.zero);

      final (s2, rede2, _) = await criar(arm: arm);
      expect(s2.dados.meuNome, 'Paulo');
      expect(s2.dados.servidorArquivos, 'http://srv:8090');
      expect(s2.dados.exigirCriptografia, isTrue); // vale só nas conversas, não no rádio todo
      expect(rede2.contatos, [paraHex(outro.publica)]); // a chave volta para a rede
      expect(rede2.grupos.length, 1);
      final msgs = s2.mensagensDe(chaveUsuario(outro.id));
      expect(msgs.map((m) => m.texto), ['guardada', 'resposta']);
      expect(msgs[0].estado, Estado.entregue);
      expect(msgs[1].cifrada, isTrue);
      // Arquivo estragado não trava o aplicativo.
      arm.texto = '{isto não é json';
      final (s3, _, _) = await criar(arm: arm);
      expect(s3.dados.contatos, isEmpty);
    });

    test('exigir criptografia: sem chave a mensagem não sai', () async {
      final (s, rede, _) = await criar();
      await s.salvarPerfil(exigir: true);
      await s.adicionarPorId(0xE5, 'Estação');
      await s.enviarTexto(chaveUsuario(0xE5), 'em claro');
      expect(rede.enviados, isEmpty);
      expect(s.mensagensDe(chaveUsuario(0xE5)).single.estado, Estado.erro);
      final bia = await ParDeChaves.gerar();
      await s.adicionarPorCodigo(bia.codigo('Bia'));
      await s.enviarTexto(chaveUsuario(bia.id), 'cifrada');
      expect(rede.enviados.single.$2, 'cifrada');
      expect(s.mensagensDe(chaveUsuario(bia.id)).single.cifrada, isTrue);
    });

    test('apagar conversa remove contato e mensagens', () async {
      final (s, rede, _) = await criar();
      rede.chegar(0xAA, 'oi');
      await s.apagarConversa(chaveUsuario(0xAA));
      expect(s.conversas, isEmpty);
      expect(s.dados.mensagens, isEmpty);
    });
  });

  group('telas', () {
    testWidgets('início vazio, conversa, envio e marcas de entrega', (t) async {
      final rede = RedeFalsa()..ligado = true;
      final s = Servico(rede, ArmazenamentoMemoria(), identidade: Identidade(null));
      await t.runAsync(() => s.iniciar(conectarSozinho: false));
      await t.pumpWidget(MaterialApp(theme: tema(Brightness.light), darkTheme: tema(Brightness.dark), home: TelaInicio(s)));
      await t.pump();
      expect(find.text('Nenhuma conversa ainda'), findsOneWidget);
      expect(find.textContaining('Ligado ao nó RL-TESTE'), findsOneWidget);

      await t.runAsync(() => s.adicionarPorId(0xE5, 'Estação do sítio'));
      rede.chegar(0xE5, 'T=23.5;U=61.0');
      await t.pump();
      expect(find.text('Estação do sítio'), findsOneWidget);
      expect(find.text('T=23.5;U=61.0'), findsOneWidget);
      expect(find.text('1'), findsOneWidget); // não lida

      await t.tap(find.text('Estação do sítio'));
      await t.pumpAndSettle();
      expect(find.textContaining('Sem criptografia'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'led on');
      await t.runAsync(() async {
        await t.tap(find.byIcon(Icons.send_rounded));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await t.pump();
      expect(find.text('led on'), findsOneWidget);
      expect(rede.enviados.single.$2, 'led on');
      expect(find.byIcon(Icons.schedule_send_rounded), findsOneWidget);
      rede.aceitar(rede.enviados.single.$4);
      await t.pump();
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      rede.entregar(rede.enviados.single.$4);
      await t.pump();
      expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);

      // Sem nó: a faixa aparece na conversa e a mensagem fica com o relógio.
      rede.cair();
      await t.pump();
      expect(find.textContaining('Sem nó ao alcance'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'depois');
      await t.runAsync(() async {
        await t.tap(find.byIcon(Icons.send_rounded));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await t.pump();
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.textContaining('1 na fila'), findsOneWidget);
    });

    testWidgets('mensagem ilegível e código de contato recebido', (t) async {
      final rede = RedeFalsa()..ligado = true;
      final s = Servico(rede, ArmazenamentoMemoria(), identidade: Identidade(null));
      late ParDeChaves bia;
      await t.runAsync(() async {
        await s.iniciar(conectarSozinho: false);
        bia = await ParDeChaves.gerar();
      });
      rede.chegar(bia.id, '', cifrada: true, ilegivel: true);
      rede.chegar(bia.id, bia.codigo('Bia'));
      await t.pumpWidget(MaterialApp(theme: tema(Brightness.light), darkTheme: tema(Brightness.dark), home: TelaInicio(s)));
      await t.pump();
      await t.tap(find.text('ID ${hex8(bia.id)}'));
      await t.pumpAndSettle();
      expect(find.textContaining('Mensagem cifrada.'), findsOneWidget);
      expect(find.text('Código de contato de Bia'), findsOneWidget);
      await t.runAsync(() async {
        await t.tap(find.text('SALVAR CHAVE E CIFRAR A CONVERSA'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await t.pumpAndSettle();
      expect(s.dados.contatos[bia.id]!.cifrado, isTrue);
      expect(find.text('Cifrada de ponta a ponta'), findsOneWidget);
    });

    testWidgets('perfil mostra o QR e o código', (t) async {
      t.view.physicalSize = const Size(1080, 2600);
      addTearDown(t.view.resetPhysicalSize);
      final rede = RedeFalsa();
      final s = Servico(rede, ArmazenamentoMemoria(), identidade: Identidade(null));
      await t.runAsync(() => s.iniciar(conectarSozinho: false));
      await t.pumpWidget(MaterialApp(theme: tema(Brightness.light), darkTheme: tema(Brightness.dark), home: TelaInicio(s)));
      await t.pump();
      expect(find.textContaining('Sem nó ao alcance'), findsOneWidget);
      await t.tap(find.byIcon(Icons.account_circle_outlined));
      await t.pumpAndSettle();
      expect(find.text(s.meuCodigo), findsOneWidget);
      expect(find.textContaining(hex8(s.meuId)), findsWidgets);
      await t.enterText(find.byType(TextField).first, 'Paulo');
      await t.pump();
      expect(s.dados.meuNome, 'Paulo');
      expect(s.meuCodigo, endsWith(':Paulo'));
    });
  });

  test('datas da lista de conversas', () {
    final agora = DateTime(2026, 11, 14, 15, 30);
    expect(quandoCurto(DateTime(2026, 11, 14, 9, 5), agora: agora), '09:05');
    expect(quandoCurto(DateTime(2026, 11, 13, 23, 59), agora: agora), 'Ontem');
    expect(quandoCurto(DateTime(2026, 11, 2, 8), agora: agora), '02/11');
    expect(dia(DateTime(2025, 12, 31), agora: agora), '31/12/2025');
  });
}
