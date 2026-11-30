import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rede_lora/rede_lora.dart';

// Os mesmos vetores do teste nativo C++ (tools/gerar_vetores_cripto.py, libsodium).
final v = jsonDecode(File('../../test_vectors/cripto.json').readAsStringSync()) as Map<String, dynamic>;

Uint8List deHex(String h) =>
    Uint8List.fromList([for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
String paraHex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  final usuarios = (v['usuarios'] as List).cast<Map<String, dynamic>>();
  late ParDeChaves a, b;
  setUpAll(() async {
    a = await ParDeChaves.daPrivada(deHex(usuarios[0]['privada']));
    b = await ParDeChaves.daPrivada(deHex(usuarios[1]['privada']));
  });

  test('chaves e IDs', () async {
    expect(paraHex(a.publica), usuarios[0]['publica']);
    expect(a.id, usuarios[0]['id']);
    expect(paraHex(b.publica), usuarios[1]['publica']);
    expect(b.id, usuarios[1]['id']);
    final x = await ParDeChaves.gerar(), y = await ParDeChaves.gerar();
    expect(x.id, isNot(0));
    expect(paraHex(x.privada), isNot(paraHex(y.privada)));
  });

  for (final c in (v['individuais'] as List).cast<Map<String, dynamic>>()) {
    test('individual: ${c['nome']}', () async {
      final claro = deHex(c['claro']), cifrado = deHex(c['cifrado']);
      final saida = await cifrar(a, b.publica, c['remetente'], c['destino'], c['flags'], claro, efemera: deHex(c['efemera']));
      expect(paraHex(saida), c['cifrado']);
      expect(saida.length, claro.length + sobraIndividual);
      expect(await decifrar(b, a.publica, c['remetente'], c['destino'], c['flags'], cifrado), claro);
    });
  }

  test('individual: recusa o que não confere', () async {
    final c = (v['individuais'] as List).first as Map<String, dynamic>;
    final cif = deHex(c['cifrado']);
    final int rem = c['remetente'], dest = c['destino'], flags = c['flags'];
    final intruso = await ParDeChaves.gerar();
    expect(await decifrar(intruso, a.publica, rem, dest, flags, cif), isNull);
    expect(await decifrar(b, intruso.publica, rem, dest, flags, cif), isNull);
    expect(await decifrar(b, a.publica, rem + 1, dest, flags, cif), isNull);
    expect(await decifrar(b, a.publica, rem, dest + 1, flags, cif), isNull);
    expect(await decifrar(b, a.publica, rem, dest, flags | Flags.comprimido, cif), isNull);
    for (var i = 0; i < cif.length; i += 7) {
      final ruim = Uint8List.fromList(cif)..[i] ^= 1;
      expect(await decifrar(b, a.publica, rem, dest, flags, ruim), isNull, reason: 'byte $i');
    }
    expect(await decifrar(b, a.publica, rem, dest, flags, cif.sublist(0, cif.length - 1)), isNull);
    expect(await decifrar(b, a.publica, rem, dest, flags, cif.sublist(0, 47)), isNull);
    final s1 = await cifrar(a, b.publica, 1, 2, Flags.nivel1, [1, 2, 3]);
    final s2 = await cifrar(a, b.publica, 1, 2, Flags.nivel1, [1, 2, 3]);
    expect(paraHex(s1), isNot(paraHex(s2)));
    expect(await decifrar(b, a.publica, 1, 2, Flags.nivel1, s2), [1, 2, 3]);
    expect(() => cifrar(a, Uint8List(32), 1, 2, Flags.nivel1, [1]), throwsArgumentError);
  });

  for (final g in (v['grupos'] as List).cast<Map<String, dynamic>>()) {
    test('grupo: ${g['nome']}', () async {
      final grupo = await GrupoPrivado.entrar(g['nome'], g['senha']);
      expect(paraHex(grupo.chave), g['chave']);
      expect(grupo.id, g['id']);
      final claro = deHex(g['claro']), cif = deHex(g['cifrado']);
      expect(paraHex(await grupo.cifrar(g['remetente'], g['flags'], claro, nonce: deHex(g['nonce']))), g['cifrado']);
      expect(await grupo.decifrar(g['remetente'], g['flags'], cif), claro);
      final senhaErrada = await GrupoPrivado.entrar(g['nome'], '${g['senha']}x');
      expect(await senhaErrada.decifrar(g['remetente'], g['flags'], cif), isNull);
      expect(await grupo.decifrar(g['remetente'] + 1, g['flags'], cif), isNull);
      expect(await grupo.decifrar(g['remetente'], g['flags'], cif.sublist(0, 39)), isNull);
      final deChave = await GrupoPrivado.daChave(g['nome'], grupo.chave);
      expect(deChave.id, grupo.id);
    });
  }

  for (final f in (v['arquivos'] as List).cast<Map<String, dynamic>>()) {
    test('arquivo: "${f['nome']}"', () async {
      final claro = deHex(f['claro']), cif = deHex(f['cifrado']);
      final saida = await cifrarArquivo(claro, semente: deHex(f['semente']));
      expect(paraHex(saida.dados), f['cifrado']);
      final ref = ReferenciaArquivo(multihash: deHex(f['multihash']), semente: saida.semente, nome: f['nome']);
      expect(paraHex(ref.codificar()), f['referencia']);
      expect(ref.codificar().length + sobraIndividual <= maxDadosMsg, isTrue);
      final lida = ReferenciaArquivo.ler(deHex(f['referencia']))!;
      expect(lida.nome, f['nome']);
      expect(lida.multihashHex, f['multihash']);
      expect(await decifrarArquivo(lida.semente, cif), claro);
      final ruim = Uint8List.fromList(cif)..[cif.length ~/ 2] ^= 1;
      expect(await decifrarArquivo(lida.semente, ruim), isNull);
      expect(await decifrarArquivo(Uint8List.fromList(lida.semente)..[0] ^= 1, cif), isNull);
    });
  }

  test('referência de arquivo malformada', () {
    final r = deHex(((v['arquivos'] as List).first as Map<String, dynamic>)['referencia']);
    expect(ReferenciaArquivo.ler(r.sublist(0, 50)), isNull);
    expect(ReferenciaArquivo.ler(Uint8List.fromList(r)..[0] = 2), isNull);
    expect(ReferenciaArquivo.ler(Uint8List.fromList(r)..[1] = 0x11), isNull);
    expect(ReferenciaArquivo.ler([1, 0x12, 0x20, ...List.filled(32 + 16 + 16, 1)]), isNull);
    // Nome longo ou com acento é cortado sem quebrar um caractere no meio.
    final ref = ReferenciaArquivo(multihash: r.sublist(1, 35), semente: r.sublist(35, 51), nome: 'relatório-anual-2026.pdf');
    expect(ref.codificar().length <= 1 + 34 + 16 + 15, isTrue);
    expect(ReferenciaArquivo.ler(ref.codificar())!.nome, ref.nome);
  });

  test('código de contato', () {
    for (final u in usuarios) {
      final lido = lerCodigoDeContato(u['codigo'])!;
      expect(paraHex(lido.publica), u['publica']);
      expect(codigoDeContato(lido.publica, lido.nome), u['codigo']);
    }
    expect(lerCodigoDeContato(''), isNull);
    expect(lerCodigoDeContato('RL1:abcd'), isNull);
    expect(lerCodigoDeContato('RL2:${'a' * 64}'), isNull);
    expect(lerCodigoDeContato('RL1:${'a' * 64}xNome'), isNull);
    expect(lerCodigoDeContato('RL1:${'A' * 64}:João: o primo')!.nome, 'João: o primo');
  });
}
