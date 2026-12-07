import 'dart:typed_data';

// Tamanhos em bytes (iguais a arduino/RedeLoRa/src/protocolo.h).
const int maxPacote = 128;
const int tamCabMsg = 14;
const int tamCabBloco = 7;
const int tamCabecalho = 15;
const int tamAck = 6;
const int tamBitmap = 32;
const int tamNack = 6 + tamBitmap;
const int tamCabResumo = 8;
const int maxIdsResumo = (maxPacote - tamCabResumo) ~/ 4; // 30
const int maxDadosMsg = maxPacote - tamCabMsg; // 114
const int tamBloco = maxPacote - tamCabBloco; // 121
const int maxBlocos = 255;
const int maxMensagem = maxBlocos * tamBloco;
const int bitNackCabecalho = 255;
const int ttlPadrao = 7;

/// Tipo do pacote. O índice do enum é o valor do IDI.
enum Idi { mensagem, bloco, cabecalho, ipfs, ack, nack, presenca, resumo }

/// Bits do byte de controle (bits 7-5 são o IDI).
abstract final class Flags {
  static const int nivel1 = 0x10;
  static const int grupo = 0x08;
  static const int comprimido = 0x04;
  static const int mascara = nivel1 | grupo | comprimido;
}

class Pacote {
  Pacote({
    required this.idi,
    required this.msgId,
    this.flags = 0,
    this.ttl = ttlPadrao,
    this.destino = 0,
    this.remetente = 0,
    this.nBlocos = 0,
    this.bloco = 0,
    this.parte = 0,
    this.totalPartes = 1,
    this.nPendentes = 0,
    Uint8List? bitmap,
    Uint8List? dados,
  })  : bitmap = bitmap ?? Uint8List(tamBitmap),
        dados = dados ?? Uint8List(0);

  final Idi idi;
  final int flags;
  final int ttl;
  final int msgId;
  final int destino; // IDI 0, 2, 3
  final int remetente; // IDI 0, 2, 3
  final int nBlocos; // IDI 2
  final int bloco; // IDI 1
  // IDI 7 (só entre nós): dados = IDs de 4 B, primeiro os pendentes.
  final int parte;
  final int totalPartes;
  final int nPendentes;
  final Uint8List bitmap; // IDI 5: bit i = 1 -> bloco i faltando
  final Uint8List dados; // IDI 0, 1, 3

  bool get grupo => flags & Flags.grupo != 0;
  bool get nivel1 => flags & Flags.nivel1 != 0;
  bool get comprimido => flags & Flags.comprimido != 0;
  bool get mensagemUnica => idi == Idi.mensagem || idi == Idi.ipfs;

  bool faltando(int i) => bitmap[i ~/ 8] & (1 << (i % 8)) != 0;

