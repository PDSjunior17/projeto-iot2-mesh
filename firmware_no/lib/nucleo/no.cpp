#include "no.h"

#include <algorithm>

#include <stdio.h>

#include "ble_gatt.h"
#include "plataforma.h"

using namespace redelora;

namespace {

uint32_t aleatorio(uint32_t min, uint32_t max) { return max <= min ? min : min + aleatorio32() % (max - min + 1); }

// a >= b, tolerando a virada do agoraMs() (49 dias)
bool passou(uint32_t agora, uint32_t instante) { return (int32_t)(agora - instante) >= 0; }


uint32_t lerU32(const uint8_t* p) { return p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24); }

bool contem(const std::vector<uint32_t>& v, uint32_t x) { return std::find(v.begin(), v.end(), x) != v.end(); }

Bytes serializar(const Pacote& p) {
  uint8_t buf[MAX_PACOTE];
  size_t n = codificar(p, buf, sizeof buf);
  return Bytes(buf, buf + n);
}

Bytes pacoteCabecalho(const Mensagem& m, uint8_t ttl) {
  Pacote p;
  p.idi = Idi::Cabecalho;
  p.flags = m.env.flags;
  p.ttl = ttl;
  p.msgId = m.env.msgId;
  p.destino = m.env.destino;
  p.remetente = m.env.remetente;
  p.nBlocos = m.nBlocos;
  return serializar(p);
}

Bytes pacoteBloco(const Mensagem& m, uint8_t i, uint8_t ttl) {
  Pacote p;
  p.idi = Idi::Bloco;
  p.flags = m.env.flags;
  p.ttl = ttl;
  p.msgId = m.env.msgId;
  p.bloco = i;
  p.dados = m.blocos[i].data();
  p.tamDados = m.blocos[i].size();
  return serializar(p);
}

char letraEstado(Estado e) { return e == Estado::Incompleta ? 'I' : e == Estado::Pendente ? 'P' : 'E'; }

}  // namespace

// Intervalo com variação aleatória de ±VARIACAO_REENVIO_PCT.
uint32_t No::comVariacao(uint32_t ms) const {
  uint32_t v = ms / 100 * c_.VARIACAO_REENVIO_PCT;
  return ms - v + aleatorio32() % (2 * v + 1);
}

// Intervalo até o reenvio número `n` (0 = primeiro).
uint32_t No::intervaloReenvio(size_t n) const {
  return n < c_.REENVIOS_MS.size() ? c_.REENVIOS_MS[n] : c_.REENVIO_DEPOIS_MS;
}

void No::iniciar() {
  tabela_.definirLimites(c_.MAX_MENSAGENS, c_.MAX_BYTES_DADOS);
  tabela_.aoDescartar([this](const Mensagem& m) { descartada(m); });
  size_t n = pers_.carregar(tabela_, c_, agoraMs());
  painel_.log("Tabela (%s): %u msgs", pers_.nome(), (unsigned)n);
  // Primeiro anúncio logo depois de ligar: os vizinhos já mandam o que têm guardado.
  proximaPresencaMs_ = agoraMs() + aleatorio(1000, 4000);
  // Fase aleatória da manutenção: nós ligados juntos não ficam em sincronia.
  ultimaManutencaoMs_ = agoraMs() - aleatorio(0, c_.INTERVALO_MANUTENCAO_MS);
  proximoResumoOciosoMs_ = agoraMs() + comVariacao(c_.RESUMO_INTERVALO_MS ? c_.RESUMO_INTERVALO_MS : 60000);
}

void No::loop() {
  manterRadio();
  processarRadio();
  processarPonte();
  processarBle();
  processarFilaTx();
  processarFilaBle();
  uint32_t agora = agoraMs();
  if (agora - ultimaManutencaoMs_ >= c_.INTERVALO_MANUTENCAO_MS) {
    ultimaManutencaoMs_ = agora;
    manutencao();
  }
}

// ---------------------------------------------------------------- recepção

void No::processarRadio() {
  uint8_t buf[MAX_PACOTE + 8];
  size_t tam;
  bool erroCrc;
  if (!radio_.receber(buf, sizeof buf, tam, erroCrc)) {
    if (erroCrc) {
      contCrc_++;
      painel_.log("RX CRC invalido (%.0fdBm)", radio_.ultimoRssi());
    }
    return;
  }
  contRx_++;
  Pacote p;
  if (!decodificar(buf, tam, p)) {
    painel_.log("RX invalido %uB", (unsigned)tam);
    return;
  }
  if (p.idi == Idi::Presenca) {
    receberPresenca(p);
    return;
  }
  if (p.idi == Idi::Resumo) {
    receberResumo(p);
    return;
  }
  if (p.idi == Idi::Bloco && descartarBlocos_) {
    descartarBlocos_--;
    painel_.log("TESTE descartei BLK b%u", p.bloco);
    return;
  }
  if (p.idi == Idi::Bloco)
    painel_.log("RX BLK %04X b%u %.0fdB", (unsigned)(p.msgId & 0xFFFF), p.bloco, radio_.ultimoRssi());
  else
    painel_.log("RX %s %04X t%u %.0fdB", nomeIdi(p.idi), (unsigned)(p.msgId & 0xFFFF), p.ttl,
                radio_.ultimoRssi());
  tratarPacote(p, -1);
}

