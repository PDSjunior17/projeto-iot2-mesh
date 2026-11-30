#include "compressao.h"

#include <new>

#ifdef ARDUINO
#include <rom/miniz.h>
#else
#include <zlib.h>
#endif

namespace redelora {

namespace {

constexpr int BITS_HASH = 12;
constexpr int TAM_HASH = 1 << BITS_HASH;
constexpr int JANELA = 4096;  // distância máxima de busca
constexpr int MAX_CADEIA = 32;
constexpr int MIN_COMP = 3;
constexpr int MAX_COMP = 258;

const uint16_t BASE_COMP[29] = {3,  4,  5,  6,  7,  8,  9,  10, 11,  13,  15,  17,  19,  23, 27,
                                31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258};
const uint8_t EXTRA_COMP[29] = {0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2,
                                2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0};
const uint16_t BASE_DIST[30] = {1,   2,   3,   4,   5,   7,    9,    13,   17,   25,
                                33,  49,  65,  97,  129, 193,  257,  385,  513,  769,
                                1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577};
const uint8_t EXTRA_DIST[30] = {0, 0, 0, 0, 1, 1, 2, 2,  3,  3,  4,  4,  5,  5,  6,
                                6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13};

struct EscritorBits {
  std::vector<uint8_t>& out;
  uint32_t acc = 0;
  int n = 0;
  explicit EscritorBits(std::vector<uint8_t>& o) : out(o) {}
  void bits(uint32_t v, int qtd) {  // LSB primeiro
    acc |= v << n;
    n += qtd;
    while (n >= 8) {
      out.push_back(acc & 0xFF);
      acc >>= 8;
      n -= 8;
    }
  }
  void huffman(uint32_t codigo, int qtd) {  // códigos Huffman vão MSB primeiro
    uint32_t r = 0;
    for (int i = 0; i < qtd; i++) r = (r << 1) | ((codigo >> i) & 1);
    bits(r, qtd);
  }
  void fim() {
    if (n > 0) out.push_back(acc & 0xFF);
    acc = 0;
    n = 0;
  }
};

// Tabela Huffman fixa do deflate (RFC 1951, 3.2.6).
void simbolo(EscritorBits& w, int s) {
  if (s <= 143) w.huffman(0x30 + s, 8);
  else if (s <= 255) w.huffman(0x190 + s - 144, 9);
  else if (s <= 279) w.huffman(s - 256, 7);
  else w.huffman(0xC0 + s - 280, 8);
}

void referencia(EscritorBits& w, int comp, int dist) {
  int i = 28;
  while (BASE_COMP[i] > comp) i--;
  simbolo(w, 257 + i);
  if (EXTRA_COMP[i]) w.bits(comp - BASE_COMP[i], EXTRA_COMP[i]);
  int j = 29;
  while (BASE_DIST[j] > dist) j--;
  w.huffman(j, 5);
  if (EXTRA_DIST[j]) w.bits(dist - BASE_DIST[j], EXTRA_DIST[j]);
}

inline uint32_t hash3(const uint8_t* p) {
  return ((p[0] << 16 | p[1] << 8 | p[2]) * 2654435761u) >> (32 - BITS_HASH);
}

}  // namespace

void comprimir(const uint8_t* in, size_t tam, std::vector<uint8_t>& saida) {
  saida.clear();
  saida.reserve(tam / 2 + 8);
  EscritorBits w(saida);
  w.bits(1, 1);  // BFINAL
  w.bits(1, 2);  // BTYPE = 01 (Huffman fixo)

  std::vector<int32_t> cabeca(TAM_HASH, -1), anterior(JANELA, -1);
  auto inserir = [&](size_t pos) {
    if (pos + MIN_COMP > tam) return;
    uint32_t h = hash3(in + pos);
    anterior[pos % JANELA] = cabeca[h];
    cabeca[h] = pos;
  };

  size_t i = 0;
  while (i < tam) {
    int melhor = 0, dist = 0;
    if (i + MIN_COMP <= tam) {
      int32_t c = cabeca[hash3(in + i)];
      size_t maxComp = tam - i < (size_t)MAX_COMP ? tam - i : MAX_COMP;
      for (int n = 0; c >= 0 && i - c <= (size_t)JANELA && n < MAX_CADEIA; n++) {
        size_t l = 0;
        while (l < maxComp && in[c + l] == in[i + l]) l++;
        if ((int)l > melhor) {
          melhor = l;
          dist = i - c;
          if (l == maxComp) break;
        }
        int32_t prox = anterior[c % JANELA];
        if (prox >= c) break;  // entrada sobrescrita por posição mais nova
        c = prox;
      }
    }
    if (melhor >= MIN_COMP) {
      referencia(w, melhor, dist);
      for (int k = 0; k < melhor; k++) inserir(i + k);
      i += melhor;
    } else {
      simbolo(w, in[i]);
      inserir(i);
      i++;
    }
  }
  simbolo(w, 256);  // fim do bloco
  w.fim();
}

#ifdef ARDUINO

bool descomprimir(const uint8_t* in, size_t tam, std::vector<uint8_t>& saida, size_t maxSaida) {
  // tinfl_decompressor tem ~11 KB: vai no heap, não na pilha do loop().
  tinfl_decompressor* d = new (std::nothrow) tinfl_decompressor;
  if (!d) return false;
  size_t cap = tam * 4 < 256 ? 256 : tam * 4;
  bool ok = false;
  while (true) {
    if (cap > maxSaida) cap = maxSaida;
    saida.resize(cap);
    tinfl_init(d);
    size_t tamIn = tam, tamOut = cap;
    tinfl_status st = tinfl_decompress(d, in, &tamIn, saida.data(), saida.data(), &tamOut,
                                       TINFL_FLAG_USING_NON_WRAPPING_OUTPUT_BUF);
    if (st == TINFL_STATUS_DONE) {
      saida.resize(tamOut);
      ok = true;
      break;
    }
    if (st != TINFL_STATUS_HAS_MORE_OUTPUT || cap >= maxSaida) break;
    cap *= 2;
  }
  delete d;
  if (!ok) saida.clear();
  return ok;
}

#else

bool descomprimir(const uint8_t* in, size_t tam, std::vector<uint8_t>& saida, size_t maxSaida) {
  z_stream z = {};
  if (inflateInit2(&z, -15) != Z_OK) return false;
  saida.resize(maxSaida);
  z.next_in = const_cast<uint8_t*>(in);
  z.avail_in = tam;
  z.next_out = saida.data();
  z.avail_out = maxSaida;
  int r = inflate(&z, Z_FINISH);
  saida.resize(z.total_out);
  inflateEnd(&z);
  if (r != Z_STREAM_END) saida.clear();
  return r == Z_STREAM_END;
}

#endif

}  // namespace redelora
