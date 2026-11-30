import 'dart:convert';
import 'dart:typed_data';

import 'package:receptor_rede_lora/nucleo.dart';
import 'package:rede_lora/src/compressao.dart';
import 'package:rede_lora/src/cripto.dart';
import 'package:rede_lora/src/fragmentacao.dart';
import 'package:rede_lora/src/protocolo.dart';
import 'package:test/test.dart';

const central = 0xC0, estacao = 0xE5;

List<Uint8List> msg(int id, String texto, {int destino = central, int flags = 0, List<int>? carga}) =>
    fragmentar(Envelope(msgId: id, destino: destino, remetente: estacao, flags: flags), Uint8List.fromList(carga ?? utf8.encode(texto)));

void main() {
  test('lerValores', () {
    expect(lerValores('T=23.5;U=61.0'), {'T': 23.5, 'U': 61.0});
    expect(lerValores('bat=87'), {'bat': 87.0});
    expect(lerValores('ok led on'), isEmpty);
    expect(lerValores('led=on;intervalo=60'), isEmpty);
    expect(lerValores('T=NaN'), isEmpty);
  });

  test('leitura curta: grava e confirma; repetida só confirma', () async {
    final r = Receptor(id: central);
    final pacote = msg(0x1234, 'T=23.5;U=61.0').single;
    final a = await r.tratar(pacote);
    expect(a.nova!.valores, {'T': 23.5, 'U': 61.0});
    expect(a.nova!.remetente, estacao);
    final ack = Pacote.decodificar(a.ack!)!;
    expect(ack.idi, Idi.ack);
    expect(ack.msgId, 0x1234);
    final b = await r.tratar(pacote);
    expect(b.nova, isNull);
    expect(b.ack, isNotNull);
  });

  test('para outro usuário ou para grupo: ignora, sem confirmar', () async {
    final r = Receptor(id: central);
    final outro = await r.tratar(msg(1, 'T=1', destino: 0xAA).single);
    final grupo = await r.tratar(msg(2, 'T=1', flags: Flags.grupo).single);
    expect([outro.nova, outro.ack, grupo.nova, grupo.ack], everyElement(isNull));
    expect((await r.tratar([1, 2, 3])).ack, isNull);
  });

  test('mensagem longa comprimida, em blocos fora de ordem', () async {
    final r = Receptor(id: central);
    final texto = List.generate(80, (i) => 'linha $i do relatorio da estacao').join('|') + List.generate(300, (i) => '${i * 7919 % 97}').join();
    final pacotes = msg(7, '', flags: Flags.comprimido, carga: comprimir(utf8.encode(texto)));
    expect(pacotes.length, greaterThan(2));
    Resultado? fim;
    for (final p in pacotes.reversed) {
      fim = await r.tratar(p);
    }
    expect(fim!.nova!.texto, texto);
    expect(fim.nova!.ehLeitura, isFalse);
    expect(fim.ack, isNotNull);
  });

  test('nível 1: decifra com a chave da estação; sem a chave fica ilegível', () async {
    final chaveCentral = await ParDeChaves.gerar(), chaveEstacao = await ParDeChaves.gerar();
    final flags = Flags.nivel1;
    final cifrado = await cifrar(chaveEstacao, chaveCentral.publica, chaveEstacao.id, chaveCentral.id, flags, utf8.encode('T=19.0;U=70.5'));
    final pacote = fragmentar(Envelope(msgId: 9, destino: chaveCentral.id, remetente: chaveEstacao.id, flags: flags), cifrado);

    final com = Receptor(id: chaveCentral.id, identidade: chaveCentral, contatos: {chaveEstacao.id: chaveEstacao.publica}, exigirCriptografia: true);
    Resultado? a;
    for (final p in pacote) {
      a = await com.tratar(p);
    }
    expect(a!.nova!.valores, {'T': 19.0, 'U': 70.5});
    expect(a.nova!.cifrada, isTrue);

    final sem = Receptor(id: chaveCentral.id, identidade: chaveCentral);
    Resultado? b;
    for (final p in pacote) {
      b = await sem.tratar(p);
    }
    expect(b!.nova!.ilegivel, isTrue);
    expect(b.ack, isNotNull);

    // Em claro, com a criptografia exigida: confirma e descarta.
    final claro = await com.tratar(fragmentar(Envelope(msgId: 10, destino: chaveCentral.id, remetente: chaveEstacao.id), Uint8List.fromList(utf8.encode('T=1'))).single);
    expect(claro.nova, isNull);
    expect(claro.ack, isNotNull);
  });

  test('envelopar põe o ID do nó na frente, em little-endian', () {
    expect(envelopar(0x52435054, [9, 8]), [0x54, 0x50, 0x43, 0x52, 9, 8]);
  });
}
