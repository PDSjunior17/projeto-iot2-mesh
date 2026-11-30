// Divisão de uma mensagem em pacotes (IDI 0 ou IDI 2 + blocos IDI 1)
// e remontagem do lado de quem recebe.
#pragma once

#include <deque>
#include <map>
#include <vector>

#include "protocolo.h"

namespace redelora {

using Bytes = std::vector<uint8_t>;

struct Envelope {
  Envelope() = default;
  Envelope(uint32_t id, uint32_t dest, uint32_t rem, uint8_t fl, uint8_t t)
      : msgId(id), destino(dest), remetente(rem), flags(fl), ttl(t) {}
  uint32_t msgId = 0;
  uint32_t destino = 0;
  uint32_t remetente = 0;
  uint8_t flags = 0;
  uint8_t ttl = TTL_PADRAO;
};

struct MensagemCompleta {
  Envelope env;
  Idi idi = Idi::Mensagem;  // Mensagem (normal ou em blocos) ou Ipfs
  Bytes dados;
};

// Gera os pacotes já serializados. Retorna false se a mensagem for grande demais.
// dados <= 114 B -> 1 pacote IDI 0; senão IDI 2 seguido de n blocos IDI 1.
bool fragmentar(const Envelope& env, const uint8_t* dados, size_t tam, std::vector<Bytes>& saida);

// Remonta mensagens recebidas pacote a pacote (podem chegar fora de ordem).
class Remontador {
 public:
  // Retorna true quando `p` completa uma mensagem, entregue em `saida`.
  bool alimentar(const Pacote& p, uint32_t agoraMs, MensagemCompleta& saida);
  // Descarta mensagens incompletas paradas há mais de `timeoutMs`.
  void limpar(uint32_t agoraMs, uint32_t timeoutMs);
  size_t pendentes() const { return parciais_.size(); }

 private:
  struct Parcial {
    bool temCabecalho = false;
    Envelope env;
    uint8_t nBlocos = 0;
    std::vector<Bytes> blocos;  // vazio = não recebido
    unsigned recebidos = 0;
    uint32_t ultimoMs = 0;
  };
  bool tentarConcluir(Parcial& p, MensagemCompleta& saida);
  bool jaConcluida(uint32_t msgId) const;
  std::map<uint32_t, Parcial> parciais_;
  std::deque<uint32_t> concluidas_;  // ignora cópias atrasadas de mensagens já montadas
  static constexpr size_t MAX_CONCLUIDAS = 32;
};

}  // namespace redelora
