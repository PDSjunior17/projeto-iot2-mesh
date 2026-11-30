import 'dart:typed_data';

import 'protocolo.dart';

class Envelope {
  const Envelope({
    required this.msgId,
    required this.destino,
    required this.remetente,
    this.flags = 0,
    this.ttl = ttlPadrao,
  });
  final int msgId;
  final int destino;
  final int remetente;
  final int flags;
  final int ttl;
}

class MensagemCompleta {
  MensagemCompleta(this.env, this.idi, this.dados);
  final Envelope env;
  final Idi idi; // mensagem (normal ou em blocos) ou ipfs
  final Uint8List dados;
}

/// Divide `dados` em pacotes serializados: até 114 B vai um pacote IDI 0;
/// acima disso, um cabeçalho IDI 2 seguido de blocos IDI 1 de até 121 B.
List<Uint8List> fragmentar(Envelope env, Uint8List dados) {
  if (dados.length <= maxDadosMsg) {
    return [
      Pacote(
              idi: Idi.mensagem,
              flags: env.flags,
              ttl: env.ttl,
              msgId: env.msgId,
              destino: env.destino,
              remetente: env.remetente,
              dados: dados)
          .codificar()
    ];
  }
  final n = (dados.length + tamBloco - 1) ~/ tamBloco;
  if (n > maxBlocos) throw ArgumentError('mensagem maior que $maxMensagem bytes');
  final saida = <Uint8List>[
    Pacote(
            idi: Idi.cabecalho,
            flags: env.flags,
            ttl: env.ttl,
            msgId: env.msgId,
            destino: env.destino,
            remetente: env.remetente,
            nBlocos: n)
        .codificar()
  ];
  for (var i = 0; i < n; i++) {
    final fim = (i + 1) * tamBloco < dados.length ? (i + 1) * tamBloco : dados.length;
    saida.add(Pacote(
            idi: Idi.bloco,
            flags: env.flags,
            ttl: env.ttl,
            msgId: env.msgId,
            bloco: i,
            dados: Uint8List.sublistView(dados, i * tamBloco, fim))
        .codificar());
  }
  return saida;
}

class _Parcial {
  Envelope? env;
  int nBlocos = 0;
  final blocos = <int, Uint8List>{};
  DateTime ultimo = DateTime.now();
}

/// Junta os pacotes de uma mensagem (podem chegar fora de ordem ou repetidos).
class Remontador {
  final _parciais = <int, _Parcial>{};
  final _concluidas = <int>[]; // ignora cópias atrasadas de mensagens já montadas

  int get pendentes => _parciais.length;

  /// Retorna a mensagem quando `p` a completa.
  MensagemCompleta? alimentar(Pacote p, [DateTime? agora]) {
    agora ??= DateTime.now();
    if (p.mensagemUnica) {
      return MensagemCompleta(
          Envelope(msgId: p.msgId, destino: p.destino, remetente: p.remetente, flags: p.flags, ttl: p.ttl),
          p.idi,
          p.dados);
    }
    if (p.idi != Idi.cabecalho && p.idi != Idi.bloco) return null;
    if (_concluidas.contains(p.msgId)) return null;

    final m = _parciais.putIfAbsent(p.msgId, _Parcial.new)..ultimo = agora;
    if (p.idi == Idi.cabecalho) {
      if (m.env != null) return null;
      m.env = Envelope(msgId: p.msgId, destino: p.destino, remetente: p.remetente, flags: p.flags, ttl: p.ttl);
      m.nBlocos = p.nBlocos;
      m.blocos.removeWhere((i, _) => i >= m.nBlocos);
    } else {
      if (m.env != null && p.bloco >= m.nBlocos) return null;
      m.blocos.putIfAbsent(p.bloco, () => p.dados);
    }
    if (m.env == null || m.blocos.length != m.nBlocos) return null;

    final dados = BytesBuilder(copy: false);
    for (var i = 0; i < m.nBlocos; i++) {
      dados.add(m.blocos[i]!);
    }
    _parciais.remove(p.msgId);
    _concluidas.add(p.msgId);
    if (_concluidas.length > 32) _concluidas.removeAt(0);
    return MensagemCompleta(m.env!, Idi.mensagem, dados.takeBytes());
  }

  /// Descarta mensagens incompletas paradas há mais de `limite`.
  void limpar(Duration limite, [DateTime? agora]) {
    agora ??= DateTime.now();
    _parciais.removeWhere((_, m) => agora!.difference(m.ultimo) > limite);
  }
}
