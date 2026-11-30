// Uma só identidade (par de chaves) para as duas partes do aplicativo: o ID que os
// contatos veem nas conversas é o mesmo que aparece como autor no feed.
import 'dart:convert';
import 'dart:io';

import 'package:rede_lora/rede_lora.dart';

String _paraHex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
List<int> _deHex(String h) => [for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];

class Identidade {
  Identidade(this.arquivo);

  /// Arquivo onde a chave privada fica (null: só na memória, para testes).
  final String? arquivo;
  ParDeChaves? _par;
  Future<ParDeChaves>? _carregando;

  /// Lê a chave guardada ou cria uma nova na primeira vez. Chamadas repetidas devolvem o mesmo par.
  Future<ParDeChaves> obter() => _carregando ??= _carregar();

  Future<ParDeChaves> _carregar() async {
    if (_par != null) return _par!;
    final f = arquivo == null ? null : File(arquivo!);
    if (f != null && await f.exists()) {
      try {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        return _par = await ParDeChaves.daPrivada(_deHex(j['chavePrivada'] as String));
      } on Object {
        // arquivo estragado: cria outra identidade
      }
    }
    final par = await ParDeChaves.gerar();
    if (f != null) {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode({'chavePrivada': _paraHex(par.privada)}), flush: true);
      await tmp.rename(f.path);
    }
    return _par = par;
  }
}
