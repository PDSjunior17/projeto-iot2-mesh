#include "arquivo.h"

#include <string.h>

#include "plataforma.h"

extern "C" {
#include "monocypher.h"
}

namespace redelora {

namespace {
// chave = BLAKE2b-256("RedeLoRa-arquivo" ‖ semente)
void chaveDoArquivo(const uint8_t semente[16], uint8_t chave[32]) {
  static const char ctx[] = "RedeLoRa-arquivo";
  crypto_blake2b_ctx c;
  crypto_blake2b_init(&c, 32);
  crypto_blake2b_update(&c, (const uint8_t*)ctx, sizeof ctx - 1);
  crypto_blake2b_update(&c, semente, 16);
  crypto_blake2b_final(&c, chave);
}
const uint8_t NONCE[24] = {};  // cada arquivo tem a sua chave
}  // namespace

std::vector<uint8_t> ReferenciaArquivo::codificar() const {
  std::vector<uint8_t> b{1};
  b.insert(b.end(), multihash, multihash + TAM_MULTIHASH);
  b.insert(b.end(), semente, semente + TAM_SEMENTE);
  size_t n = nome.size() > MAX_NOME ? MAX_NOME : nome.size();
  b.insert(b.end(), nome.begin(), nome.begin() + n);
  return b;
}

bool ReferenciaArquivo::ler(const uint8_t* d, size_t tam, ReferenciaArquivo& ref) {
  const size_t fixo = 1 + TAM_MULTIHASH + TAM_SEMENTE;
  if (tam < fixo || tam > fixo + MAX_NOME || d[0] != 1 || d[1] != 0x12 || d[2] != 0x20) return false;
  memcpy(ref.multihash, d + 1, TAM_MULTIHASH);
  memcpy(ref.semente, d + 1 + TAM_MULTIHASH, TAM_SEMENTE);
  ref.nome.assign((const char*)d + fixo, tam - fixo);
  return true;
}

std::string ReferenciaArquivo::multihashHex() const {
  static const char hex[] = "0123456789abcdef";
  std::string s;
  for (uint8_t b : multihash) s += hex[b >> 4], s += hex[b & 15];
  return s;
}

bool ReferenciaArquivo::definirMultihashHex(const std::string& h) {
  if (h.size() != 2 * TAM_MULTIHASH) return false;
  for (size_t i = 0; i < TAM_MULTIHASH; i++) {
    int v = 0;
    for (int j = 0; j < 2; j++) {
      char ch = h[2 * i + j];
      int d = ch >= '0' && ch <= '9' ? ch - '0' : ch >= 'a' && ch <= 'f' ? ch - 'a' + 10 : ch >= 'A' && ch <= 'F' ? ch - 'A' + 10 : -1;
      if (d < 0) return false;
      v = v * 16 + d;
    }
    multihash[i] = v;
  }
  return multihash[0] == 0x12 && multihash[1] == 0x20;
}

void cifrarArquivo(const uint8_t* dados, size_t tam, ReferenciaArquivo& ref, std::vector<uint8_t>& saida,
                   const uint8_t* semente) {
  if (semente) {
    memcpy(ref.semente, semente, 16);
  } else {
    for (int i = 0; i < 16; i += 4) {
      uint32_t r = aleatorio32();
      for (int j = 0; j < 4; j++) ref.semente[i + j] = r >> (8 * j);
    }
  }
  uint8_t chave[32];
  chaveDoArquivo(ref.semente, chave);
  saida.resize(tam + 16);
  crypto_aead_lock(saida.data(), saida.data() + tam, chave, NONCE, nullptr, 0, dados, tam);
  crypto_wipe(chave, 32);
}

bool decifrarArquivo(const ReferenciaArquivo& ref, const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida) {
  if (tam < 16) return false;
  uint8_t chave[32];
  chaveDoArquivo(ref.semente, chave);
  saida.resize(tam - 16);
  int r = crypto_aead_unlock(saida.data(), dados + tam - 16, chave, NONCE, nullptr, 0, dados, tam - 16);
  crypto_wipe(chave, 32);
  if (r != 0) saida.clear();
  return r == 0;
}

}  // namespace redelora