void No::tratarPacote(Pacote p, int conn) {
  if (conn >= 0) {
    Usuario& u = usuarios_[conn];
    bool temRemetente = p.mensagemUnica() || p.idi == Idi::Cabecalho;
    if (!u.registrado) {
      enviarEvento(conn, gatt::EVT_ERRO, p.msgId, gatt::ERRO_NAO_REGISTRADO);
      return;
    }
    if (p.idi == Idi::Ack || p.idi == Idi::Nack || p.idi == Idi::Presenca || p.idi == Idi::Resumo || (temRemetente && p.remetente != u.id)) {
      enviarEvento(conn, gatt::EVT_ERRO, p.msgId, gatt::ERRO_PACOTE_INVALIDO);
      return;
    }
    p.ttl = TTL_PADRAO;
  } else {
    // Alguém já respondeu a este NACK: não precisamos repetir.
    if (p.idi == Idi::Bloco) suprimirResposta(p.msgId, p.bloco);
    if (p.idi == Idi::Cabecalho) suprimirResposta(p.msgId, -1);
  }

  switch (p.idi) {
    case Idi::Mensagem:
    case Idi::Ipfs: receberMensagemUnica(p, conn); break;
    case Idi::Cabecalho: receberCabecalho(p, conn); break;
    case Idi::Bloco: receberBloco(p, conn); break;
    case Idi::Ack: receberAck(p); break;
    case Idi::Nack: receberNack(p); break;
    case Idi::Presenca:
    case Idi::Resumo: break;  // tratados em processarRadio()
  }
}

void No::receberMensagemUnica(const Pacote& p, int conn) {
  if (Mensagem* m = tabela_.buscar(p.msgId)) {
    if (m->estado == Estado::Entregue && conn < 0) repetirAck(*m);
    if (m->estado == Estado::Pendente && conn < 0) adiarReenvio(*m);
    return;  // já conhecida
  }
  Mensagem& m = tabela_.criar(p.msgId, agoraMs());
  m.env = {p.msgId, p.destino, p.remetente, p.flags, p.ttl};
  m.idi = p.idi;
  m.blocos.emplace_back(p.dados, p.dados + p.tamDados);
  m.origemLocal = conn >= 0;
  m.estado = Estado::Pendente;
  mensagemCompleta(m, conn);
}

void No::receberCabecalho(const Pacote& p, int conn) {
  Mensagem* m = tabela_.buscar(p.msgId);
  if (m) {
    if (m->estado == Estado::Entregue) {
      if (conn < 0) repetirAck(*m);
      return;
    }
    if (m->temCabecalho) {  // duplicado
      if (m->estado == Estado::Pendente && conn < 0) adiarReenvio(*m);
      return;
    }
  } else {
    if ((size_t)p.nBlocos * TAM_BLOCO > c_.MAX_BYTES_DADOS) {  // não cabe nem com a tabela vazia
      if (conn >= 0) enviarEvento(conn, gatt::EVT_ERRO, p.msgId, gatt::ERRO_SEM_ESPACO);
      return;
    }
    m = &tabela_.criar(p.msgId, agoraMs());
  }
  m->env = {p.msgId, p.destino, p.remetente, p.flags, p.ttl};
  m->idi = Idi::Cabecalho;
  m->temCabecalho = true;
  m->nBlocos = p.nBlocos;
  m->blocos.resize(p.nBlocos);
  m->origemLocal = conn >= 0;
  m->ultimoRxMs = agoraMs();
  m->nacks = 0;
  verificarCompleta(*m, conn);
}

void No::receberBloco(const Pacote& p, int conn) {
  Mensagem* m = tabela_.buscar(p.msgId);
  if (m && m->estado == Estado::Entregue) return;
  if (!m) {
    // Bloco chegou antes do cabeçalho: guarda e espera (ou pede por NACK).
    m = &tabela_.criar(p.msgId, agoraMs());
    m->idi = Idi::Cabecalho;
    m->env.ttl = p.ttl;
    m->env.flags = p.flags;
    m->origemLocal = conn >= 0;
  }
  if (m->temCabecalho && p.bloco >= m->nBlocos) return;
  if (m->temBloco(p.bloco)) {  // duplicado
    if (conn < 0) m->ecoOuvido = true;  // um vizinho está repassando
    return;
  }
  if (m->blocos.size() <= p.bloco) m->blocos.resize(p.bloco + 1);
  m->blocos[p.bloco].assign(p.dados, p.dados + p.tamDados);
  m->ultimoRxMs = agoraMs();
  m->nacks = 0;
  tabela_.liberarEspaco(p.msgId);
  verificarCompleta(*m, conn);
}

void No::verificarCompleta(Mensagem& m, int conn) {
  if (m.estado == Estado::Incompleta && m.completa()) {
    m.estado = Estado::Pendente;
    mensagemCompleta(m, conn);
  } else {
    salvar(m);
  }
}

void No::mensagemCompleta(Mensagem& m, int conn) {
  uint32_t agora = agoraMs();
  painel_.log("OK %04X %lX>%lX %uB", (unsigned)(m.env.msgId & 0xFFFF), (unsigned long)m.env.remetente,
              (unsigned long)m.env.destino, (unsigned)m.bytes());
  m.proximoReenvioMs = agora + comVariacao(intervaloReenvio(0));
  m.reenvios = 0;
  salvar(m);
  if (conn >= 0) enviarEvento(conn, gatt::EVT_ACEITA, m.env.msgId);

  bool destinoAqui = entregarLocal(m);
  // Destinatário conectado aqui: não precisa espalhar (o ACK vem em seguida).
  if (destinoAqui && !(m.env.flags & flag::Grupo)) return;
  uint8_t ttl = conn >= 0 ? TTL_PADRAO : (m.env.ttl > 0 ? m.env.ttl - 1 : 0);
  if (ttl > 0) enfileirarMensagem(m, ttl, aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS));
}

