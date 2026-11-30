#ifndef ARDUINO

#include "simulador.h"

#include <math.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <algorithm>

#include "carga_config.h"
#include "plataforma.h"

namespace {
uint32_t g_relogio = 0;
uint64_t g_estado = 88172645463325252ull;

uint32_t proximoAleatorio() {  // xorshift64*: mesma sequência para a mesma semente
  g_estado ^= g_estado >> 12;
  g_estado ^= g_estado << 25;
  g_estado ^= g_estado >> 27;
  return (uint32_t)((g_estado * 2685821657736338717ull) >> 32);
}

bool passou(uint32_t agora, uint32_t instante) { return (int32_t)(agora - instante) >= 0; }
}  // namespace

namespace redelora {
uint32_t agoraMs() { return g_relogio; }
uint32_t aleatorio32() { return proximoAleatorio(); }
}  // namespace redelora

namespace sim {

uint32_t agora() { return g_relogio; }
double sorteio() { return proximoAleatorio() / 4294967296.0; }

// ---------------------------------------------------------------- registro

void RegistroSim::log(const char* fmt, ...) {
  char buf[160];
  va_list args;
  va_start(args, fmt);
  vsnprintf(buf, sizeof buf, fmt, args);
  va_end(args);
  linhas.push_back(buf);
  if (imprimir) {
    uint32_t s = g_relogio / 1000;
    printf("[%03lu:%02lu:%02lu.%03lu] %-6s %s\n", (unsigned long)(s / 3600), (unsigned long)((s / 60) % 60),
           (unsigned long)(s % 60), (unsigned long)(g_relogio % 1000), nome.c_str(), buf);
  }
}

size_t RegistroSim::contar(const std::string& trecho) const {
  size_t n = 0;
  for (auto& l : linhas) n += l.find(trecho) != std::string::npos;
  return n;
}

// ---------------------------------------------------------------- arquivos

bool ArquivosMem::ler(const std::string& caminho, Bytes& dados) {
  auto it = arquivos.find(caminho);
  if (falhar || it == arquivos.end()) return false;
  dados = it->second;
  return true;
}

bool ArquivosMem::escrever(const std::string& caminho, const uint8_t* dados, size_t tam) {
  if (falhar) return false;
  arquivos[caminho] = Bytes(dados, dados + tam);
  escritas++;
  return true;
}

bool ArquivosMem::remover(const std::string& caminho) { return !falhar && arquivos.erase(caminho) > 0; }

bool ArquivosMem::renomear(const std::string& de, const std::string& para) {
  auto it = arquivos.find(de);
  if (falhar || it == arquivos.end()) return false;
  arquivos[para] = it->second;
  arquivos.erase(de);
  return true;
}

bool ArquivosMem::criarDiretorio(const std::string&) { return !falhar; }

void ArquivosMem::listar(const std::string& diretorio, std::vector<std::string>& nomes) {
  if (falhar) return;
  std::string prefixo = diretorio + "/";
  for (auto& kv : arquivos)
    if (kv.first.compare(0, prefixo.size(), prefixo) == 0 && kv.first.find('/', prefixo.size()) == std::string::npos)
      nomes.push_back(kv.first.substr(prefixo.size()));
}

void ArquivosMem::escreverTexto(const std::string& caminho, const std::string& texto) {
  arquivos[caminho] = Bytes(texto.begin(), texto.end());
}

std::string ArquivosMem::lerTexto(const std::string& caminho) {
  auto it = arquivos.find(caminho);
  return it == arquivos.end() ? "" : std::string(it->second.begin(), it->second.end());
}

// ---------------------------------------------------------------- internet

PonteSim::PonteSim(Internet& net, std::string rede) : net_(net), rede_(std::move(rede)) { net_.pontes_.push_back(this); }

PonteSim::~PonteSim() {
  auto& v = net_.pontes_;
  v.erase(std::remove(v.begin(), v.end(), this), v.end());
}

bool PonteSim::publicar(const uint8_t* pacote, size_t tam) {
  if (!ligada()) return false;
  net_.publicados++;
  for (PonteSim* p : net_.pontes_)
    if (p != this && p->wifi && p->rede_ == rede_) p->entrada_.emplace_back(pacote, pacote + tam);
  return true;
}

bool PonteSim::receber(uint8_t* buf, size_t cap, size_t& tam) {
  if (!ligada() || entrada_.empty()) return false;
  Bytes b = std::move(entrada_.front());
  entrada_.pop_front();
  if (b.size() > cap) return false;
  memcpy(buf, b.data(), b.size());
  tam = b.size();
  return true;
}

// ---------------------------------------------------------------- rádio

bool RadioSim::receber(uint8_t* buf, size_t cap, size_t& tam, bool& erroCrc) {
  erroCrc = false;
  if (chegadas.empty()) return false;
  Chegada c = std::move(chegadas.front());
  chegadas.pop_front();
  ultimoRx_ = g_relogio;
  if (c.corrompido) {
    erroCrc = true;
    return false;
  }
  if (c.dados.size() > cap) return false;
  memcpy(buf, c.dados.data(), c.dados.size());
  tam = c.dados.size();
  return true;
}

bool RadioSim::canalLivre() { return rede_.canalLivre(no_.indice); }

bool RadioSim::transmitir(const uint8_t* buf, size_t tam, uint32_t& duracaoMs) {
  duracaoMs = rede_.transmitir(no_.indice, buf, tam);
  transmitidos++;
  return true;
}

// ---------------------------------------------------------------- BLE

void BleSim::evento(EventoBle::Tipo tipo, uint16_t conn, const uint8_t* dados, size_t tam) {
  EventoBle e;
  e.tipo = tipo;
  e.conn = conn;
  e.tam = tam > sizeof e.dados ? sizeof e.dados : tam;
  if (dados && e.tam) memcpy(e.dados, dados, e.tam);
  eventos_.push_back(e);
}

bool BleSim::proximoEvento(EventoBle& e) {
  if (eventos_.empty()) return false;
  e = eventos_.front();
  eventos_.pop_front();
  return true;
}

bool BleSim::notificar(uint16_t conn, bool controle, const uint8_t* dados, size_t tam) {
  if (travado) return false;
  auto it = conns_.find(conn);
  if (it == conns_.end()) return false;
  it->second->entrada_.emplace_back(controle, Bytes(dados, dados + tam));
  return true;
}

void BleSim::desconectar(uint16_t conn) {
  auto it = conns_.find(conn);
  if (it == conns_.end()) return;
  UsuarioSim* u = it->second;
  conns_.erase(it);
  u->caiu();
  evento(EventoBle::Desconectou, conn, nullptr, 0);
}

// ---------------------------------------------------------------- usuário

UsuarioSim::UsuarioSim(uint32_t id) : cliente(*this) {
  cliente.definirId(id);
  cliente.aoReceberMensagem([this](const redelora::MensagemRecebida& m) { recebidas.push_back(m); });
  cliente.aoAceitar([this](uint32_t id) { aceitas.push_back(id); });
  cliente.aoEntregar([this](uint32_t id) { entregues.push_back(id); });
  cliente.aoRegistrar([this](uint8_t n) { registros.push_back(n); });
  cliente.aoErro([this](uint8_t c, uint32_t id) { erros.emplace_back(c, id); });
}

bool UsuarioSim::conectar(NoSim& no) {
  desconectar();
  if (!no.ligado() || no.ble.conns_.size() >= no.config.MAX_CONEXOES_BLE) return false;
  no_ = &no;
  conn_ = no.ble.proxima_++;
  no.ble.conns_[conn_] = this;
  no.ble.evento(EventoBle::Conectou, conn_, nullptr, 0);
  return cliente.registrar();
}

void UsuarioSim::desconectar() {
  if (!no_) return;
  no_->ble.conns_.erase(conn_);
  no_->ble.evento(EventoBle::Desconectou, conn_, nullptr, 0);
  caiu();
}

void UsuarioSim::caiu() {
  no_ = nullptr;
  entrada_.clear();
}

bool UsuarioSim::escreverPacote(const uint8_t* dados, size_t tam) {
  if (!no_) return false;
  no_->ble.evento(EventoBle::Pacote, conn_, dados, tam);
  return true;
}

bool UsuarioSim::escreverControle(const uint8_t* dados, size_t tam) {
  if (!no_) return false;
  if (!confirmar && tam && dados[0] == 0x02) return true;  // CONFIRMAR engolido
  no_->ble.evento(EventoBle::Controle, conn_, dados, tam);
  return true;
}

void UsuarioSim::processar() {
  while (!entrada_.empty()) {
    auto item = std::move(entrada_.front());
    entrada_.pop_front();
    if (item.first) cliente.notificacaoControle(item.second.data(), item.second.size());
    else cliente.notificacaoPacote(item.second.data(), item.second.size());
  }
  cliente.manter();
}

bool UsuarioSim::recebeu(const std::string& texto) const {
  for (auto& m : recebidas)
    if (m.texto() == texto) return true;
  return false;
}
bool UsuarioSim::entregue(uint32_t id) const { return std::find(entregues.begin(), entregues.end(), id) != entregues.end(); }
bool UsuarioSim::aceita(uint32_t id) const { return std::find(aceitas.begin(), aceitas.end(), id) != aceitas.end(); }
bool UsuarioSim::erro(uint8_t codigo, uint32_t id) const {
  return std::find(erros.begin(), erros.end(), std::make_pair(codigo, id)) != erros.end();
}

// ---------------------------------------------------------------- nó

NoSim::NoSim(Rede& rede, int i, uint32_t idNo, const Config& c)
    : configBase(c), config(c), radio(rede, *this), indice(i), id(idNo), rede_(rede) {
  char nome[16];
  snprintf(nome, sizeof nome, "No%04X", (unsigned)(id & 0xFFFF));
  log.nome = nome;
  log.imprimir = getenv("SIM_LOG") != nullptr;
}

NoSim::~NoSim() { desligar(); }

void NoSim::ligar() {
  if (no_) return;
  config = configBase;
  avisosConfig.clear();
  if (comCartao) carregarConfig(&cartao, nullptr, config, avisosConfig);
  for (auto& a : avisosConfig) log.log("CONFIG %s", a.c_str());
  if (comCartao && config.GRAVAR_NO_CARTAO) pers_.reset(new PersistenciaArquivos(cartao));
  else pers_.reset(new PersistenciaRAM());
  if (!pers_->iniciar()) {
    log.log("Cartao SD ERRO");
    pers_.reset(new PersistenciaRAM());
  }
  no_.reset(new No(config, radio, ble, *pers_, log, id));
  if (config.INTERNET && internet) {
    ponte_.reset(new PonteSim(*internet, config.REDE));
    no_->definirPonte(ponte_.get());
  }
  no_->iniciar();
}

void NoSim::desligar() {
  if (!no_) return;
  while (!ble.conns_.empty()) {
    UsuarioSim* u = ble.conns_.begin()->second;
    ble.conns_.erase(ble.conns_.begin());
    u->caiu();
  }
  ble.eventos_.clear();
  radio.chegadas.clear();
  no_.reset();
  ponte_.reset();
  pers_.reset();
  transmitindo_ = false;
}

// ---------------------------------------------------------------- rede

Rede::Rede(uint32_t semente, uint32_t relogioInicial) {
  g_relogio = relogioInicial;
  g_estado = 88172645463325252ull ^ ((uint64_t)semente * 0x9E3779B97F4A7C15ull);
  for (int i = 0; i < 8; i++) proximoAleatorio();
}

Rede::~Rede() {
  usuarios.clear();
  nos.clear();
}

NoSim& Rede::criarNo(const Config& config) {
  int i = nos.size();
  nos.emplace_back(new NoSim(*this, i, 0xA0000001u + i * 0x0101u, config));
  for (auto& linha : alcance_) linha.push_back(false);
  alcance_.emplace_back(nos.size(), false);
  nos.back()->ligar();
  return *nos.back();
}

UsuarioSim& Rede::criarUsuario(uint32_t id) {
  usuarios.emplace_back(new UsuarioSim(id));
  return *usuarios.back();
}

void Rede::alcance(NoSim& a, NoSim& b, bool ouve) { alcance_[a.indice][b.indice] = alcance_[b.indice][a.indice] = ouve; }

void Rede::alcanceTotal(bool ouve) {
  for (size_t i = 0; i < nos.size(); i++)
    for (size_t j = 0; j < nos.size(); j++) alcance_[i][j] = ouve && i != j;
}

void Rede::emLinha() {
  alcanceTotal(false);
  for (size_t i = 0; i + 1 < nos.size(); i++) alcance(*nos[i], *nos[i + 1]);
}

bool Rede::mesmoCanal(int a, int b) const {
  const Config& x = nos[a]->config;
  const Config& y = nos[b]->config;
  return x.FREQUENCIA_MHZ == y.FREQUENCIA_MHZ && x.LARGURA_BANDA_KHZ == y.LARGURA_BANDA_KHZ &&
         x.SPREADING_FACTOR == y.SPREADING_FACTOR && x.PALAVRA_SINCRONIA == y.PALAVRA_SINCRONIA;
}

bool Rede::ouve(int de, int para) const { return de != para && alcance_[de][para] && nos[para]->ligado(); }

// Fórmula do tempo no ar do LoRa (Semtech AN1200.13), cabeçalho explícito e CRC.
uint32_t Rede::tempoNoAr(const Config& c, size_t tam) const {
  double sf = c.SPREADING_FACTOR, bw = c.LARGURA_BANDA_KHZ * 1000.0;
  double tSimbolo = pow(2.0, sf) / bw;
  double de = (sf >= 11 && c.LARGURA_BANDA_KHZ <= 125) ? 1 : 0;
  double n = ceil((8.0 * tam - 4 * sf + 28 + 16) / (4 * (sf - 2 * de))) * c.CODING_RATE;
  double simbolos = c.PREAMBULO + 4.25 + 8 + (n > 0 ? n : 0);
  return (uint32_t)ceil(simbolos * tSimbolo * 1000.0);
}

uint32_t Rede::transmitir(int origem, const uint8_t* dados, size_t tam) {
  uint32_t dur = tempoNoAr(nos[origem]->config, tam);
  noAr_.push_back({origem, g_relogio, g_relogio + dur, Bytes(dados, dados + tam), false});
  nos[origem]->ocupadoAte_ = g_relogio + dur;
  nos[origem]->transmitindo_ = true;
  transmissoes++;
  return dur;
}

bool Rede::canalLivre(int no) const {
  for (auto& t : noAr_)
    if (!t.entregue && ouve(t.origem, no) && mesmoCanal(t.origem, no)) return false;
  return true;
}

// Entrega as transmissões que terminaram, a quem as ouviu sem colisão.
void Rede::resolver() {
  for (auto& t : noAr_) {
    if (t.entregue || !passou(g_relogio, t.fim)) continue;
    t.entregue = true;
    for (size_t j = 0; j < nos.size(); j++) {
      if (!ouve(t.origem, j) || !mesmoCanal(t.origem, j)) continue;
      bool colidiu = false;
      for (auto& o : noAr_) {
        if (&o == &t) continue;
        bool sobrepoe = (int32_t)(o.inicio - t.fim) < 0 && (int32_t)(t.inicio - o.fim) < 0;
        // O receptor estava transmitindo, ou ouviu outra transmissão ao mesmo tempo.
        if (sobrepoe && (o.origem == (int)j || (ouve(o.origem, j) && mesmoCanal(o.origem, j)))) colidiu = true;
      }
      if (colidiu) {
        colisoes++;
        if (nos[j]->ligado()) nos[j]->radio.chegadas.push_back({{}, true});
        continue;
      }
      if (perda > 0 && sorteio() < perda) {
        perdidos++;
        continue;
      }
      nos[j]->radio.chegadas.push_back({t.dados, false});
    }
  }
  // Guarda as já entregues só enquanto ainda podem colidir com alguma no ar.
  noAr_.erase(std::remove_if(noAr_.begin(), noAr_.end(),
                             [&](const Transmissao& t) { return t.entregue && (int32_t)(g_relogio - t.fim) > 5000; }),
              noAr_.end());
}

void Rede::passo() {
  g_relogio += passoMs;
  resolver();
  for (auto& n : nos) {
    if (!n->ligado()) continue;
    if (n->transmitindo_) {
      if (!passou(g_relogio, n->ocupadoAte_)) continue;  // transmit() do firmware é bloqueante
      n->transmitindo_ = false;
    }
    n->no_->loop();
  }
  for (auto& u : usuarios) u->processar();
}

void Rede::avancar(uint32_t ms) {
  for (uint32_t t = 0; t < ms; t += passoMs) passo();
}

bool Rede::ate(const std::function<bool()>& condicao, uint32_t limiteMs) {
  for (uint32_t t = 0; t < limiteMs; t += passoMs) {
    if (condicao()) return true;
    passo();
  }
  return condicao();
}

}  // namespace sim

#endif  // ARDUINO
