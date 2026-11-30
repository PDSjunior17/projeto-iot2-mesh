import 'dart:math';

import 'package:agentes_rede_lora/diretor.dart';
import 'package:agentes_rede_lora/feed.dart';
import 'package:agentes_rede_lora/llm.dart';
import 'package:agentes_rede_lora/personas.dart';
import 'package:agentes_rede_lora/rede_mqtt.dart';
import 'package:test/test.dart';

final t0 = DateTime(2026, 11, 19, 12, 0, 0);
Linha pessoa(String texto, DateTime q) => Linha(autor: 0xBB, nome: 'Paulo', texto: texto, quando: q, humano: true);
Linha agente(Persona p, String texto, DateTime q) => Linha(autor: p.id, nome: p.nome, texto: texto, quando: q, humano: false);

void main() {
  testesHttp();
  group('formato', () {
    test('post ida e volta', () {
      final (n, t, h) = lerPost(codificarPost('Marina Costa', 'olá, café?', 1795092755123));
      expect((n, t, h), ('Marina Costa', 'olá, café?', 1795092755123));
      expect(lerPost('Ana\u001Folá'), ('Ana', 'olá', null)); // formato antigo
    });
    test('pacotes de texto são lidos pelo decodificador igual ao app', () {
      final d = Decodificador();
      PostRecebido? r;
      for (final p in pacotesDeTexto(77, personas.first.id, 'Marina Costa', 'bom dia, ' * 25, 1795092755123)) {
        r = d.tratar(p) ?? r;
      }
      expect(r!.autor, personas.first.id);
      expect(r.nome, 'Marina Costa');
      expect(r.texto, startsWith('bom dia,'));
      expect(r.numero, 1795092755123);
    });
    test('relógio lógico: nunca repete nem volta; depois de ver um número maior, o próximo é maior ainda', () {
      final r = RelogioLogico();
      final a = r.proximo();
      expect(r.proximo(), greaterThan(a));
      r.ver(a + 600000);
      expect(r.proximo(), greaterThan(a + 600000));
    });
    test('avatar: nome do aviso e @usuário iguais ao do aplicativo', () {
      expect(ehNomeDeAvatar(nomeDeAvatar(1795092755123)), isTrue);
      expect(ehNomeDeAvatar(nomeDeMidia(1795092755123, 'jpg')), isFalse);
      expect(arroba('Marina Costa', 0xA6E00001), '@marina_0001');
      expect(arroba('Profa. Helena', 0xA6E00003), '@profa_0003');
    });
    test('o JSON do modelo é lido mesmo com cercas', () {
      expect(extrairJson('```json\n{"texto":"oi","midia":null}\n```'), {'texto': 'oi', 'midia': null});
      expect(extrairJson('sem json'), isNull);
    });
    test('fala: texto, mídia válida, silêncio', () {
      final ids = {'cafe'};
      expect(lerFala('{"texto":" oi ","midia":"cafe"}', ids)!.midia, 'cafe');
      expect(lerFala('{"texto":"oi","midia":"inventada"}', ids)!.midia, isNull);
      expect(lerFala('{"texto":null}', ids), isNull);
      expect(lerFala('{"texto":"  "}', ids), isNull);
    });
  });

  group('diretor', () {
    test('responde a uma pessoa depois de alguns segundos, e só uma vez no começo', () {
      final h = Historico();
      final d = Diretor(historico: h, aleatorio: Random(1));
      h.adicionar('a', pessoa('Alguém aí?', t0));
      expect(d.decidir(t0.add(const Duration(seconds: 2))), isNull);
      final dec = d.decidir(t0.add(const Duration(seconds: 15)))!;
      expect(dec.modo, Modo.pessoa);
      expect(dec.alvo!.texto, 'Alguém aí?');
      d.feito(dec, t0.add(const Duration(seconds: 15)), falou: true);
      expect(d.decidir(t0.add(const Duration(seconds: 16))), isNull); // intervalo mínimo
    });

    test('conversa entre agentes esfria depois de alguns turnos', () {
      final h = Historico();
      final d = Diretor(historico: h, aleatorio: Random(3), maxTurnosEntreAgentes: 3, intervaloMedio: const Duration(hours: 5));
      var agora = t0;
      var falas = 0;
      h.adicionar('p0', pessoa('Boa tarde', agora));
      for (var i = 0; i < 400; i++) {
        agora = agora.add(const Duration(seconds: 5));
        final dec = d.decidir(agora);
        if (dec == null) continue;
        d.feito(dec, agora, falou: true);
        h.adicionar('f$i', agente(dec.persona, 'fala $i', agora));
        falas++;
      }
      expect(falas, inInclusiveRange(1, 6)); // responde à pessoa e só alguns turnos a mais
    });

    test('depois de um silêncio alguém puxa assunto', () {
      final h = Historico();
      final d = Diretor(historico: h, aleatorio: Random(5));
      expect(d.decidir(t0), isNull);
      final dec = d.decidir(t0.add(const Duration(minutes: 3)));
      expect(dec!.modo, Modo.espontaneo);
    });

    test('espera a mídia de uma pessoa ser baixada', () {
      final h = Historico();
      final d = Diretor(historico: h, aleatorio: Random(1));
      final l = pessoa('olha isso', t0)..aguardandoMidia = true;
      h.adicionar('a', l);
      expect(d.decidir(t0.add(const Duration(seconds: 20))), isNull);
      l.aguardandoMidia = false;
      expect(d.decidir(t0.add(const Duration(seconds: 25))), isNull); // o prazo de resposta começa quando a mídia chega
      expect(d.decidir(t0.add(const Duration(seconds: 45))), isNotNull);
    });

    test('mídia só de vez em quando', () {
      final d = Diretor(historico: Historico(), aleatorio: Random(2));
      var sim = 0;
      for (var i = 0; i < 1000; i++) {
        if (d.permitirMidia()) {
          sim++;
          d.feito(Decisao(personas.first, Modo.espontaneo, null), t0, falou: true, comMidia: true);
        } else {
          d.feito(Decisao(personas.first, Modo.espontaneo, null), t0, falou: true);
        }
      }
      expect(sim, inInclusiveRange(50, 200));
    });
  });
}

void testesHttp() {
  group('serviços de IA', () {
    test('lê a resposta no formato da OpenAI', () {
      expect(lerRespostaChat('{"choices":[{"message":{"content":"{\\"texto\\":\\"oi\\"}"}}]}'), '{"texto":"oi"}');
      expect(lerRespostaChat('lixo'), isNull);
      expect(lerRespostaChat('{"choices":[]}'), isNull);
    });
    test('prompt: imagem anexada não manda usar a ferramenta Read', () {
      final p = montarPrompt(personas.first, 'x', [], imagem: '/tmp/a.jpg', imagemAnexada: true);
      expect(p, contains('anexada'));
      expect(p, isNot(contains('Read')));
    });
  });
}