void No::marcarEntregue(Mensagem& m, bool comAck) {
  m.estado = Estado::Entregue;
  m.blocos.clear();
  m.blocos.shrink_to_fit();
  m.criadaMs = agoraMs();  // o registro de entregue conta 7 dias a partir daqui
  removerDaFila(m.env.msgId);
  tabela_.recalcularBytes();
  salvar(m);
  painel_.log("ENTREGUE %04X", (unsigned)(m.env.msgId & 0xFFFF));
  if (comAck) enviarAck(m.env.msgId, TTL_PADRAO), m.ultimoAckMs = agoraMs();
  for (auto& kv : usuarios_)
    if (kv.second.registrado && kv.second.id == m.env.remetente) enviarEvento(kv.first, gatt::EVT_ENTREGUE, m.env.msgId);
}

void No::receberAck(const Pacote& p) {
  Mensagem* m = tabela_.buscar(p.msgId);
  if (m && m->estado == Estado::Entregue) return;  // ACK já processado
  if (!m) {
    // Não conhecíamos a mensagem: guarda o registro para ignorar cópias futuras.
    Mensagem& r = tabela_.criar(p.msgId, agoraMs());
    r.env.msgId = p.msgId;
    m = &r;
  }
  marcarEntregue(*m, false);
  if (p.ttl > 1) enviarAck(p.msgId, p.ttl - 1);
}

void No::receberNack(const Pacote& p) {
  Mensagem* m = tabela_.buscar(p.msgId);
  if (!m) return;
  if (m->estado == Estado::Entregue) {
    repetirAck(*m);
    return;
  }
  if (!m->emBlocos()) return;
  unsigned n = 0;
  if (bitmapTem(p.bitmap, BIT_NACK_CABECALHO) && m->temCabecalho) {
    enfileirarTx(pacoteCabecalho(*m, 1), m->env.msgId, -1, true, false,
                 aleatorio(100, c_.RESPOSTA_NACK_MAX_MS));
    n++;
  }
  for (size_t i = 0; i < m->blocos.size() && i < MAX_BLOCOS; i++) {
    if (bitmapTem(p.bitmap, i) && m->temBloco(i)) {
      enfileirarTx(pacoteBloco(*m, i, 1), m->env.msgId, i, true, false, aleatorio(100, c_.RESPOSTA_NACK_MAX_MS));
      n++;
    }
  }
  if (n) painel_.log("NACK %04X: envio %u", (unsigned)(p.msgId & 0xFFFF), n);
}

// Um vizinho acabou de (re)transmitir esta mensagem: o nosso reenvio periódico
// pode esperar o próximo ciclo, evitando que todos reenviem a mesma coisa.
void No::adiarReenvio(Mensagem& m) {
  uint32_t agora = agoraMs();
  m.ecoOuvido = true;
  uint32_t intervalo = intervaloReenvio(m.reenvios);
  if ((int32_t)(m.proximoReenvioMs - agora) < (int32_t)(intervalo / 2))
    m.proximoReenvioMs = agora + comVariacao(intervalo);
}

void No::repetirAck(Mensagem& m) {
  if (agoraMs() - m.ultimoAckMs < c_.ACK_REPETIDO_MIN_MS && m.ultimoAckMs) return;
  m.ultimoAckMs = agoraMs();
  enviarAck(m.env.msgId, TTL_PADRAO);
}

// A tabela encheu e esta mensagem vai ser apagada para dar lugar a outra.
void No::descartada(const Mensagem& m) {
  uint32_t id = m.env.msgId;
  pers_.remover(id);
  removerDaFila(id);
  if (m.estado == Estado::Entregue) return;
  painel_.log("SEM ESPACO: apaguei %04X", (unsigned)(id & 0xFFFF));
  // Quem enviou fica sabendo, se ainda estiver ligado a este nó.
  for (auto& kv : usuarios_)
    if (kv.second.registrado && kv.second.id == m.env.remetente && m.origemLocal)
      enviarEvento(kv.first, gatt::EVT_ERRO, id, gatt::ERRO_SEM_ESPACO);
}

// ---------------------------------------------------------------- internet

// Pacotes vindos dos nós de internet de outras regiões entram como se tivessem
// chegado pelo rádio: são guardados, entregues e retransmitidos no LoRa daqui.
void No::processarPonte() {
  if (!ponte_) return;
  uint8_t buf[MAX_PACOTE];
  size_t tam;
  for (int i = 0; i < 8 && ponte_->receber(buf, sizeof buf, tam); i++) {
    Pacote p;
    if (!decodificar(buf, tam, p)) continue;
    // NACK e presença só valem entre vizinhos de rádio.
    if (p.idi == Idi::Nack || p.idi == Idi::Presenca || p.idi == Idi::Resumo || p.ttl == 0) continue;
    contNet_++;
    if (p.idi != Idi::Bloco) painel_.log("NET> %s %04X t%u", nomeIdi(p.idi), (unsigned)(p.msgId & 0xFFFF), p.ttl);
    daPonte_ = true;
    tratarPacote(p, -1);
    daPonte_ = false;
  }
}

// ---------------------------------------------------------------- vizinhos

size_t No::vizinhosAtivos() const {
  uint32_t agora = agoraMs();
  size_t n = 0;
  for (auto& kv : vizinhos_) n += agora - kv.second < c_.VIZINHO_PERDIDO_MS;
  return n;
}

