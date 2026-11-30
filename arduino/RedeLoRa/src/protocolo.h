// Formato dos pacotes da rede LoRa (ver docs/especificacao_protocolo.md).
// Código C++ puro: compila no ESP32 e no PC (testes nativos).
#pragma once

#include <stddef.h>
#include <stdint.h>

namespace redelora {

// ---- Tamanhos (bytes) ----
constexpr size_t MAX_PACOTE = 128;     // limite para ficar < 400 ms no ar (SF10/BW500)
constexpr size_t TAM_CAB_MSG = 14;     // IDI 0 e 3: ctrl ttl id dest rem
constexpr size_t TAM_CAB_BLOCO = 7;    // IDI 1: ctrl ttl id bloco
constexpr size_t TAM_CABECALHO = 15;   // IDI 2: ctrl ttl id dest rem n
constexpr size_t TAM_ACK = 6;          // IDI 4: ctrl ttl id
constexpr size_t TAM_PRESENCA = 6;     // IDI 6: ctrl ttl id_do_no
constexpr size_t TAM_CAB_RESUMO = 8;   // IDI 7: ctrl ttl id_do_no parte n_pendentes
constexpr size_t MAX_IDS_RESUMO = (MAX_PACOTE - TAM_CAB_RESUMO) / 4;  // 30
constexpr size_t TAM_BITMAP = 32;      // 256 bits
constexpr size_t TAM_NACK = 6 + TAM_BITMAP;
constexpr size_t MAX_DADOS_MSG = MAX_PACOTE - TAM_CAB_MSG;  // 114
constexpr size_t TAM_BLOCO = MAX_PACOTE - TAM_CAB_BLOCO;    // 121
constexpr unsigned MAX_BLOCOS = 255;
constexpr size_t MAX_MENSAGEM = MAX_BLOCOS * TAM_BLOCO;     // 30855
constexpr uint8_t BIT_NACK_CABECALHO = 255;  // no NACK: "me falta o cabeçalho"
constexpr uint8_t TTL_PADRAO = 7;

// ---- Tipos de pacote (IDI) ----
enum class Idi : uint8_t {
  Mensagem = 0,
  Bloco = 1,
  Cabecalho = 2,
  Ipfs = 3,
  Ack = 4,
  Nack = 5,
  Presenca = 6,  // anúncio periódico do nó; msgId = ID do nó
  Resumo = 7,    // lista dos IDs que o nó tem (pendentes e entregues); msgId = ID do nó
};

// ---- Bits do byte de controle (bits 7-5 = IDI) ----
namespace flag {
constexpr uint8_t Nivel1 = 0x10;      // conteúdo criptografado
constexpr uint8_t Grupo = 0x08;       // destino é um grupo
constexpr uint8_t Comprimido = 0x04;  // conteúdo em deflate cru
constexpr uint8_t Mascara = Nivel1 | Grupo | Comprimido;
}  // namespace flag

struct Pacote {
  Idi idi = Idi::Mensagem;
  uint8_t flags = 0;
  uint8_t ttl = TTL_PADRAO;
  uint32_t msgId = 0;
  uint32_t destino = 0;    // IDI 0, 2, 3
  uint32_t remetente = 0;  // IDI 0, 2, 3
  uint8_t nBlocos = 0;     // IDI 2
  uint8_t bloco = 0;       // IDI 1
  // IDI 7: `dados` = IDs de 4 B (primeiro os pendentes, depois os entregues)
  uint8_t parte = 0;        // IDI 7: índice desta parte (0..15)
  uint8_t totalPartes = 1;  // IDI 7: 1..16
  uint8_t nPendentes = 0;   // IDI 7: quantos dos IDs desta parte são de pendentes
  uint8_t bitmap[TAM_BITMAP] = {};  // IDI 5: bit i = 1 -> bloco i faltando
  const uint8_t* dados = nullptr;   // IDI 0, 1, 3 (aponta para o buffer de origem)
  size_t tamDados = 0;

  bool grupo() const { return flags & flag::Grupo; }
  bool nivel1() const { return flags & flag::Nivel1; }
  bool comprimido() const { return flags & flag::Comprimido; }
  // IDI 0 e 3 são mensagens que cabem num único pacote.
  bool mensagemUnica() const { return idi == Idi::Mensagem || idi == Idi::Ipfs; }
};

// Serializa `p` em `saida`. Retorna o tamanho ou 0 se o pacote for inválido.
size_t codificar(const Pacote& p, uint8_t* saida, size_t capacidade);

// Interpreta `buf`. Retorna false se o pacote for inválido.
// `p.dados` passa a apontar para dentro de `buf`.
bool decodificar(const uint8_t* buf, size_t tam, Pacote& p);

const char* nomeIdi(Idi idi);

inline void bitmapMarcar(uint8_t* bm, uint8_t i) { bm[i / 8] |= (1u << (i % 8)); }
inline void bitmapLimpar(uint8_t* bm, uint8_t i) { bm[i / 8] &= ~(1u << (i % 8)); }
inline bool bitmapTem(const uint8_t* bm, uint8_t i) { return bm[i / 8] & (1u << (i % 8)); }

}  // namespace redelora
