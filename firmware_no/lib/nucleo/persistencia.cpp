#include "persistencia.h"

#include <stdio.h>
#include <string.h>

#include "plataforma.h"

using namespace redelora;

namespace {

constexpr const char* DIRETORIO = "/rede";
constexpr uint32_t MAGICO = 0x324D4C52;  // "RLM2"

std::string caminho(uint32_t msgId) {
  char nome[32];
  snprintf(nome, sizeof nome, "%s/%08lX.msg", DIRETORIO, (unsigned long)msgId);
  return nome;
}

void u8(Bytes& b, uint8_t v) { b.push_back(v); }
void u16(Bytes& b, uint16_t v) { b.push_back(v), b.push_back(v >> 8); }
void u32(Bytes& b, uint32_t v) {
  for (int i = 0; i < 4; i++) b.push_back(v >> (8 * i));
}

// Leitor que nunca passa do fim: depois do primeiro erro tudo retorna 0.
struct Leitor {
  const uint8_t* d;
  size_t tam, pos = 0;
  bool ok = true;
  bool tem(size_t n) {
    if (ok && tam - pos >= n) return true;
    return ok = false;
  }
  uint8_t u8() { return tem(1) ? d[pos++] : 0; }
  uint16_t u16() {
    if (!tem(2)) return 0;
    uint16_t v = d[pos] | (d[pos + 1] << 8);
    pos += 2;
    return v;
  }
  uint32_t u32() {
    if (!tem(4)) return 0;
    uint32_t v = d[pos] | (d[pos + 1] << 8) | (d[pos + 2] << 16) | ((uint32_t)d[pos + 3] << 24);
    pos += 4;
    return v;
  }
};

}  // namespace

std::vector<uint8_t> serializarMensagem(const Mensagem& m, uint32_t agoraMs) {
  Bytes b;
  u32(b, MAGICO);
  u8(b, (uint8_t)m.estado);
  u8(b, (uint8_t)m.idi);
  u8(b, m.env.flags);
  u8(b, m.env.ttl);
  u32(b, m.env.msgId);
  u32(b, m.env.destino);
  u32(b, m.env.remetente);
  u8(b, m.temCabecalho);
  u8(b, m.nBlocos);
  u8(b, m.origemLocal);
  u8(b, m.reenvios);
  u32(b, agoraMs - m.criadaMs);  // idade
  u8(b, m.entreguesGrupo.size() > 255 ? 255 : m.entreguesGrupo.size());
  for (size_t i = 0; i < m.entreguesGrupo.size() && i < 255; i++) u32(b, m.entreguesGrupo[i]);
  u16(b, m.blocos.size());
  for (auto& bl : m.blocos) {
    u8(b, bl.size());  // 0 = bloco ainda não recebido
    b.insert(b.end(), bl.begin(), bl.end());
  }
  // Soma de verificação: arquivo cortado ou corrompido é ignorado ao carregar.
  uint32_t soma = 2166136261u;
  for (uint8_t x : b) soma = (soma ^ x) * 16777619u;
  u32(b, soma);
  return b;
}

bool desserializarMensagem(const uint8_t* d, size_t tam, Mensagem& m, uint32_t agoraMs) {
  if (tam < 8) return false;
  uint32_t soma = 2166136261u;
  for (size_t i = 0; i < tam - 4; i++) soma = (soma ^ d[i]) * 16777619u;
  Leitor fim{d + tam - 4, 4};
  if (fim.u32() != soma) return false;

  Leitor l{d, tam - 4};
  if (l.u32() != MAGICO) return false;
  uint8_t estado = l.u8(), idi = l.u8();
  m = Mensagem();
  m.env.flags = l.u8();
  m.env.ttl = l.u8();
  m.env.msgId = l.u32();
  m.env.destino = l.u32();
  m.env.remetente = l.u32();
  m.temCabecalho = l.u8();
  m.nBlocos = l.u8();
  m.origemLocal = l.u8();
  m.reenvios = l.u8();
  uint32_t idade = l.u32();
  uint8_t nGrupo = l.u8();
  for (uint8_t i = 0; i < nGrupo; i++) m.entreguesGrupo.push_back(l.u32());
  uint16_t qtd = l.u16();
  if (!l.ok || qtd > MAX_BLOCOS || estado > (uint8_t)Estado::Entregue || idi > (uint8_t)Idi::Ipfs ||
      idi == (uint8_t)Idi::Bloco || m.env.msgId == 0)
    return false;
  m.blocos.resize(qtd);
  for (auto& bl : m.blocos) {
    uint8_t t = l.u8();
    if (!l.tem(t)) return false;
    bl.assign(l.d + l.pos, l.d + l.pos + t);
    l.pos += t;
  }
  if (!l.ok || l.pos != l.tam) return false;
  m.estado = (Estado)estado;
  m.idi = (Idi)idi;
  m.criadaMs = agoraMs - idade;
  m.ultimoRxMs = agoraMs;
  // Uma mensagem "completa" precisa estar mesmo completa.
  if (m.estado == Estado::Pendente && !m.completa()) return false;
  return true;
}

bool PersistenciaArquivos::iniciar() {
  ok_ = fs_.criarDiretorio(DIRETORIO);
  return ok_;
}

void PersistenciaArquivos::salvar(const Mensagem& m) {
  if (!ok_) return;
  Bytes b = serializarMensagem(m, agoraMs());
  // Escreve num temporário e troca: um desligamento no meio não estraga a versão anterior.
  std::string final = caminho(m.env.msgId), tmp = final + ".tmp";
  if (!fs_.escrever(tmp, b.data(), b.size())) {
    falhas_++;
    fs_.remover(tmp);
    return;
  }
  fs_.remover(final);
  if (!fs_.renomear(tmp, final)) falhas_++;
}

void PersistenciaArquivos::remover(uint32_t msgId) {
  if (ok_) fs_.remover(caminho(msgId));
}

size_t PersistenciaArquivos::carregar(Tabela& t, const Config& c, uint32_t agoraMs) {
  if (!ok_) return 0;
  std::vector<std::string> nomes;
  fs_.listar(DIRETORIO, nomes);
  size_t n = 0;
  for (auto& nome : nomes) {
    std::string arq = std::string(DIRETORIO) + "/" + nome;
    bool ehMsg = nome.size() > 4 && nome.compare(nome.size() - 4, 4, ".msg") == 0;
    Bytes b;
    Mensagem m;
    if (!ehMsg || !fs_.ler(arq, b) || !desserializarMensagem(b.data(), b.size(), m, agoraMs)) {
      fs_.remover(arq);  // escrita interrompida (.tmp) ou arquivo corrompido
      continue;
    }
    // O primeiro reenvio depois de ligar sai logo, espalhado para não congestionar.
    uint32_t espera = c.ATRASO_TX_MAX_MS + aleatorio32() % (c.REENVIOS_MS.empty() ? 60000 : c.REENVIOS_MS[0] / 4 + 1);
    m.proximoReenvioMs = agoraMs + espera;
    m.reenvios = 0;
    uint32_t id = m.env.msgId;
    t.criar(id, agoraMs) = m;
    n++;
  }
  t.recalcularBytes();
  return n;
}