void No::receberPresenca(const Pacote& p) {
  uint32_t agora = agoraMs();
  if (p.msgId == idNo_) return;
  auto it = vizinhos_.find(p.msgId);
  bool novo = it == vizinhos_.end() || agora - it->second >= c_.VIZINHO_PERDIDO_MS;
  if (it == vizinhos_.end() && vizinhos_.size() >= c_.MAX_VIZINHOS) {
    // Tabela cheia: sai o vizinho ouvido há mais tempo.
    auto velho = vizinhos_.begin();
    for (auto v = vizinhos_.begin(); v != vizinhos_.end(); ++v)
      if (agora - v->second > agora - velho->second) velho = v;
    vizinhos_.erase(velho);
  }
  vizinhos_[p.msgId] = agora;
  if (!novo) return;
  painel_.log("VIZINHO %04X %.0fdB", (unsigned)(p.msgId & 0xFFFF), radio_.ultimoRssi());
  // Responde logo com o próprio anúncio, para o vizinho também saber de nós.
  uint32_t logo = agora + aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS);
  if (!passou(logo, proximaPresencaMs_)) proximaPresencaMs_ = logo;
  // Troca de resumos: cada lado manda só o que o outro não tem. Se o vizinho
  // não responder (resumo perdido), vale o plano antigo: reenviar tudo.
  agendarResumo(aleatorio(c_.ANTECIPACAO_ATRASO_MIN_MS, c_.ANTECIPACAO_ATRASO_MAX_MS / 2));
  if (!aguardandoResumo_) {
    aguardandoResumo_ = true;
    limiteResumoMs_ = agora + c_.RESUMO_ESPERA_MS;
  }
}

// Um vizinho apareceu (ou voltou ao alcance): o que está guardado é reenviado em
// seguida, e a contagem de reenvios e de NACKs recomeça.
void No::anteciparReenvios() {
  uint32_t agora = agoraMs();
  if (ultimaAntecipacaoMs_ && agora - ultimaAntecipacaoMs_ < c_.ANTECIPACAO_MIN_MS) return;
  ultimaAntecipacaoMs_ = agora;
  unsigned n = 0;
  for (auto& kv : tabela_.todas()) {
    Mensagem& m = kv.second;
    if (m.estado == Estado::Incompleta) {
      m.nacks = 0;
    } else if (m.estado == Estado::Pendente) {
      uint32_t quando = agora + aleatorio(c_.ANTECIPACAO_ATRASO_MIN_MS, c_.ANTECIPACAO_ATRASO_MAX_MS);
      m.reenvios = 0;
      if (!passou(quando, m.proximoReenvioMs)) m.proximoReenvioMs = quando;
      n++;
    }
  }
  if (n) painel_.log("ANTECIPA %u pendentes", n);
}

void No::enviarPresenca() {
  for (auto& it : filaTx_)
    if (it.controle && it.msgId == idNo_) return;  // o anúncio anterior ainda não saiu
  Pacote p;
  p.idi = Idi::Presenca;
  p.ttl = 1;  // só os vizinhos diretos; nunca é retransmitida
  p.msgId = idNo_;
  // Atraso aleatório: nós que não se ouvem não anunciam (e colidem) no mesmo instante.
  enfileirarTx(serializar(p), idNo_, -1, false, true, aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS));
}

// ---------------------------------------------------------------- sincronização

void No::agendarResumo(uint32_t atrasoMs) {
  uint32_t agora = agoraMs();
  uint32_t quando = agora + atrasoMs;
  // Nunca dois resumos seguidos: quem acabou de mandar espera.
  if (jaEnviouResumo_ && !passou(quando, ultimoResumoMs_ + c_.RESUMO_MIN_MS)) quando = ultimoResumoMs_ + c_.RESUMO_MIN_MS;
  if (resumoAgendado_ && passou(quando, proximoResumoMs_)) return;  // já há um antes
  resumoAgendado_ = true;
  proximoResumoMs_ = quando;
}

// Lista o que este nó tem completo: primeiro as pendentes, depois os registros
// de entregues. Mensagens incompletas ficam de fora (o vizinho manda inteira).
void No::enviarResumo() {
  std::vector<uint32_t> ids;
  size_t nPend = 0;
  for (auto& kv : tabela_.todas())
    if (kv.second.estado == Estado::Pendente) ids.push_back(kv.first), nPend++;
  for (auto& kv : tabela_.todas())
    if (kv.second.estado == Estado::Entregue) ids.push_back(kv.first);
  if (ids.size() > 16 * MAX_IDS_RESUMO) ids.resize(16 * MAX_IDS_RESUMO);
  if (nPend > ids.size()) nPend = ids.size();
  size_t total = ids.empty() ? 1 : (ids.size() + MAX_IDS_RESUMO - 1) / MAX_IDS_RESUMO;
  uint32_t atraso = aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS);
  for (size_t parte = 0; parte < total; parte++) {
    size_t ini = parte * MAX_IDS_RESUMO, fim = std::min(ids.size(), ini + MAX_IDS_RESUMO);
    Bytes corpo;
    for (size_t i = ini; i < fim; i++)
      for (int b = 0; b < 4; b++) corpo.push_back(ids[i] >> (8 * b));
    Pacote p;
    p.idi = Idi::Resumo;
    p.ttl = 1;
    p.msgId = idNo_;
    p.parte = parte;
    p.totalPartes = total;
    p.nPendentes = nPend > ini ? std::min(nPend, fim) - ini : 0;
    p.dados = corpo.data();
    p.tamDados = corpo.size();
    enfileirarTx(serializar(p), idNo_, -2 - (int16_t)parte, false, true, atraso);
  }
  jaEnviouResumo_ = true;
  ultimoResumoMs_ = agoraMs();
  resumoAgendado_ = false;
  painel_.log("RESUMO envio P%u E%u", (unsigned)nPend, (unsigned)(ids.size() - nPend));
}

void No::receberResumo(const Pacote& p) {
  if (p.msgId == idNo_) return;
  uint32_t agora = agoraMs();
  auto v = vizinhos_.find(p.msgId);
  if (v != vizinhos_.end()) v->second = agora;  // também prova que o vizinho está aí
  ResumoParcial& r = resumos_[p.msgId];
  if (r.total != p.totalPartes || agora - r.inicioMs > 30000 || (r.recebidas & (1u << p.parte))) {
    r = ResumoParcial();
    r.total = p.totalPartes;
    r.inicioMs = agora;
  }
  r.recebidas |= 1u << p.parte;
  size_t n = p.tamDados / 4;
  for (size_t i = 0; i < n; i++) (i < p.nPendentes ? r.pendentes : r.entregues).push_back(lerU32(p.dados + 4 * i));
  if (r.recebidas != (r.total >= 16 ? 0xFFFFu : (1u << r.total) - 1)) return;
  ResumoParcial completo = std::move(r);
  resumos_.erase(p.msgId);
  aplicarResumo(p.msgId, completo.pendentes, completo.entregues);
}

