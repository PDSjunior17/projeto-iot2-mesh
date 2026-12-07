import 'dart:io';
import 'dart:typed_data';

/// Deflate cru (RFC 1951, sem cabeçalho zlib), o mesmo formato usado pelo ESP32.
/// Usa dart:io, disponível no Android e no Linux.
Uint8List comprimir(List<int> dados) =>
    Uint8List.fromList(ZLibEncoder(raw: true, level: ZLibOption.maxLevel).convert(dados));

/// Lança [FormatException] se os dados forem inválidos ou passarem de `maxSaida`.
Uint8List descomprimir(List<int> dados, {int maxSaida = 64 * 1024}) {
  final List<int> saida;
  try {
    saida = ZLibDecoder(raw: true).convert(dados);
  } catch (e) {
    throw FormatException('deflate inválido: $e');
  }
  if (saida.length > maxSaida) throw const FormatException('mensagem descomprimida grande demais');
  return Uint8List.fromList(saida);
}
