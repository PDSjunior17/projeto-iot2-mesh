import 'dart:convert';
import 'dart:typed_data';

import 'package:receptor_rede_lora/leitura.dart';
import 'package:receptor_rede_lora/nucleo.dart';
import 'package:receptor_rede_lora/rede/compressao.dart';
import 'package:receptor_rede_lora/rede/cripto.dart';
import 'package:receptor_rede_lora/rede/fragmentacao.dart';
import 'package:receptor_rede_lora/rede/protocolo.dart';
import 'package:test/test.dart';

const receptor = 0xC0, estacao = 0xE5, outroNo = 0x51000001;

class BancoFalso implements Banco {
  final leituras = <(String, String, Leitura)>[];
  final mensagens = <(String, String, String, bool)>[];
  final atualizacoes = <(String, Map<String, Object?>)>[];
  final fila = <Comando>[];
  bool falhar = false;

  @override
  Future<void> gravarLeitura(String estacao, String msgId, Leitura leitura,
      {required bool cifrada, required DateTime recebidoEm}) async {
    if (falhar) throw StateError('Firestore fora do ar');
    leituras.add((estacao, msgId, leitura));
  }

  @override
  Future<void> gravarMensagem(String estacao, String msgId, String texto,
      {required bool cifrada, required bool ilegivel, required DateTime recebidoEm}) async {
    if (falhar) throw StateError('Firestore fora do ar');
    mensagens.add((estacao, msgId, texto, ilegivel));
  }

  @override
  Future<List<Comando>> comandos(List<String> estados) async => fila.where((c) => estados.contains(c.estado)).toList();

  @override
  Future<void> atualizarComando(String id, Map<String, Object?> campos) async {
    if (falhar) throw StateError('Firestore fora do ar');
    atualizacoes.add((id, campos));
  }
}