void No::aplicarResumo(uint32_t vizinho, std::vector<uint32_t>& pendentes, std::vector<uint32_t>& entregues) {
  uint32_t agora = agoraMs();
  std::sort(pendentes.begin(), pendentes.end());
  std::sort(entregues.begin(), entregues.end());
  unsigned mando = 0, soube = 0;
  bool eleNaoSabe = false;  // tenho como entregue algo que ele ainda guarda
  for (auto& kv : tabela_.todas()) {
    Mensagem& m = kv.second;
    bool elePendente = std::binary_search(pendentes.begin(), pendentes.end(), kv.first);
    bool eleEntregue = std::binary_search(entregues.begin(), entregues.end(), kv.first);
    if (m.estado == Estado::Entregue) {
      eleNaoSabe |= elePendente;
    } else if (eleEntregue) {
      // O destinatário já confirmou e eu não sabia: o resumo vale como ACK.
      bool repassar = m.estado == Estado::Pendente;
      marcarEntregue(m, false);
      if (repassar) enviarAck(kv.first, TTL_PADRAO - 1);
      soube++;
    } else if (m.estado == Estado::Pendente && !elePendente) {
      // Ele não tem esta: vai logo, sem esperar o reenvio periódico.
      uint32_t quando = agora + aleatorio(c_.ANTECIPACAO_ATRASO_MIN_MS, c_.ANTECIPACAO_ATRASO_MAX_MS);
      m.reenvios = 0;
      if (!passou(quando, m.proximoReenvioMs)) m.proximoReenvioMs = quando;
      mando++;
    } else if (m.estado == Estado::Incompleta) {
      m.nacks = 0;  // ele pode ter os blocos que faltam: volta a pedir
    }
  }
  painel_.log("RESUMO de %04X: mando %u, soube de %u entregues", (unsigned)(vizinho & 0xFFFF), mando, soube);
  aguardandoResumo_ = false;
  // Ele precisa do meu resumo para fazer o mesmo (uma vez só: quem acabou de mandar não repete).
  bool mandeiHaPouco = jaEnviouResumo_ && agora - ultimoResumoMs_ < c_.RESUMO_MIN_MS;
  if (!mandeiHaPouco || (eleNaoSabe && !resumoAgendado_)) agendarResumo(aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS));
}

// ---------------------------------------------------------------- transmissão

void No::enfileirarMensagem(const Mensagem& m, uint8_t ttl, uint32_t atrasoMs) {
  std::vector<Bytes> pacotes = m.pacotes(ttl);
  for (size_t i = 0; i < pacotes.size(); i++)
    enfileirarTx(pacotes[i], m.env.msgId, m.emBlocos() ? (int16_t)i - 1 : -1, false, false, atrasoMs);
}

void No::enfileirarTx(const Bytes& dados, uint32_t msgId, int16_t bloco, bool resposta, bool controle,
                      uint32_t atrasoMs) {
  if (dados.empty()) return;
  if (resposta) {
    for (auto& it : filaTx_)
      if (it.msgId == msgId && it.bloco == bloco && !it.controle) return;  // já vai sair
  }
  ItemTx item{dados, agoraMs() + atrasoMs, msgId, bloco, resposta, controle, 0, daPonte_};
  if (!controle) {
    filaTx_.push_back(item);
    return;
  }
  // ACK, NACK, presença e resumo são curtos e perdem o valor se esperarem atrás
  // de uma fila de mensagens: passam na frente dos dados (mas não uns dos outros).
  auto pos = filaTx_.begin();
  while (pos != filaTx_.end() && pos->controle) ++pos;
  filaTx_.insert(pos, item);
}

void No::enviarAck(uint32_t msgId, uint8_t ttl) {
  Pacote p;
  p.idi = Idi::Ack;
  p.ttl = ttl;
  p.msgId = msgId;
  enfileirarTx(serializar(p), msgId, -1, false, true, aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS));
}

void No::enviarNack(Mensagem& m) {
  Pacote p;
  p.idi = Idi::Nack;
  p.ttl = 1;  // só os vizinhos respondem; eles pedem aos vizinhos deles se também faltar
  p.msgId = m.env.msgId;
  if (!m.temCabecalho) bitmapMarcar(p.bitmap, BIT_NACK_CABECALHO);
  size_t limite = m.temCabecalho ? m.nBlocos : m.blocos.size();
  unsigned faltando = 0;
  for (size_t i = 0; i < limite; i++)
    if (!m.temBloco(i)) bitmapMarcar(p.bitmap, i), faltando++;
  m.nacks++;
  m.ultimoNackMs = agoraMs();
  painel_.log("NACK %04X falta %u%s", (unsigned)(m.env.msgId & 0xFFFF), faltando, m.temCabecalho ? "" : "+cab");
  enfileirarTx(serializar(p), m.env.msgId, -1, false, true, aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS));
}

void No::removerDaFila(uint32_t msgId) {
  filaTx_.erase(std::remove_if(filaTx_.begin(), filaTx_.end(),
                               [&](const ItemTx& it) { return it.msgId == msgId && !it.controle; }),
                filaTx_.end());
}

