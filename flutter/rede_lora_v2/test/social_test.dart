// Comentários, curtidas, legenda junto da mídia e moderação assinada.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora_v2/feed/modelo.dart';
import 'package:rede_lora_v2/feed/moderacao.dart';

import 'feed_test.dart' show criar, esperar, referencia;

/// Semente de teste e a chave pública dela (o app embutido só aceita a chave real do moderador).
final _semente = List<int>.generate(32, (i) => i + 1);

void main() {
  final agora = DateTime.now().millisecondsSinceEpoch;

  group('formato dos eventos', () {
    test('comentário, curtida e comando ida e volta', () {
      final ref = refDe(0xAB, agora);
      final c = lerEvento(codificarComentario('Ana', ref, 'oi 🌎', agora + 1))!;
      expect((c.tipo, c.ref, c.texto, c.hlc), (TipoEvento.comentario, ref, 'oi 🌎', agora + 1));
      expect(lerEvento(codificarCurtida('Ana', ref, true, agora))!.tipo, TipoEvento.curtir);
      expect(lerEvento(codificarCurtida('Ana', ref, false, agora))!.tipo, TipoEvento.descurtir);
      final m = lerEvento(codificarModeracao('p', ref, 'abc', agora))!;
      expect((m.tipo, m.letra, m.ref, m.assinatura), (TipoEvento.moderacao, 'p', ref, 'abc'));
    });
    test('evento mal formado é descartado', () {
      expect(lerEvento('Ana\u001F${hlcParaTexto(agora)}\u001F\u001Ecnao-e-ref\u001Eoi'), isNull);
      expect(lerEvento('Ana\u001F${hlcParaTexto(agora)}\u001F\u001Ez'), isNull);
    });
  });

  group('moderação assinada', () {
    test('assina, confere e rejeita alvo, tipo ou assinatura trocados', () async {
      final pub = await publicaDaSemente(_semente);
      final alvo = refDe(0xAB, agora);
      final ass = await assinarComando(Sancao.apagarPost, alvo, agora, _semente);
      expect(await comandoValido('p', alvo, agora, ass, publica: pub), isTrue);
      expect(await comandoValido('c', alvo, agora, ass, publica: pub), isFalse); // outro tipo
      expect(await comandoValido('p', refDe(0xAC, agora), agora, ass, publica: pub), isFalse); // outro alvo
      expect(await comandoValido('p', alvo, agora + 1, ass, publica: pub), isFalse); // outro número
      expect(await comandoValido('p', alvo, agora, 'AAAA', publica: pub), isFalse);
      // Com a chave embutida (a real), a assinatura de teste não vale.
      expect(await comandoValido('p', alvo, agora, ass), isFalse);
    });
  });

  group('no serviço', () {
    test('legenda e mídia viram um post só, em qualquer ordem de chegada', () async {
      final a = await criar();
      final h = agora - 5000;
      a.rede.chegarEvento(0xBB, codificarLegenda('Bia', 'minha legenda', h));
      a.rede.chegarArquivo(0xBB, referencia(1, nome: nomeDeMidia(h + 1, 'jpg')));
      a.rede.chegarArquivo(0xCC, referencia(2, nome: nomeDeMidia(h + 11, 'jpg')));
      a.rede.chegarEvento(0xCC, codificarLegenda('Caio', 'legenda atrasada', h + 10));
      await esperar();
      final posts = a.s.feed;
      expect(posts.length, 2);
      expect(posts.firstWhere((p) => p.autor == 0xBB).texto, 'minha legenda');
      expect(posts.firstWhere((p) => p.autor == 0xCC).texto, 'legenda atrasada');
    });

    test('publicar com foto manda legenda marcada e mídia, e cria um post só', () async {
      final a = await criar();
      final foto = File('${a.pasta.path}/o.jpg')..writeAsBytesSync(List.filled(50, 3));
      await a.s.publicar('olha', anexo: foto.path);
      expect(a.s.feed.length, 1);
      final leg = lerEvento(a.rede.enviados[0].$2)!;
      expect(leg.tipo, TipoEvento.legenda);
      expect(leg.hlc, a.s.feed.single.hlc - 1);
    });

    test('comentários: contam, ficam em ordem e vão pelo grupo', () async {
      final a = await criar();
      a.rede.chegarTexto(0xBB, 'Bia', 'post', numero: agora - 9000);
      final p = a.s.feed.single;
      a.rede.chegarEvento(0xCC, codificarComentario('Caio', p.ref, 'segundo', agora - 2000), msgId: 501);
      a.rede.chegarEvento(0xCC, codificarComentario('Caio', p.ref, 'primeiro', agora - 4000), msgId: 502);
      await a.s.comentar(p, '@caio_00cc oi');
      expect(a.s.numComentarios(p.ref), 3);
      expect([for (final c in a.s.comentariosDe(p.ref)) c.texto], ['primeiro', 'segundo', '@caio_00cc oi']);
      final env = lerEvento(a.rede.enviados.last.$2)!;
      expect((env.tipo, env.ref, env.texto), (TipoEvento.comentario, p.ref, '@caio_00cc oi'));
      // Comentário repetido (mesma pessoa, mesmo número) não duplica.
      a.rede.chegarEvento(0xCC, codificarComentario('Caio', p.ref, 'segundo', agora - 2000), msgId: 503);
      expect(a.s.numComentarios(p.ref), 3);
    });

    test('comentário feito sem nó espera na fila e sai quando conecta', () async {
      final a = await criar(ligado: false);
      a.rede.chegarTexto(0xBB, 'Bia', 'post', numero: agora - 9000);
      await a.s.comentar(a.s.feed.single, 'oi');
      expect(a.rede.enviados, isEmpty);
      await a.rede.conectar();
      await esperar();
      expect(a.rede.enviados.length, 1);
    });

    test('curtir, desfazer e contar; o aviso mais novo de cada pessoa vale', () async {
      final a = await criar();
      a.rede.chegarTexto(0xBB, 'Bia', 'post', numero: agora - 9000);
      final p = a.s.feed.single;
      await a.s.alternarCurtida(p);
      expect((a.s.curtiu(p.ref), a.s.numCurtidas(p.ref)), (true, 1));
      a.rede.chegarEvento(0xCC, codificarCurtida('Caio', p.ref, true, agora - 3000));
      expect(a.s.numCurtidas(p.ref), 2);
      // O "descurtir" chega antes do "curtir" mais antigo: continua descurtido.
      a.rede.chegarEvento(0xCC, codificarCurtida('Caio', p.ref, false, agora - 1000));
      a.rede.chegarEvento(0xCC, codificarCurtida('Caio', p.ref, true, agora - 2000));
      expect(a.s.numCurtidas(p.ref), 1);
      await a.s.alternarCurtida(p);
      expect((a.s.curtiu(p.ref), a.s.numCurtidas(p.ref)), (false, 0));
      expect(lerEvento(a.rede.enviados.last.$2)!.tipo, TipoEvento.descurtir);
    });

    test('moderação: comando falsificado é ignorado', () async {
      final a = await criar();
      a.rede.chegarTexto(0xBB, 'Bia', 'post', numero: agora - 9000);
      final p = a.s.feed.single;
      a.rede.chegarEvento(0xDD, codificarModeracao('p', p.ref, base64Url.encode(List.filled(64, 1)).replaceAll('=', ''), agora));
      a.rede.chegarEvento(0xDD, codificarModeracao('b', hex8(0xBB), 'xx', agora));
      await esperar();
      expect(a.s.feed.length, 1);
      expect(a.s.dados.bloqueado(0xBB), isFalse);
    });

    test('moderação de ponta a ponta: o moderador apaga post e comentário e bloqueia; os outros aplicam', () async {
      final pub = await publicaDaSemente(_semente);
      final mod = await criar(chaveModerador: pub);
      final seg = _semente.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
      expect(await mod.s.definirModerador(seg), isTrue);
      final leitor = await criar(chaveModerador: pub);

      leitor.rede.chegarTexto(0xBB, 'Bia', 'ofensivo', numero: agora - 9000);
      leitor.rede.chegarTexto(0xCC, 'Caio', 'bom dia', numero: agora - 8000);
      final ruim = leitor.s.feed.firstWhere((p) => p.autor == 0xBB);
      leitor.rede.chegarEvento(0xCC, codificarComentario('Caio', ruim.ref, 'spam', agora - 7000));
      leitor.rede.chegarEvento(0xCC, codificarComentario('Caio', ruim.ref, 'outro', agora - 6000));
      final spam = leitor.s.comentariosDe(ruim.ref).first;
      expect(leitor.s.feed.length, 2);

      // O moderador não precisa ter o post para emitir; o comando sai assinado pelo grupo.
      await mod.s.moderar(Sancao.apagarComentario, spam.chave);
      await mod.s.moderar(Sancao.apagarPost, ruim.ref);
      await mod.s.moderar(Sancao.bloquear, hex8(0xCC));
      final enviados = [for (final e in mod.rede.enviados) e.$2];
      expect(enviados.length, 3);
      for (final texto in enviados) {
        leitor.rede.chegarEvento(0x99, texto); // quem retransmite não importa; vale a assinatura
        await esperar();
      }
      expect(leitor.s.feed, isEmpty); // post apagado e Caio bloqueado
      expect(leitor.s.dados.apagados, containsAll([ruim.ref, spam.chave]));
      expect(leitor.s.dados.bloqueado(0xCC), isTrue);
      // Depois de bloqueado, o que Caio mandar não entra; e um post apagado não volta se chegar de novo.
      leitor.rede.chegarTexto(0xCC, 'Caio', 'de novo', numero: agora);
      leitor.rede.chegarTexto(0xBB, 'Bia', 'ofensivo', numero: agora - 9000, msgId: 777);
      await esperar();
      expect(leitor.s.feed, isEmpty);
      // O comando mais novo vence: liberar o Caio.
      await mod.s.moderar(Sancao.liberar, hex8(0xCC));
      leitor.rede.chegarEvento(0x99, mod.rede.enviados.last.$2);
      await esperar();
      expect(leitor.s.dados.bloqueado(0xCC), isFalse);
      // Repetir um comando velho (replay) não desfaz o liberar.
      leitor.rede.chegarEvento(0x99, enviados[2]);
      await esperar();
      expect(leitor.s.dados.bloqueado(0xCC), isFalse);
      // O moderador também reenvia os comandos quando quiser.
      await mod.s.reenviarSancoes();
      expect(mod.rede.enviados.length, greaterThan(4));
    });

    test('moderação: só a chave real do moderador vira moderador', () async {
      final a = await criar();
      expect(await a.s.definirModerador('00' * 32), isFalse);
      expect(await a.s.definirModerador('xyz'), isFalse);
      expect(a.s.ehModerador, isFalse);
      expect(() => a.s.moderar(Sancao.apagarPost, refDe(1, agora)), throwsStateError);
    });
  });
}