  /// Serializa o pacote. Lança [ArgumentError] se ele for inválido.
  Uint8List codificar() {
    if (msgId <= 0 || msgId > 0xFFFFFFFF) throw ArgumentError('msgId inválido');
    final int tam = switch (idi) {
      Idi.mensagem || Idi.ipfs => tamCabMsg + dados.length,
      Idi.bloco => tamCabBloco + dados.length,
      Idi.cabecalho => tamCabecalho,
      Idi.ack || Idi.presenca => tamAck,
      Idi.nack => tamNack,
      Idi.resumo => tamCabResumo + dados.length,
    };
    if (tam > maxPacote) throw ArgumentError('pacote maior que $maxPacote bytes');
    if (idi == Idi.bloco && dados.isEmpty) throw ArgumentError('bloco vazio');
    if (idi == Idi.ipfs && dados.isEmpty) throw ArgumentError('CID vazio');
    if (idi == Idi.cabecalho && (nBlocos < 1 || nBlocos > maxBlocos)) throw ArgumentError('nBlocos inválido');
    if (idi == Idi.resumo &&
        (dados.length % 4 != 0 || nPendentes > dados.length ~/ 4 || totalPartes < 1 || totalPartes > 16 || parte >= totalPartes)) {
      throw ArgumentError('resumo inválido');
    }

    final b = ByteData(tam);
    b.setUint8(0, (idi.index << 5) | (flags & Flags.mascara));
    b.setUint8(1, ttl);
    b.setUint32(2, msgId, Endian.little);
    final saida = b.buffer.asUint8List();
    switch (idi) {
      case Idi.mensagem || Idi.ipfs:
        b.setUint32(6, destino, Endian.little);
        b.setUint32(10, remetente, Endian.little);
        saida.setAll(tamCabMsg, dados);
      case Idi.bloco:
        b.setUint8(6, bloco);
        saida.setAll(tamCabBloco, dados);
      case Idi.cabecalho:
        b.setUint32(6, destino, Endian.little);
        b.setUint32(10, remetente, Endian.little);
        b.setUint8(14, nBlocos);
      case Idi.ack || Idi.presenca:
        break;
      case Idi.nack:
        saida.setAll(6, bitmap);
      case Idi.resumo:
        b.setUint8(6, (parte << 4) | (totalPartes - 1));
        b.setUint8(7, nPendentes);
        saida.setAll(tamCabResumo, dados);
    }
    return saida;
  }

  /// Interpreta um pacote. Retorna null se ele for inválido.
  static Pacote? decodificar(List<int> bytes) {
    final tam = bytes.length;
    if (tam < tamAck || tam > maxPacote) return null;
    final buf = Uint8List.fromList(bytes);
    final b = ByteData.sublistView(buf);
    final v = buf[0] >> 5;
    if (v > Idi.resumo.index) return null;
    final idi = Idi.values[v];
    final flags = buf[0] & Flags.mascara;
    final ttl = buf[1];
    final msgId = b.getUint32(2, Endian.little);
    if (msgId == 0) return null;

    switch (idi) {
      case Idi.mensagem || Idi.ipfs:
        if (tam < tamCabMsg || (idi == Idi.ipfs && tam == tamCabMsg)) return null;
        return Pacote(
            idi: idi,
            flags: flags,
            ttl: ttl,
            msgId: msgId,
            destino: b.getUint32(6, Endian.little),
            remetente: b.getUint32(10, Endian.little),
            dados: buf.sublist(tamCabMsg));
      case Idi.bloco:
        if (tam <= tamCabBloco) return null;
        return Pacote(idi: idi, flags: flags, ttl: ttl, msgId: msgId, bloco: buf[6], dados: buf.sublist(tamCabBloco));
      case Idi.cabecalho:
        if (tam != tamCabecalho || buf[14] == 0) return null;
        return Pacote(
            idi: idi,
            flags: flags,
            ttl: ttl,
            msgId: msgId,
            destino: b.getUint32(6, Endian.little),
            remetente: b.getUint32(10, Endian.little),
            nBlocos: buf[14]);
      case Idi.ack || Idi.presenca:
        return tam == tamAck ? Pacote(idi: idi, flags: flags, ttl: ttl, msgId: msgId) : null;
      case Idi.nack:
        if (tam != tamNack) return null;
        return Pacote(idi: idi, flags: flags, ttl: ttl, msgId: msgId, bitmap: buf.sublist(6));
      case Idi.resumo:
        if (tam < tamCabResumo || (tam - tamCabResumo) % 4 != 0) return null;
        final parte = buf[6] >> 4, total = (buf[6] & 0x0F) + 1;
        if (parte >= total || buf[7] > (tam - tamCabResumo) ~/ 4) return null;
        return Pacote(
            idi: idi,
            flags: flags,
            ttl: ttl,
            msgId: msgId,
            parte: parte,
            totalPartes: total,
            nPendentes: buf[7],
            dados: buf.sublist(tamCabResumo));
    }
  }
}