void No::suprimirResposta(uint32_t msgId, int16_t bloco) {
  filaTx_.erase(std::remove_if(filaTx_.begin(), filaTx_.end(),
                               [&](const ItemTx& it) { return it.resposta && it.msgId == msgId && it.bloco == bloco; }),
                filaTx_.end());
}

bool No::naFila(uint32_t msgId) const {
  for (auto& it : filaTx_)
    if (it.msgId == msgId && !it.controle) return true;
  return false;
}

void No::processarFilaTx() {
  if (filaTx_.empty()) return;
  uint32_t agora = agoraMs();
  ItemTx& it = filaTx_.front();
  if (!passou(agora, it.prontoEm)) return;
  if (agora - ultimoTxMs_ < c_.INTERVALO_ENTRE_TX_MS) return;
  if (radio_.ultimoRxMs() && agora - radio_.ultimoRxMs() < c_.SILENCIO_APOS_RX_MS) {
    // Quem ouviu o mesmo pacote também está esperando este silêncio acabar:
    // cada um sai dele num instante diferente, senão todos transmitem juntos.
    it.prontoEm = radio_.ultimoRxMs() + c_.SILENCIO_APOS_RX_MS + aleatorio(0, c_.ATRASO_TX_MAX_MS / 2);
    return;
  }
  if (!radio_.canalLivre() && ++it.tentativas < c_.MAX_TENTATIVAS_CAD) {
    it.prontoEm = agora + aleatorio(100, 500);
    return;
  }
  ItemTx item = std::move(it);
  filaTx_.pop_front();
  if (!filaTx_.empty() && filaTx_.front().msgId != item.msgId && !item.controle) {
    uint32_t pausa = agoraMs() + aleatorio(c_.PAUSA_ENTRE_MSGS_MIN_MS, c_.PAUSA_ENTRE_MSGS_MAX_MS);
    if (!passou(filaTx_.front().prontoEm, pausa)) filaTx_.front().prontoEm = pausa;
  }
  uint32_t duracao;
  bool ok = radio_.transmitir(item.dados.data(), item.dados.size(), duracao);
  ultimoTxMs_ = agoraMs();
  contTx_++;
  Pacote p;
  decodificar(item.dados.data(), item.dados.size(), p);
  // Nó de internet: o que sai no rádio daqui também vai para as outras regiões
  // (menos o que acabou de chegar de lá e as conversas só entre vizinhos).
  // Origem: terminou de transmitir a mensagem; agora espera ouvir alguém repassar.
  if (!item.controle && !item.resposta && c_.ECO_MAX && !naFila(item.msgId)) {
    Mensagem* m = tabela_.buscar(item.msgId);
    if (m && m->origemLocal && m->estado == Estado::Pendente && !m->ecoOuvido) m->ecoAteMs = ultimoTxMs_ + c_.ECO_ESPERA_MS;
  }
  if (ponte_ && ponte_->ligada() && !item.daPonte && !item.resposta && p.idi != Idi::Nack && p.idi != Idi::Presenca && p.idi != Idi::Resumo)
    ponte_->publicar(item.dados.data(), item.dados.size());
  if (p.idi == Idi::Presenca || p.idi == Idi::Resumo) {
    if (!ok) painel_.log("TX %s FALHA", nomeIdi(p.idi));
  } else if (p.idi == Idi::Bloco)
    painel_.log("TX BLK %04X b%u %lums%s", (unsigned)(p.msgId & 0xFFFF), p.bloco, (unsigned long)duracao, ok ? "" : " FALHA");
  else
    painel_.log("TX %s %04X t%u %lums%s", nomeIdi(p.idi), (unsigned)(p.msgId & 0xFFFF), p.ttl, (unsigned long)duracao,
                ok ? "" : " FALHA");
}

// ---------------------------------------------------------------- BLE

void No::processarBle() {
  EventoBle e;
  while (ble_.proximoEvento(e)) {
    switch (e.tipo) {
      case EventoBle::Conectou:
        usuarios_[e.conn] = Usuario();
        painel_.log("BLE conectou (%u)", (unsigned)ble_.conexoes());
        break;
      case EventoBle::Desconectou:
        painel_.log("BLE saiu %lX", (unsigned long)usuarios_[e.conn].id);
        usuarios_.erase(e.conn);
        filaBle_.erase(std::remove_if(filaBle_.begin(), filaBle_.end(),
                                      [&](const ItemBle& it) { return it.conn == e.conn; }),
                       filaBle_.end());
        break;
      case EventoBle::Pacote: {
        Pacote p;
        if (!decodificar(e.dados, e.tam, p)) {
          enviarEvento(e.conn, gatt::EVT_ERRO, 0, gatt::ERRO_PACOTE_INVALIDO);
          break;
        }
        if (p.idi != Idi::Bloco)
          painel_.log("BLE> %s %04X", nomeIdi(p.idi), (unsigned)(p.msgId & 0xFFFF));
        tratarPacote(p, e.conn);
        break;
      }
      case EventoBle::Controle:
        tratarControle(e.conn, e.dados, e.tam);
        break;
    }
  }
}

