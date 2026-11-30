// A interface abre, mostra posts e navega entre as telas, com tudo falso.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora_feed/main.dart';

import 'feed_test.dart' show criar;

void main() {
  testWidgets('abre o feed, mostra posts em ordem, e abre compor, menu e perfil', (t) async {
    final a = (await t.runAsync(criar))!;
    await t.pumpWidget(Aplicativo(a.s));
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

  testWidgets('responder abre o compositor já com a @menção', (t) async {
    final a = (await t.runAsync(criar))!;
    await t.pumpWidget(Aplicativo(a.s));
    a.rede.chegarTexto(0xBB, 'Bia Souza', 'oi');
    await t.pump();
    await t.tap(find.byIcon(Icons.mode_comment_outlined));
    await t.pumpAndSettle();
    expect(find.text('@bia_00bb '), findsOneWidget);
  });
}
