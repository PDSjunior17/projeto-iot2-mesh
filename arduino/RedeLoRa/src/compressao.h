// Compressão deflate cru (RFC 1951), compatível com ZLibCodec(raw: true) do Dart.
// Compressor próprio (LZ77 + Huffman fixo, ~33 KB de RAM temporária) porque o
// compressor da ROM do ESP32 precisaria de ~165 KB. A descompressão usa o
// tinfl que já está na ROM do ESP32 (no PC, a zlib do sistema).
#pragma once

#include <vector>

#include <stddef.h>
#include <stdint.h>

namespace redelora {

// Sempre funciona; o resultado pode ser maior que a entrada (textos muito curtos).
void comprimir(const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida);

// Retorna false se os dados forem inválidos ou passarem de `maxSaida`.
bool descomprimir(const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida,
                  size_t maxSaida = 64 * 1024);

}  // namespace redelora