void No::tratarControle(uint16_t conn, const uint8_t* d, size_t tam) {
  if (tam < 1) return;
  Usuario& u = usuarios_[conn];
  if (d[0] == gatt::CMD_REGISTRAR && tam >= 6) {
    uint8_t n = d[5];
    if (n > gatt::MAX_GRUPOS || tam < 6u + 4u * n || lerU32(d + 1) == 0) {
      enviarEvento(conn, gatt::EVT_ERRO, 0, gatt::ERRO_PACOTE_INVALIDO);
      return;
    }
    u.id = lerU32(d + 1);
    u.grupos.clear();
    for (uint8_t i = 0; i < n; i++) u.grupos.push_back(lerU32(d + 6 + 4 * i));
    u.registrado = true;

    // Entrega o que estava guardado para este usuário (ou para os grupos dele).
    std::vector<Mensagem*> pendentes;
    for (auto& kv : tabela_.todas()) {
      Mensagem& m = kv.second;
      if (m.estado != Estado::Pendente) continue;
      bool grupo = m.env.flags & flag::Grupo;
      if ((!grupo && m.env.destino == u.id) ||
          (grupo && contem(u.grupos, m.env.destino) && m.env.remetente != u.id && !contem(m.entreguesGrupo, u.id)))
        pendentes.push_back(&m);
    }
    painel_.log("REG %lX g%u pend %u", (unsigned long)u.id, n, (unsigned)pendentes.size());
    enviarEvento(conn, gatt::EVT_REGISTRADO, 0, pendentes.size());
    for (Mensagem* m : pendentes) {
      enviarMensagemBle(conn, *m);
      if (m->env.flags & flag::Grupo) m->entreguesGrupo.push_back(u.id), salvar(*m);
    }
  } else if (d[0] == gatt::CMD_CONFIRMAR && tam >= 5) {
    uint32_t id = lerU32(d + 1);
    Mensagem* m = tabela_.buscar(id);
    if (!m || !u.registrado) return;
    // Mensagem de grupo não tem ACK (vários destinatários): expira por tempo.
    if (!(m->env.flags & flag::Grupo) && m->env.destino == u.id && m->estado != Estado::Entregue)
      marcarEntregue(*m, true);
  }
}

bool No::entregarLocal(Mensagem& m) {
  bool destinoAqui = false;
  bool grupo = m.env.flags & flag::Grupo;
  for (auto& kv : usuarios_) {
    Usuario& u = kv.second;
    if (!u.registrado) continue;
    if (!grupo && u.id == m.env.destino) {
      enviarMensagemBle(kv.first, m);
      destinoAqui = true;
    } else if (grupo && contem(u.grupos, m.env.destino) && u.id != m.env.remetente && !contem(m.entreguesGrupo, u.id)) {
      enviarMensagemBle(kv.first, m);
      m.entreguesGrupo.push_back(u.id);
      salvar(m);
    }
  }
  return destinoAqui;
}

void No::enviarMensagemBle(uint16_t conn, const Mensagem& m) {
  painel_.log("BLE< %04X para %lX", (unsigned)(m.env.msgId & 0xFFFF), (unsigned long)usuarios_[conn].id);
  for (auto& pkt : m.pacotes(m.env.ttl)) enviarBle(conn, false, pkt);
}

void No::enviarEvento(uint16_t conn, uint8_t evt, uint32_t msgId, int extra) {
  Bytes b{evt};
  if (evt == gatt::EVT_REGISTRADO) {
    b.push_back(extra < 0 ? 0 : (extra > 255 ? 255 : extra));
  } else {
    if (evt == gatt::EVT_ERRO) b.push_back(extra);
    for (int i = 0; i < 4; i++) b.push_back(msgId >> (8 * i));
  }
  enviarBle(conn, true, b);
}

void No::enviarBle(uint16_t conn, bool controle, const Bytes& dados) { filaBle_.push_back({conn, controle, dados, 0}); }

void No::processarFilaBle() {
  if (filaBle_.empty() || agoraMs() - ultimaNotificacaoMs_ < c_.INTERVALO_NOTIFICACAO_MS) return;
  ItemBle& it = filaBle_.front();
  if (!usuarios_.count(it.conn)) {
    filaBle_.pop_front();
    return;
  }
  bool ok = it.controle ? ble_.notificarControle(it.conn, it.dados.data(), it.dados.size())
                        : ble_.notificarPacote(it.conn, it.dados.data(), it.dados.size());
  ultimaNotificacaoMs_ = agoraMs();
  if (ok) {
    filaBle_.pop_front();
    return;
  }
  // Sem memória na pilha BLE: tenta de novo no próximo ciclo. Se não passa nunca,
  // a conexão travou: derruba, para não segurar a entrega aos outros dispositivos.
  // (O que era para este dispositivo continua guardado e volta no próximo registro.)
  if (++it.falhas < c_.MAX_FALHAS_NOTIFICACAO) return;
  uint16_t conn = it.conn;
  painel_.log("BLE travado: derrubo %lX", (unsigned long)usuarios_[conn].id);
  ble_.desconectar(conn);
  usuarios_.erase(conn);
  filaBle_.erase(std::remove_if(filaBle_.begin(), filaBle_.end(), [&](const ItemBle& i) { return i.conn == conn; }),
                 filaBle_.end());
}

// ---------------------------------------------------------------- manutenção

void No::manterRadio() {
  IRadio::Manutencao r = radio_.manter();
  if (r == IRadio::Manutencao::Nada) return;
  bool falha = r == IRadio::Manutencao::Falha;
  if (falha && !radioEmFalha_) painel_.log("RADIO nao responde");
  if (r == IRadio::Manutencao::Reiniciado || (!falha && radioEmFalha_)) painel_.log("RADIO recuperado");
  radioEmFalha_ = falha;
}

