// A interface abre, mostra posts e navega entre as telas, com tudo falso.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora_v2/feed/modelo.dart';
import 'package:rede_lora_v2/feed/telas/feed.dart';
import 'package:rede_lora_v2/feed/tema.dart';

import 'feed_test.dart' show criar;

void main() {
  testWidgets('abre o feed, mostra posts em ordem, e abre compor, menu e perfil', (t) async {
    final a = (await t.runAsync(criar))!;
    await t.pumpWidget(MaterialApp(theme: tema(Brightness.light), darkTheme: tema(Brightness.dark), home: TelaFeed(a.s)));
    expect(find.text('Para você'), findsOneWidget);
    expect(find.text('Nada por aqui ainda'), findsOneWidget);

    final agora = DateTime.now().millisecondsSinceEpoch;
    a.rede.chegarTexto(0xBB, 'Bia Souza', 'primeiro post', numero: agora - 120000);
    a.rede.chegarTexto(0xCC, 'Caio', 'olá @bia_souza', numero: agora - 5000);
    await t.pump();
    expect(find.text('Bia Souza'), findsOneWidget);
    expect(find.text('@bia_00bb'), findsOneWidget);
    expect(find.textContaining('· 2 min'), findsOneWidget);
    expect(find.textContaining('· agora'), findsOneWidget);
    // O mais novo (Caio) aparece acima do mais antigo (Bia).
    expect(t.getTopLeft(find.text('Caio')).dy, lessThan(t.getTopLeft(find.text('Bia Souza')).dy));

    // Compor.
    await t.tap(find.byTooltip('Novo post'));
    await t.pumpAndSettle();
    expect(find.text('O que está acontecendo?'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pumpAndSettle();

    // Menu lateral → perfil.
    await t.tap(find.descendant(of: find.byType(AppBar), matching: find.byType(CircleAvatar)));
    await t.pumpAndSettle();
    expect(find.text('Configurações'), findsOneWidget);
    await t.tap(find.text('Perfil'));
    await t.pumpAndSettle();
    expect(find.text('Trocar foto'), findsOneWidget);
  });

  testWidgets('o ícone de comentário abre a tela de comentários, com contador e resposta', (t) async {
    final a = (await t.runAsync(criar))!;
    await t.pumpWidget(MaterialApp(theme: tema(Brightness.light), home: TelaFeed(a.s)));
    final agora = DateTime.now().millisecondsSinceEpoch;
    a.rede.chegarTexto(0xBB, 'Bia Souza', 'oi', numero: agora - 60000);
    await t.pump();
    final ref = a.s.feed.single.ref;
    a.rede.chegarEvento(0xCC, codificarComentario('Caio', ref, 'bem-vinda!', agora - 30000));
    await t.pump();
    // O número aparece ao lado do ícone.
    expect(find.text('1'), findsOneWidget);
    await t.tap(find.byIcon(Icons.mode_comment_outlined));
    await t.pumpAndSettle();
    expect(find.text('bem-vinda!'), findsOneWidget);
    // Responder ao comentário coloca a @menção na caixa de texto.
    await t.tap(find.text('Responder'));
    await t.pump();
    expect(find.widgetWithText(TextField, '@caio_00cc '), findsOneWidget);
    await t.enterText(find.byType(TextField), '@caio_00cc valeu');
    await t.pump();
    await t.tap(find.text('Postar'));
    await t.pumpAndSettle();
    expect(find.text('@caio_00cc valeu'), findsOneWidget);
    expect(a.s.numComentarios(ref), 2);
  });
}
