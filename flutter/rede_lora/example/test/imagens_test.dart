// Gera as imagens das telas usadas na documentação (docs/imagens):
//   flutter test test/imagens_test.dart --update-goldens
// Sem --update-goldens, confere que as telas continuam iguais às imagens.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora/rede_lora.dart';
import 'package:rede_lora_exemplo/modelo.dart';
import 'package:rede_lora_exemplo/servico.dart';
import 'package:rede_lora_exemplo/telas/conversa.dart';
import 'package:rede_lora_exemplo/telas/inicio.dart';
import 'package:rede_lora_exemplo/telas/novo.dart';
import 'package:rede_lora_exemplo/telas/perfil.dart';
import 'package:rede_lora_exemplo/tema.dart';

import 'app_test.dart' show RedeFalsa;

const _pastaFontes = String.fromEnvironment('FONTES', defaultValue: '/home/paulo/.flutter/bin/cache/artifacts/material_fonts');

Future<void> carregarFontes() async {
  Future<ByteData> ler(String nome) async => ByteData.sublistView(await File('$_pastaFontes/$nome').readAsBytes());
  final roboto = FontLoader('Roboto')
    ..addFont(ler('Roboto-Regular.ttf'))
    ..addFont(ler('Roboto-Medium.ttf'))
    ..addFont(ler('Roboto-Bold.ttf'));
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(ler('MaterialIcons-Regular.otf'))).load();
}

void main() {
  final temFontes = File('$_pastaFontes/Roboto-Regular.ttf').existsSync();
  final chaveBia = List.generate(32, (i) => (i * 7 + 3) & 0xFF);
  late Servico s;
  late RedeFalsa rede;
  late int idBia, idGrupo;

  Future<void> preparar(WidgetTester t, {bool ligado = true}) async {
    t.view.physicalSize = const Size(1080, 2160);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch; // como num celular
    await t.runAsync(() async {
      await carregarFontes();
      rede = RedeFalsa()..ligado = ligado;
      final arm = ArmazenamentoMemoria()
        ..texto = '{"meuNome": "Paulo", "chavePrivada": "${paraHex(List.generate(32, (i) => i + 1))}", "ultimoNo": "RL-AEA4"}';
      s = Servico(rede, arm);
      await s.iniciar(conectarSozinho: false);
      final bia = await ParDeChaves.daPrivada(chaveBia);
      idBia = bia.id;
      await s.adicionarPorCodigo(bia.codigo('Bia Andrade'));
      await s.adicionarPorId(0xE5, 'Estação do sítio');
      idGrupo = (await s.entrarEmGrupoPrivado('Família', 'senha'))!.id;
      await s.entrarEmGrupoPublico(0x47, 'Vizinhos da rua');
    });
    final base = DateTime.now().subtract(const Duration(minutes: 50));
    void msg(String conversa, bool minha, int rem, String texto, int min, {Estado e = Estado.entregue, bool cif = false, bool ileg = false, String? arq}) =>
        s.dados.mensagens.add(Mensagem(
            conversa: conversa, minha: minha, remetente: rem, texto: texto, quando: base.add(Duration(minutes: min)),
            msgId: s.dados.mensagens.length + 1, estado: e, cifrada: cif, ilegivel: ileg, arquivo: arq, nomeArquivo: arq == null ? null : texto));
    final b = chaveUsuario(idBia), g = chaveGrupo(idGrupo), est = chaveUsuario(0xE5);
    msg(est, false, 0xE5, 'T=23.5;U=61.0', 1);
    msg(est, true, s.meuId, 'led on', 3);
    msg(est, false, 0xE5, 'ok led on', 4);
    msg(g, false, idBia, 'Alguém vai ao sítio no sábado?', 6, cif: true);
    msg(g, true, s.meuId, 'Eu vou cedo.', 8, e: Estado.aceita, cif: true);
    msg(chaveGrupo(0x47), false, 0x31, 'Faltou luz aí também?', 10);
    msg(b, false, idBia, 'Oi Paulo! Chegou bem na fazenda?', 20, cif: true);
    msg(b, true, s.meuId, 'Cheguei sim. Aqui não tem sinal de celular, só a rede LoRa.', 22, cif: true);
    msg(b, false, idBia, 'Que bom que funciona! Manda uma foto do açude quando der.', 25, cif: true);
    msg(b, true, s.meuId, 'acude.jpg', 30, cif: true, arq: '01');
    msg(b, true, s.meuId, 'Mandei. Vai pelo servidor de arquivos quando eu passar pelo Wi-Fi da sede.', 31, e: Estado.aceita, cif: true);
    msg(b, true, s.meuId, 'Volto no domingo.', 45, e: ligado ? Estado.enviada : Estado.fila, cif: true);
    s.dados.lidasAte[b] = 6;
    s.dados.lidasAte[est] = 3;
    s.dados.lidasAte[g] = 1;
    s.dados.lidasAte[chaveGrupo(0x47)] = 0;
  }

  Widget app(Widget tela, {Brightness brilho = Brightness.light}) =>
      MaterialApp(debugShowCheckedModeBanner: false, theme: tema(brilho), home: tela);

  testWidgets('conversas', (t) async {
    await preparar(t);
    await t.pumpWidget(app(TelaInicio(s)));
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../../../docs/imagens/app_conversas.png'));
  }, skip: !temFontes);

  testWidgets('conversa', (t) async {
    await preparar(t);
    await t.pumpWidget(app(TelaConversa(s, chaveUsuario(idBia))));
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../../../docs/imagens/app_conversa.png'));
  }, skip: !temFontes);

  testWidgets('conversa sem nó, tema escuro', (t) async {
    await preparar(t, ligado: false);
    await t.pumpWidget(app(TelaConversa(s, chaveUsuario(idBia)), brilho: Brightness.dark));
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../../../docs/imagens/app_conversa_escuro.png'));
  }, skip: !temFontes);

  testWidgets('grupo', (t) async {
    await preparar(t);
    await t.pumpWidget(app(TelaConversa(s, chaveGrupo(idGrupo))));
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../../../docs/imagens/app_grupo.png'));
  }, skip: !temFontes);

  testWidgets('perfil', (t) async {
    await preparar(t);
    await t.pumpWidget(app(TelaPerfil(s)));
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../../../docs/imagens/app_perfil.png'));
  }, skip: !temFontes);

  testWidgets('novo contato', (t) async {
    await preparar(t);
    await t.pumpWidget(app(TelaNovoContato(s)));
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../../../docs/imagens/app_novo_contato.png'));
  }, skip: !temFontes);
}