void No::manutencao() {
  uint32_t agora = agoraMs();
  if (passou(agora, proximaPresencaMs_)) {
    proximaPresencaMs_ = agora + comVariacao(c_.PRESENCA_INTERVALO_MS);
    enviarPresenca();
  }
  if (resumoAgendado_ && passou(agora, proximoResumoMs_)) enviarResumo();
  if (aguardandoResumo_ && passou(agora, limiteResumoMs_)) {
    aguardandoResumo_ = false;
    anteciparReenvios();  // o vizinho novo não mandou o resumo dele
  }
  // Rede parada: de tempos em tempos confere com os vizinhos se alguém ficou para trás.
  if (c_.RESUMO_INTERVALO_MS && passou(agora, proximoResumoOciosoMs_)) {
    proximoResumoOciosoMs_ = agora + comVariacao(c_.RESUMO_INTERVALO_MS);
    if (vizinhosAtivos() > 0 && filaTx_.empty()) agendarResumo(0);
  }
  // Evento de desconexão perdido (fila cheia): não sobra usuário fantasma.
  if (ble_.conexoes() == 0 && !usuarios_.empty()) {
    usuarios_.clear();
    filaBle_.clear();
  }
  std::vector<uint32_t> remover;
  for (auto& kv : tabela_.todas()) {
    Mensagem& m = kv.second;
    uint32_t idade = agora - m.criadaMs;
    if (m.estado == Estado::Entregue) {
      if (idade > c_.EXPIRACAO_ENTREGUE_MS) remover.push_back(kv.first);
      continue;
    }
    if (idade > c_.EXPIRACAO_PENDENTE_MS) {
      painel_.log("EXPIROU %04X", (unsigned)(kv.first & 0xFFFF));
      remover.push_back(kv.first);
      continue;
    }
    if (m.estado == Estado::Incompleta) {
      if (agora - m.ultimoRxMs > c_.NACK_ESPERA_MS && m.nacks < c_.NACK_MAX &&
          (m.ultimoNackMs == 0 || agora - m.ultimoNackMs > c_.NACK_ESPERA_MS))
        enviarNack(m);
    } else if (m.ecoAteMs && passou(agora, m.ecoAteMs)) {
      m.ecoAteMs = 0;
      // Ninguém repassou nem confirmou: provavelmente colidiu no primeiro salto.
      if (!m.ecoOuvido && m.repeticoesEco < c_.ECO_MAX && vizinhosAtivos() > 0 && !naFila(m.env.msgId)) {
        m.repeticoesEco++;
        painel_.log("SEM ECO %04X: repito #%u", (unsigned)(kv.first & 0xFFFF), m.repeticoesEco);
        enfileirarMensagem(m, TTL_PADRAO, aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS));
      }
    } else if (passou(agora, m.proximoReenvioMs)) {
      // Reenvio periódico com TTL cheio para alcançar quem perdeu a mensagem.
      m.ecoOuvido = false;
      m.repeticoesEco = 0;
      if (!naFila(m.env.msgId)) {
        painel_.log("REENVIO %04X #%u", (unsigned)(kv.first & 0xFFFF), m.reenvios + 1);
        enfileirarMensagem(m, TTL_PADRAO, aleatorio(c_.ATRASO_TX_MIN_MS, c_.ATRASO_TX_MAX_MS));
      }
      m.reenvios++;
      m.proximoReenvioMs = agora + comVariacao(intervaloReenvio(m.reenvios));
    }
  }
  for (uint32_t id : remover) {
    tabela_.remover(id);
    pers_.remover(id);
    removerDaFila(id);
  }
}

// ---------------------------------------------------------------- display

void No::linhasStatus(std::vector<std::string>& l) {
  char b[48];
  snprintf(b, sizeof b, "%.0fMHz SF%u BW%.0f %ddBm", c_.FREQUENCIA_MHZ, c_.SPREADING_FACTOR,
           c_.LARGURA_BANDA_KHZ, c_.POTENCIA_DBM);
  l.push_back(b);
  snprintf(b, sizeof b, "Msg P%u I%u E%u  %uB", (unsigned)tabela_.contar(Estado::Pendente),
           (unsigned)tabela_.contar(Estado::Incompleta), (unsigned)tabela_.contar(Estado::Entregue),
           (unsigned)tabela_.bytes());
  l.push_back(b);
  snprintf(b, sizeof b, "RX%lu TX%lu CRC%lu fila%u", (unsigned long)contRx_, (unsigned long)contTx_,
           (unsigned long)contCrc_, (unsigned)filaTx_.size());
  l.push_back(b);
  if (ponte_)
    snprintf(b, sizeof b, "RSSI %.0f NET %s %lu", radio_.ultimoRssi(), ponte_->ligada() ? "ok" : "--", (unsigned long)contNet_);
  else
    snprintf(b, sizeof b, "RSSI %.0f SNR %.1f", radio_.ultimoRssi(), radio_.ultimoSnr());
  l.push_back(b);
  int n = snprintf(b, sizeof b, "Viz%u BLE%u:", (unsigned)vizinhosAtivos(), (unsigned)ble_.conexoes());
  for (auto& kv : usuarios_)
    if (kv.second.registrado && n < (int)sizeof b) n += snprintf(b + n, sizeof b - n, " %lX", (unsigned long)kv.second.id);
  l.push_back(b);
}

void No::linhasTabela(std::vector<std::string>& l) {
  if (tabela_.todas().empty()) {
    l.push_back("(vazia)");
    return;
  }
  // As mais recentes primeiro.
  std::vector<const Mensagem*> ms;
  for (auto& kv : tabela_.todas()) ms.push_back(&kv.second);
  std::sort(ms.begin(), ms.end(), [](const Mensagem* a, const Mensagem* b) { return (int32_t)(a->criadaMs - b->criadaMs) > 0; });
  char b[48];
  for (const Mensagem* m : ms) {
    if (l.size() >= 5) break;
    if (m->emBlocos())
      snprintf(b, sizeof b, "%04X %c %lX>%lX %u/%u", (unsigned)(m->env.msgId & 0xFFFF), letraEstado(m->estado),
               (unsigned long)m->env.remetente, (unsigned long)m->env.destino, (unsigned)m->blocosRecebidos(),
               m->nBlocos);
    else
      snprintf(b, sizeof b, "%04X %c %lX>%lX", (unsigned)(m->env.msgId & 0xFFFF), letraEstado(m->estado),
               (unsigned long)m->env.remetente, (unsigned long)m->env.destino);
    l.push_back(b);
  }
}
