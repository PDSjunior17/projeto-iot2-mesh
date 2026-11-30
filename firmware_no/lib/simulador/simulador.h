// Simulador da rede no PC: vários nós com a MESMA lógica do firmware (lib/nucleo),
// ligados por um rádio simulado (alcance, tempo no ar, colisões, perdas), com
// dispositivos de usuário que usam o MESMO núcleo da biblioteca Arduino.
// O tempo é virtual: dias de rede passam em segundos de teste.
#pragma once

#ifndef ARDUINO

#include <deque>
#include <functional>
#include <map>
#include <memory>
#include <string>
#include <utility>
#include <vector>

#include "cliente_nucleo.h"
#include "configuracao.h"
#include "interfaces.h"
#include "no.h"
#include "persistencia.h"

namespace sim {

using Bytes = std::vector<uint8_t>;
class Rede;
class NoSim;

class RegistroSim : public IRegistro {
 public:
  void log(const char* fmt, ...) override __attribute__((format(printf, 2, 3)));
  bool contem(const std::string& trecho) const { return contar(trecho) > 0; }
  size_t contar(const std::string& trecho) const;
  std::string nome;
  bool imprimir = false;
  std::vector<std::string> linhas;
};

// "Cartão SD" em memória: continua existindo quando o nó é desligado.
class ArquivosMem : public IArquivos {
 public:
  bool ler(const std::string& caminho, Bytes& dados) override;
  bool escrever(const std::string& caminho, const uint8_t* dados, size_t tam) override;
  bool remover(const std::string& caminho) override;
  bool renomear(const std::string& de, const std::string& para) override;
  bool criarDiretorio(const std::string& caminho) override;
  void listar(const std::string& diretorio, std::vector<std::string>& nomes) override;

  void escreverTexto(const std::string& caminho, const std::string& texto);
  std::string lerTexto(const std::string& caminho);
  std::map<std::string, Bytes> arquivos;
  bool falhar = false;  // cartão com defeito / removido
  size_t escritas = 0;
};

// Servidor (broker) que liga os nós de internet.
class Internet {
 public:
  bool noAr = true;
  size_t publicados = 0;

 private:
  friend class PonteSim;
  std::vector<class PonteSim*> pontes_;
};

class PonteSim : public IPonte {
 public:
  PonteSim(Internet& net, std::string rede);
  ~PonteSim() override;
  bool ligada() const override { return net_.noAr && wifi; }
  bool publicar(const uint8_t* pacote, size_t tam) override;
  bool receber(uint8_t* buf, size_t cap, size_t& tam) override;
  bool wifi = true;

 private:
  Internet& net_;
  std::string rede_;
  std::deque<Bytes> entrada_;
};

class RadioSim : public IRadio {
 public:
  RadioSim(Rede& rede, NoSim& no) : rede_(rede), no_(no) {}
  bool receber(uint8_t* buf, size_t cap, size_t& tam, bool& erroCrc) override;
  bool canalLivre() override;
  bool transmitir(const uint8_t* buf, size_t tam, uint32_t& duracaoMs) override;
  Manutencao manter() override { return Manutencao::Nada; }
  float ultimoRssi() const override { return -60; }
  float ultimoSnr() const override { return 9; }
  uint32_t ultimoRxMs() const override { return ultimoRx_; }

  struct Chegada {
    Bytes dados;
    bool corrompido;
  };
  std::deque<Chegada> chegadas;
  size_t transmitidos = 0;

 private:
  Rede& rede_;
  NoSim& no_;
  uint32_t ultimoRx_ = 0;
};

class UsuarioSim;

class BleSim : public IBle {
 public:
  bool proximoEvento(EventoBle& e) override;
  bool notificarPacote(uint16_t conn, const uint8_t* dados, size_t tam) override { return notificar(conn, false, dados, tam); }
  bool notificarControle(uint16_t conn, const uint8_t* dados, size_t tam) override { return notificar(conn, true, dados, tam); }
  size_t conexoes() const override { return conns_.size(); }
  void desconectar(uint16_t conn) override;

  bool travado = false;  // notificações falham (pilha BLE sem memória)

 private:
  friend class UsuarioSim;
  friend class NoSim;
  bool notificar(uint16_t conn, bool controle, const uint8_t* dados, size_t tam);
  void evento(EventoBle::Tipo tipo, uint16_t conn, const uint8_t* dados, size_t tam);
  std::deque<EventoBle> eventos_;
  std::map<uint16_t, UsuarioSim*> conns_;
  uint16_t proxima_ = 1;
};

class NoSim {
 public:
  NoSim(Rede& rede, int indice, uint32_t id, const Config& config);
  ~NoSim();

