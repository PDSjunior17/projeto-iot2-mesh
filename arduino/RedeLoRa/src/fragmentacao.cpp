#include "fragmentacao.h"

#include <algorithm>

namespace redelora {

bool fragmentar(const Envelope& env, const uint8_t* dados, size_t tam, std::vector<Bytes>& saida) {
  saida.clear();
  uint8_t buf[MAX_PACOTE];
  Pacote p;
  p.flags = env.flags;
  p.ttl = env.ttl;
  p.msgId = env.msgId;
  p.destino = env.destino;
  p.remetente = env.remetente;

  if (tam <= MAX_DADOS_MSG) {
    p.idi = Idi::Mensagem;
    p.dados = dados;
    p.tamDados = tam;
    size_t n = codificar(p, buf, sizeof buf);
    if (!n) return false;
    saida.emplace_back(buf, buf + n);
    return true;
  }

  size_t nBlocos = (tam + TAM_BLOCO - 1) / TAM_BLOCO;
  if (nBlocos > MAX_BLOCOS) return false;
  p.idi = Idi::Cabecalho;
  p.nBlocos = nBlocos;
  size_t n = codificar(p, buf, sizeof buf);
  if (!n) return false;
  saida.emplace_back(buf, buf + n);

  p.idi = Idi::Bloco;
  for (size_t i = 0; i < nBlocos; i++) {
    p.bloco = i;
    p.dados = dados + i * TAM_BLOCO;
    p.tamDados = (i + 1 == nBlocos) ? tam - i * TAM_BLOCO : TAM_BLOCO;
    n = codificar(p, buf, sizeof buf);
    if (!n) return false;
    saida.emplace_back(buf, buf + n);
  }
  return true;
}

bool Remontador::alimentar(const Pacote& p, uint32_t agoraMs, MensagemCompleta& saida) {
  if (p.mensagemUnica()) {
    saida.env = {p.msgId, p.destino, p.remetente, p.flags, p.ttl};
    saida.idi = p.idi;
    saida.dados.assign(p.dados, p.dados + p.tamDados);
    return true;
  }
  if (p.idi != Idi::Cabecalho && p.idi != Idi::Bloco) return false;
  if (jaConcluida(p.msgId)) return false;

  Parcial& m = parciais_[p.msgId];
  m.ultimoMs = agoraMs;
  if (p.idi == Idi::Cabecalho) {
    if (m.temCabecalho) return false;
    m.temCabecalho = true;
    m.env = {p.msgId, p.destino, p.remetente, p.flags, p.ttl};
    m.nBlocos = p.nBlocos;
    // Blocos que chegaram antes do cabeçalho e estão fora do intervalo são descartados.
    if (m.blocos.size() > m.nBlocos) {
      for (size_t i = m.nBlocos; i < m.blocos.size(); i++)
        if (!m.blocos[i].empty()) m.recebidos--;
      m.blocos.resize(m.nBlocos);
    }
    m.blocos.resize(m.nBlocos);
  } else {
    if (m.temCabecalho && p.bloco >= m.nBlocos) return false;
    if (m.blocos.size() <= p.bloco) m.blocos.resize(p.bloco + 1);
    if (!m.blocos[p.bloco].empty()) return false;  // duplicado
    m.blocos[p.bloco].assign(p.dados, p.dados + p.tamDados);
    m.recebidos++;
  }
  return tentarConcluir(m, saida);
}

bool Remontador::tentarConcluir(Parcial& m, MensagemCompleta& saida) {
  if (!m.temCabecalho || m.recebidos != m.nBlocos) return false;
  saida.env = m.env;
  saida.idi = Idi::Mensagem;
  saida.dados.clear();
  for (auto& b : m.blocos) saida.dados.insert(saida.dados.end(), b.begin(), b.end());
  concluidas_.push_back(m.env.msgId);
  if (concluidas_.size() > MAX_CONCLUIDAS) concluidas_.pop_front();
  parciais_.erase(m.env.msgId);
  return true;
}

bool Remontador::jaConcluida(uint32_t msgId) const {
  return std::find(concluidas_.begin(), concluidas_.end(), msgId) != concluidas_.end();
}

void Remontador::limpar(uint32_t agoraMs, uint32_t timeoutMs) {
  for (auto it = parciais_.begin(); it != parciais_.end();) {
    if (agoraMs - it->second.ultimoMs > timeoutMs)
      it = parciais_.erase(it);
    else
      ++it;
  }
}

}  // namespace redelora
