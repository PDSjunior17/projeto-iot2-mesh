#include "protocolo.h"

#include <string.h>

namespace redelora {

namespace {

void escreverU32(uint8_t* p, uint32_t v) {
  p[0] = v;
  p[1] = v >> 8;
  p[2] = v >> 16;
  p[3] = v >> 24;
}

uint32_t lerU32(const uint8_t* p) {
  return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

// Campos comuns: ctrl, ttl, msgId.
void escreverComum(const Pacote& p, uint8_t* s) {
  s[0] = ((uint8_t)p.idi << 5) | (p.flags & flag::Mascara);
  s[1] = p.ttl;
  escreverU32(s + 2, p.msgId);
}

}  // namespace

size_t codificar(const Pacote& p, uint8_t* s, size_t cap) {
  if (p.msgId == 0) return 0;
  size_t tam = 0;
  switch (p.idi) {
    case Idi::Mensagem:
    case Idi::Ipfs:
      if (p.tamDados > MAX_DADOS_MSG || (p.idi == Idi::Ipfs && p.tamDados == 0)) return 0;
      tam = TAM_CAB_MSG + p.tamDados;
      if (cap < tam) return 0;
      escreverComum(p, s);
      escreverU32(s + 6, p.destino);
      escreverU32(s + 10, p.remetente);
      if (p.tamDados) memcpy(s + TAM_CAB_MSG, p.dados, p.tamDados);
      return tam;
    case Idi::Bloco:
      if (p.tamDados == 0 || p.tamDados > TAM_BLOCO) return 0;
      tam = TAM_CAB_BLOCO + p.tamDados;
      if (cap < tam) return 0;
      escreverComum(p, s);
      s[6] = p.bloco;
      memcpy(s + TAM_CAB_BLOCO, p.dados, p.tamDados);
      return tam;
    case Idi::Cabecalho:
      if (p.nBlocos == 0 || cap < TAM_CABECALHO) return 0;
      escreverComum(p, s);
      escreverU32(s + 6, p.destino);
      escreverU32(s + 10, p.remetente);
      s[14] = p.nBlocos;
      return TAM_CABECALHO;
    case Idi::Ack:
    case Idi::Presenca:
      if (cap < TAM_ACK) return 0;
      escreverComum(p, s);
      return TAM_ACK;
    case Idi::Nack:
      if (cap < TAM_NACK) return 0;
      escreverComum(p, s);
      memcpy(s + 6, p.bitmap, TAM_BITMAP);
      return TAM_NACK;
    case Idi::Resumo:
      if (p.tamDados % 4 || p.tamDados / 4 > MAX_IDS_RESUMO || p.nPendentes > p.tamDados / 4) return 0;
      if (p.totalPartes < 1 || p.totalPartes > 16 || p.parte >= p.totalPartes) return 0;
      tam = TAM_CAB_RESUMO + p.tamDados;
      if (cap < tam) return 0;
      escreverComum(p, s);
      s[6] = (p.parte << 4) | (p.totalPartes - 1);
      s[7] = p.nPendentes;
      if (p.tamDados) memcpy(s + TAM_CAB_RESUMO, p.dados, p.tamDados);
      return tam;
  }
  return 0;
}

bool decodificar(const uint8_t* b, size_t tam, Pacote& p) {
  if (tam < TAM_ACK || tam > MAX_PACOTE) return false;
  uint8_t idi = b[0] >> 5;
  if (idi > (uint8_t)Idi::Resumo) return false;
  p = Pacote();
  p.idi = (Idi)idi;
  p.flags = b[0] & flag::Mascara;
  p.ttl = b[1];
  p.msgId = lerU32(b + 2);
  if (p.msgId == 0) return false;

  switch (p.idi) {
    case Idi::Mensagem:
    case Idi::Ipfs:
      if (tam < TAM_CAB_MSG || (p.idi == Idi::Ipfs && tam == TAM_CAB_MSG)) return false;
      p.destino = lerU32(b + 6);
      p.remetente = lerU32(b + 10);
      p.dados = b + TAM_CAB_MSG;
      p.tamDados = tam - TAM_CAB_MSG;
      return true;
    case Idi::Bloco:
      if (tam <= TAM_CAB_BLOCO) return false;
      p.bloco = b[6];
      p.dados = b + TAM_CAB_BLOCO;
      p.tamDados = tam - TAM_CAB_BLOCO;
      return true;
    case Idi::Cabecalho:
      if (tam != TAM_CABECALHO || b[14] == 0) return false;
      p.destino = lerU32(b + 6);
      p.remetente = lerU32(b + 10);
      p.nBlocos = b[14];
      return true;
    case Idi::Ack:
    case Idi::Presenca:
      return tam == TAM_ACK;
    case Idi::Nack:
      if (tam != TAM_NACK) return false;
      memcpy(p.bitmap, b + 6, TAM_BITMAP);
      return true;
    case Idi::Resumo:
      if (tam < TAM_CAB_RESUMO || (tam - TAM_CAB_RESUMO) % 4) return false;
      p.parte = b[6] >> 4;
      p.totalPartes = (b[6] & 0x0F) + 1;
      p.nPendentes = b[7];
      p.dados = b + TAM_CAB_RESUMO;
      p.tamDados = tam - TAM_CAB_RESUMO;
      return p.parte < p.totalPartes && p.nPendentes <= p.tamDados / 4;
  }
  return false;
}

const char* nomeIdi(Idi idi) {
  switch (idi) {
    case Idi::Mensagem: return "MSG";
    case Idi::Bloco: return "BLK";
    case Idi::Cabecalho: return "CAB";
    case Idi::Ipfs: return "IPFS";
    case Idi::Ack: return "ACK";
    case Idi::Nack: return "NACK";
    case Idi::Presenca: return "PRES";
    case Idi::Resumo: return "RES";
  }
  return "?";
}

}  // namespace redelora