  // Liga o nó como o firmware faz: lê /config.ini do cartão (se houver cartão),
  // carrega as mensagens guardadas e começa a rodar.
  void ligar();
  void desligar();  // corta a energia: RAM perdida, cartão preservado
  bool ligado() const { return no_ != nullptr; }
  No& no() { return *no_; }

  Config configBase;   // padrões do firmware (antes do arquivo)
  Config config;       // em uso (depois de ler o arquivo)
  std::vector<std::string> avisosConfig;
  bool comCartao = false;
  ArquivosMem cartao;
  RegistroSim log;
  RadioSim radio;
  BleSim ble;
  Internet* internet = nullptr;  // usado se config.INTERNET
  int indice;
  uint32_t id;

 private:
  friend class Rede;
  friend class RadioSim;
  Rede& rede_;
  std::unique_ptr<Persistencia> pers_;
  std::unique_ptr<PonteSim> ponte_;
  std::unique_ptr<No> no_;
  uint32_t ocupadoAte_ = 0;  // transmitindo: o loop do firmware está parado
  bool transmitindo_ = false;
};

// Dispositivo de usuário (celular ou ESP32) com o núcleo da biblioteca.
class UsuarioSim : private redelora::TransporteCliente {
 public:
  explicit UsuarioSim(uint32_t id);
  bool conectar(NoSim& no);
  void desconectar();
  bool conectado() const { return no_ != nullptr; }
  uint32_t enviar(uint32_t destino, const std::string& texto, bool grupo = false) {
    return cliente.enviarTexto(destino, texto, grupo);
  }
  bool recebeu(const std::string& texto) const;
  bool entregue(uint32_t msgId) const;
  bool aceita(uint32_t msgId) const;
  bool erro(uint8_t codigo, uint32_t msgId) const;

  redelora::NucleoCliente cliente;
  std::vector<redelora::MensagemRecebida> recebidas;
  std::vector<uint32_t> aceitas, entregues;
  std::vector<std::pair<uint8_t, uint32_t>> erros;
  std::vector<uint8_t> registros;  // "pendentes" de cada REGISTRADO
  bool confirmar = true;           // false: recebe mas não confirma (app travado)

 private:
  friend class BleSim;
  friend class NoSim;
  friend class Rede;
  bool ligado() override { return no_ != nullptr; }
  bool escreverPacote(const uint8_t* dados, size_t tam) override;
  bool escreverControle(const uint8_t* dados, size_t tam) override;
  void processar();
  void caiu();

  NoSim* no_ = nullptr;
  uint16_t conn_ = 0;
  std::deque<std::pair<bool, Bytes>> entrada_;
};

class Rede {
 public:
  explicit Rede(uint32_t semente = 1, uint32_t relogioInicial = 0);
  ~Rede();

  NoSim& criarNo(const Config& config = Config());
  UsuarioSim& criarUsuario(uint32_t id);

  // Por padrão ninguém se ouve.
  void alcance(NoSim& a, NoSim& b, bool ouve = true);
  void alcanceTotal(bool ouve = true);
  // Liga em fila: 0-1, 1-2, 2-3...
  void emLinha();

  void passo();
  void avancar(uint32_t ms);
  // Avança até `condicao` valer; false se passar `limiteMs` antes.
  bool ate(const std::function<bool()>& condicao, uint32_t limiteMs);

  uint32_t passoMs = 10;
  double perda = 0;  // probabilidade de um pacote sumir em cada enlace
  size_t transmissoes = 0, colisoes = 0, perdidos = 0;
  std::vector<std::unique_ptr<NoSim>> nos;
  std::vector<std::unique_ptr<UsuarioSim>> usuarios;

 private:
  friend class RadioSim;
  friend class NoSim;
  struct Transmissao {
    int origem;
    uint32_t inicio, fim;
    Bytes dados;
    bool entregue;
  };
  bool ouve(int de, int para) const;
  bool mesmoCanal(int a, int b) const;
  uint32_t tempoNoAr(const Config& c, size_t tam) const;
  uint32_t transmitir(int origem, const uint8_t* dados, size_t tam);
  bool canalLivre(int no) const;
  void resolver();

  std::vector<Transmissao> noAr_;
  std::vector<std::vector<bool>> alcance_;
};

// Relógio virtual (o mesmo que redelora::agoraMs() devolve nos testes).
uint32_t agora();
double sorteio();  // 0..1

}  // namespace sim

#endif  // ARDUINO
