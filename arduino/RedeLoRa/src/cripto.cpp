#include "cripto.h"

#include <stdlib.h>
#include <string.h>

#include "plataforma.h"
#include "protocolo.h"

extern "C" {
#include "monocypher.h"
}

namespace redelora {
namespace cripto {

namespace {

constexpr uint32_t ARGON_BLOCOS = 32;  // kB
constexpr uint32_t ARGON_PASSADAS = 4;

void aleatorios(uint8_t* p, size_t n) {
  for (size_t i = 0; i < n; i += 4) {
    uint32_t r = aleatorio32();
    for (size_t j = 0; j < 4 && i + j < n; j++) p[i + j] = r >> (8 * j);
  }
}

void u32le(uint8_t* p, uint32_t v) {
  for (int i = 0; i < 4; i++) p[i] = v >> (8 * i);
}

// Dados que não vão cifrados mas não podem ser trocados: quem, para quem e as flags.
void montarAd(uint8_t ad[9], uint32_t remetente, uint32_t destino, uint8_t flags) {
  u32le(ad, remetente);
  u32le(ad + 4, destino);
  ad[8] = flags & (flag::Nivel1 | flag::Grupo | flag::Comprimido);
}

// K = BLAKE2b-256("RedeLoRa-n1-msg" dh(efêmera) dh(fixas) E S R)
void chaveDaMensagem(uint8_t k[32], const uint8_t dhE[32], const uint8_t dhS[32], const uint8_t E[32],
                     const uint8_t S[32], const uint8_t R[32]) {
  static const char ctx[] = "RedeLoRa-n1-msg";
  crypto_blake2b_ctx c;
  crypto_blake2b_init(&c, 32);
  crypto_blake2b_update(&c, (const uint8_t*)ctx, sizeof ctx - 1);
  crypto_blake2b_update(&c, dhE, 32);
  crypto_blake2b_update(&c, dhS, 32);
  crypto_blake2b_update(&c, E, 32);
  crypto_blake2b_update(&c, S, 32);
  crypto_blake2b_update(&c, R, 32);
  crypto_blake2b_final(&c, k);
}

bool tudoZero(const uint8_t* p, size_t n) {
  uint8_t x = 0;
  for (size_t i = 0; i < n; i++) x |= p[i];
  return x == 0;
}

}  // namespace

void parDaPrivada(const uint8_t privada[TAM_CHAVE], ParDeChaves& par) {
  memcpy(par.privada, privada, TAM_CHAVE);
  crypto_x25519_public_key(par.publica, par.privada);
}

void gerarPar(ParDeChaves& par) {
  do {
    aleatorios(par.privada, TAM_CHAVE);
    crypto_x25519_public_key(par.publica, par.privada);
  } while (idDaChave(par.publica) == 0);
}

uint32_t idDaChave(const uint8_t publica[TAM_CHAVE]) {
  uint8_t h[32];
  crypto_blake2b(h, 32, publica, TAM_CHAVE);
  return h[0] | (h[1] << 8) | (h[2] << 16) | ((uint32_t)h[3] << 24);
}

bool cifrar(const ParDeChaves& meu, const uint8_t pubDestino[TAM_CHAVE], uint32_t remetente, uint32_t destino,
            uint8_t flags, const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida, const uint8_t* efemera) {
  uint8_t e[32], E[32], dhE[32], dhS[32], k[32], ad[9];
  if (efemera) memcpy(e, efemera, 32);
  else aleatorios(e, 32);
  crypto_x25519_public_key(E, e);
  crypto_x25519(dhE, e, pubDestino);
  crypto_x25519(dhS, meu.privada, pubDestino);
  if (tudoZero(dhE, 32) || tudoZero(dhS, 32)) return false;  // chave pública inválida
  chaveDaMensagem(k, dhE, dhS, E, meu.publica, pubDestino);
  montarAd(ad, remetente, destino, flags);
  static const uint8_t nonce[24] = {};  // a chave nunca se repete (efêmera nova a cada mensagem)
  saida.resize(32 + tam + 16);
  memcpy(saida.data(), E, 32);
  crypto_aead_lock(saida.data() + 32, saida.data() + 32 + tam, k, nonce, ad, sizeof ad, dados, tam);
  crypto_wipe(e, 32), crypto_wipe(dhE, 32), crypto_wipe(dhS, 32), crypto_wipe(k, 32);
  return true;
}

bool decifrar(const ParDeChaves& meu, const uint8_t pubRemetente[TAM_CHAVE], uint32_t remetente, uint32_t destino,
              uint8_t flags, const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida) {
  if (tam < SOBRA_INDIVIDUAL) return false;
  size_t n = tam - SOBRA_INDIVIDUAL;
  const uint8_t* E = dados;
  uint8_t dhE[32], dhS[32], k[32], ad[9];
  crypto_x25519(dhE, meu.privada, E);
  crypto_x25519(dhS, meu.privada, pubRemetente);
  if (tudoZero(dhE, 32) || tudoZero(dhS, 32)) return false;
  chaveDaMensagem(k, dhE, dhS, E, pubRemetente, meu.publica);
  montarAd(ad, remetente, destino, flags);
  static const uint8_t nonce[24] = {};
  saida.resize(n);
  int r = crypto_aead_unlock(saida.data(), dados + 32 + n, k, nonce, ad, sizeof ad, dados + 32, n);
  crypto_wipe(dhE, 32), crypto_wipe(dhS, 32), crypto_wipe(k, 32);
  if (r != 0) saida.clear();
  return r == 0;
}

bool chaveDeGrupo(const std::string& nome, const std::string& senha, uint8_t chave[TAM_CHAVE]) {
  // Sal = BLAKE2b-128("RedeLoRa-grupo:" + nome): grupos de nomes diferentes com a mesma senha têm chaves diferentes.
  std::string base = "RedeLoRa-grupo:" + nome;
  uint8_t sal[16];
  crypto_blake2b(sal, sizeof sal, (const uint8_t*)base.data(), base.size());
  void* area = malloc((size_t)ARGON_BLOCOS * 1024);
  if (!area) return false;
  crypto_argon2_config cfg = {CRYPTO_ARGON2_ID, ARGON_BLOCOS, ARGON_PASSADAS, 1};
  crypto_argon2_inputs in = {(const uint8_t*)senha.data(), sal, (uint32_t)senha.size(), sizeof sal};
  crypto_argon2(chave, TAM_CHAVE, area, cfg, in, crypto_argon2_no_extras);
  free(area);
  return true;
}

uint32_t idDoGrupo(const uint8_t chave[TAM_CHAVE]) {
  static const char ctx[] = "RedeLoRa-grupo-id";
  uint8_t h[32];
  crypto_blake2b_ctx c;
  crypto_blake2b_init(&c, 32);
  crypto_blake2b_update(&c, (const uint8_t*)ctx, sizeof ctx - 1);
  crypto_blake2b_update(&c, chave, TAM_CHAVE);
  crypto_blake2b_final(&c, h);
  uint32_t id = h[0] | (h[1] << 8) | (h[2] << 16) | ((uint32_t)h[3] << 24);
  return id ? id : 1;
}

bool cifrarGrupo(const uint8_t chave[TAM_CHAVE], uint32_t remetente, uint32_t grupo, uint8_t flags,
                 const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida, const uint8_t* nonce) {
  uint8_t ad[9];
  montarAd(ad, remetente, grupo, flags);
  saida.resize(24 + tam + 16);
  if (nonce) memcpy(saida.data(), nonce, 24);
  else aleatorios(saida.data(), 24);  // 192 bits: sorteio sem risco de repetição
  crypto_aead_lock(saida.data() + 24, saida.data() + 24 + tam, chave, saida.data(), ad, sizeof ad, dados, tam);
  return true;
}

bool decifrarGrupo(const uint8_t chave[TAM_CHAVE], uint32_t remetente, uint32_t grupo, uint8_t flags,
                   const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida) {
  if (tam < SOBRA_GRUPO) return false;
  size_t n = tam - SOBRA_GRUPO;
  uint8_t ad[9];
  montarAd(ad, remetente, grupo, flags);
  saida.resize(n);
  int r = crypto_aead_unlock(saida.data(), dados + 24 + n, chave, dados, ad, sizeof ad, dados + 24, n);
  if (r != 0) saida.clear();
  return r == 0;
}

std::string codigoDeContato(const uint8_t publica[TAM_CHAVE], const std::string& nome) {
  static const char hex[] = "0123456789abcdef";
  std::string s = "RL1:";
  for (size_t i = 0; i < TAM_CHAVE; i++) s += hex[publica[i] >> 4], s += hex[publica[i] & 15];
  if (!nome.empty()) s += ":" + nome;
  return s;
}

bool lerCodigoDeContato(const std::string& codigo, uint8_t publica[TAM_CHAVE], std::string& nome) {
  if (codigo.size() < 4 + 64 || codigo.compare(0, 4, "RL1:") != 0) return false;
  for (size_t i = 0; i < TAM_CHAVE; i++) {
    int v = 0;
    for (int j = 0; j < 2; j++) {
      char ch = codigo[4 + 2 * i + j];
      int d = ch >= '0' && ch <= '9' ? ch - '0' : ch >= 'a' && ch <= 'f' ? ch - 'a' + 10 : ch >= 'A' && ch <= 'F' ? ch - 'A' + 10 : -1;
      if (d < 0) return false;
      v = v * 16 + d;
    }
    publica[i] = v;
  }
  nome.clear();
  if (codigo.size() > 68) {
    if (codigo[68] != ':') return false;
    nome = codigo.substr(69);
  }
  return true;
}

}  // namespace cripto
}  // namespace redelora