void main() {
  late BancoFalso banco;
  late List<Uint8List> publicados;
  late DateTime agora;
  late Nucleo nucleo;

  Nucleo criar({int id = receptor, ParDeChaves? identidade, Map<int, Uint8List>? contatos, bool exigir = false}) =>
      Nucleo(
        idReceptor: id,
        banco: banco,
        publicar: publicados.add,
        identidade: identidade,
        contatos: contatos,
        exigirCriptografia: exigir,
        log: (_) {},
        relogio: () => agora,
      );

  setUp(() {
    banco = BancoFalso();
    publicados = [];
    agora = DateTime.utc(2026, 12, 7, 12);
    nucleo = criar();
  });

  /// Pacotes que a estação mandaria (já com o prefixo de um nó de internet).
  List<Uint8List> daEstacao(String texto, {int msgId = 0x1234, int destino = receptor, int flags = 0, List<int>? carga}) =>
      fragmentar(Envelope(msgId: msgId, destino: destino, remetente: estacao, flags: flags),
              Uint8List.fromList(carga ?? utf8.encode(texto)))
          .map((p) => quadro(outroNo, p))
          .toList();

  List<Pacote> pacotes() => publicados.map((p) => Pacote.decodificar(p)!).toList();
  List<int> acks() => [for (final p in pacotes()) if (p.idi == Idi.ack) p.msgId];

  test('leitura: grava em leituras e só então confirma', () async {
    for (final q in daEstacao('T=23.5;U=61.0;bat=87')) {
      await nucleo.receberQuadro(q);
    }
    expect(banco.leituras, hasLength(1));
    final (est, msg, l) = banco.leituras.single;
    expect(est, '000000E5');
    expect(msg, '00001234');
    expect(l.valores, {'T': 23.5, 'U': 61.0, 'bat': 87});
    expect(acks(), [0x1234]);
  });

  test('texto comum vai para mensagens', () async {
    for (final q in daEstacao('ok led on')) {
      await nucleo.receberQuadro(q);
    }
    expect(banco.mensagens.single.$3, 'ok led on');
    expect(acks(), [0x1234]);
  });

  test('Firestore falhou: não confirma; na repetição grava e confirma', () async {
    banco.falhar = true;
    await nucleo.receberQuadro(daEstacao('T=1').single);
    expect(acks(), isEmpty);
    banco.falhar = false;
    await nucleo.receberQuadro(daEstacao('T=1').single);
    expect(banco.leituras, hasLength(1));
    expect(acks(), [0x1234]);
  });

  test('repetida: confirma de novo sem gravar de novo', () async {
    await nucleo.receberQuadro(daEstacao('T=1').single);
    await nucleo.receberQuadro(daEstacao('T=1').single);
    expect(banco.leituras, hasLength(1));
    expect(acks(), [0x1234, 0x1234]);
  });

  test('para outro destino, para grupo ou publicado por nós: ignora sem confirmar', () async {
    await nucleo.receberQuadro(daEstacao('T=1', destino: 0xAA).single);
    await nucleo.receberQuadro(daEstacao('T=1', flags: Flags.grupo).single);
    final proprio = fragmentar(Envelope(msgId: 9, destino: receptor, remetente: estacao), Uint8List.fromList([65]));
    await nucleo.receberQuadro(quadro(receptor, proprio.single));
    expect(banco.leituras, isEmpty);
    expect(publicados, isEmpty);
  });

  test('mensagem em blocos, fora de ordem e comprimida', () async {
    final longa = List.generate(60, (i) => 'v$i=$i').join(';'); // mais de 114 bytes
    var carga = utf8.encode(longa);
    final comp = comprimir(carga);
    final usarComp = comp.length < carga.length;
    final quadros = daEstacao(longa,
        msgId: 0xBEEF, flags: usarComp ? Flags.comprimido : 0, carga: usarComp ? comp : carga);
    if (quadros.length > 1) {
      // blocos antes do cabeçalho, de trás para frente
      for (final q in quadros.sublist(1).reversed) {
        await nucleo.receberQuadro(q);
      }
      expect(banco.leituras, isEmpty);
      await nucleo.receberQuadro(quadros.first);
    } else {
      await nucleo.receberQuadro(quadros.single);
    }
    expect(banco.leituras.single.$3.valores, hasLength(60));
    expect(acks(), [0xBEEF]);
  });

  test('blocos sem compressão (texto aleatório não comprime)', () async {
    final texto = List.generate(300, (i) => String.fromCharCode(33 + (i * 7919) % 90)).join();
    final quadros = daEstacao(texto, msgId: 0x77);
    expect(quadros.length, greaterThan(2));
    for (final q in quadros) {
      await nucleo.receberQuadro(q);
    }
    expect(banco.mensagens.single.$3, texto);
  });

  group('criptografia nível 1', () {
    test('decifra com o contato da estação', () async {
      final rec = await ParDeChaves.gerar(), est = await ParDeChaves.gerar();
      nucleo = criar(id: rec.id, identidade: rec, contatos: {est.id: est.publica});
      const flags = Flags.nivel1;
      final carga = await cifrar(est, rec.publica, est.id, rec.id, flags, utf8.encode('T=20.0;U=50.0'));
      final p = fragmentar(Envelope(msgId: 5, destino: rec.id, remetente: est.id, flags: flags), carga).single;
      await nucleo.receberQuadro(quadro(outroNo, p));
      expect(banco.leituras.single.$3.texto, 'T=20.0;U=50.0');
      expect(acks(), [5]);
    });

    test('sem o contato: grava ilegível e confirma', () async {
      final rec = await ParDeChaves.gerar(), est = await ParDeChaves.gerar();
      nucleo = criar(id: rec.id, identidade: rec);
      final carga = await cifrar(est, rec.publica, est.id, rec.id, Flags.nivel1, utf8.encode('T=1'));
      final p = fragmentar(Envelope(msgId: 6, destino: rec.id, remetente: est.id, flags: Flags.nivel1), carga).single;
      await nucleo.receberQuadro(quadro(outroNo, p));
      expect(banco.mensagens.single.$4, isTrue);
      expect(acks(), [6]);
    });

    test('EXIGIR_CRIPTOGRAFIA: sem cifra é descartada, mas confirmada', () async {
      nucleo = criar(exigir: true);
      await nucleo.receberQuadro(daEstacao('T=1').single);
      expect(banco.leituras, isEmpty);
      expect(acks(), [0x1234]);
    });
  });

  group('comandos', () {
    Comando pendente(String texto, {String id = 'c1'}) =>
        Comando(id: id, estacao: '000000E5', texto: texto, estado: 'pendente');

    test('pendente → enviado → entregue (ACK) → respondido', () async {
      banco.fila.add(pendente('led on'));
      await nucleo.verificarComandos();
      final (id, campos) = banco.atualizacoes.single;
      expect(id, 'c1');
      expect(campos['estado'], 'enviado');
      final msg = pacotes().single;
      expect(msg.idi, Idi.mensagem);
      expect(msg.destino, estacao);
      expect(msg.remetente, receptor);
      expect(utf8.decode(msg.comprimido ? descomprimir(msg.dados) : msg.dados), 'led on');
      expect(campos['msgId'], hex8(msg.msgId));

      await nucleo.receberPacote(Pacote(idi: Idi.ack, msgId: msg.msgId));
      expect(banco.atualizacoes.last.$2['estado'], 'entregue');

      for (final q in daEstacao('ok led on', msgId: 0x99)) {
        await nucleo.receberQuadro(q);
      }
      expect(banco.atualizacoes.last.$2['estado'], 'respondido');
      expect(banco.atualizacoes.last.$2['resposta'], 'ok led on');
      expect(nucleo.comandosACaminho, 0);
    });

    test('"ler" é respondido por uma leitura', () async {
      banco.fila.add(pendente('ler'));
      await nucleo.verificarComandos();
      await nucleo.receberQuadro(daEstacao('T=22.0;U=55.0', msgId: 0x98).single);
      expect(banco.leituras, hasLength(1));
      expect(banco.atualizacoes.last.$2['estado'], 'respondido');
    });

    test('sem ACK: reenvia com o mesmo msgId e desiste depois da validade', () async {
      banco.fila.add(pendente('status'));
      await nucleo.verificarComandos();
      banco.fila.clear();
      final id = pacotes().single.msgId;
      agora = agora.add(const Duration(seconds: 61));
      await nucleo.verificarComandos();
      expect(pacotes().map((p) => p.msgId), [id, id]);
      agora = agora.add(const Duration(hours: 25));
      await nucleo.verificarComandos();
      expect(banco.atualizacoes.last.$2['estado'], 'erro');
      expect(nucleo.comandosACaminho, 0);
    });

    test('se a gravação de "enviado" falhar, nada é publicado (continua pendente)', () async {
      banco.fila.add(pendente('status'));
      banco.falhar = true;
      await nucleo.verificarComandos();
      expect(publicados, isEmpty);
    });

    test('comando inválido vira erro sem ir para a rede', () async {
      banco.fila.add(pendente('formatar tudo'));
      await nucleo.verificarComandos();
      expect(banco.atualizacoes.single.$2['estado'], 'erro');
      expect(publicados, isEmpty);
    });

    test('retoma ao iniciar os que estavam a caminho', () async {
      banco.fila.add(Comando(
          id: 'c9', estacao: '000000E5', texto: 'status', estado: 'enviado', msgId: 0xABCD, enviadoEm: agora));
      await nucleo.retomarComandos();
      expect(nucleo.comandosACaminho, 1);
      agora = agora.add(const Duration(minutes: 2));
      await nucleo.verificarComandos();
      expect(pacotes().single.msgId, 0xABCD);
    });
  });

  test('respostaCombina', () {
    expect(respostaCombina('led off', 'ok led off', false), isTrue);
    expect(respostaCombina('led off', 'ok led on', false), isFalse);
    expect(respostaCombina('intervalo 030', 'ok intervalo 30', false), isTrue);
    expect(respostaCombina('intervalo 5', 'erro: intervalo de 10 a 86400', false), isTrue);
    expect(respostaCombina('status', 'led=on;intervalo=60;enviadas=1;entregues=1', false), isTrue);
    expect(respostaCombina('ler', 'T=1', true), isTrue);
    expect(respostaCombina('status', 'erro: comando desconhecido', false), isTrue);
  });

  test('intervalo de reenvio: 1, 2, 4, 8, 16, 32, 32 min', () {
    expect([for (var t = 1; t <= 7; t++) Nucleo.intervaloReenvio(t).inMinutes], [1, 2, 4, 8, 16, 32, 32]);
  });
}
