// Lógica do nó: recebe por BLE e LoRa, guarda, retransmite (flooding com TTL),
// recupera blocos perdidos (NACK), entrega por BLE e propaga a confirmação (ACK).
#pragma once

#include <deque>
#include <map>
#include <string>
#include <vector>

#include "configuracao.h"
#include "interfaces.h"
#include "persistencia.h"
#include "tabela.h"

class No {
 public:
  // `idNo` identifica este nó nos anúncios de presença (não pode ser 0).
  No(const Config& config, IRadio& radio, IBle& ble, Persistencia& pers, IRegistro& registro, uint32_t idNo)
      : c_(config), radio_(radio), ble_(ble), pers_(pers), painel_(registro), idNo_(idNo ? idNo : 1) {}

  // Nó de internet: pacotes também saem e chegam por esta ponte.
  void definirPonte(IPonte* ponte) { ponte_ = ponte; }

  void iniciar();
  void loop();

  // Conteúdo das páginas STATUS e TABELA do display.
  void linhasStatus(std::vector<std::string>& linhas);
  void linhasTabela(std::vector<std::string>& linhas);

  // Para testes e diagnóstico.
  Tabela& tabela() { return tabela_; }
  size_t vizinhosAtivos() const;
  size_t filaTx() const { return filaTx_.size(); }
  uint32_t id() const { return idNo_; }

  // Teste: descarta os próximos `n` blocos recebidos pelo rádio (força o NACK).
  void descartarProximosBlocos(uint8_t n) { descartarBlocos_ = n; }

 private:
  struct Usuario {
    uint32_t id = 0;
    std::vector<uint32_t> grupos;
    bool registrado = false;
  };
  struct ItemTx {
    redelora::Bytes dados;
    uint32_t prontoEm;
    uint32_t msgId;
    int16_t bloco;     // -1 = cabeçalho ou mensagem única
    bool resposta;     // resposta a NACK (pode ser suprimida)
    bool controle;     // ACK/NACK
    uint8_t tentativas;
    bool daPonte;      // veio da internet: não volta para lá
  };
  struct ItemBle {
    uint16_t conn;
    bool controle;
    redelora::Bytes dados;
    uint16_t falhas;
  };

  // Recepção (conn < 0: veio pelo rádio; conn >= 0: veio do dispositivo BLE)
  void processarRadio();
  void tratarPacote(redelora::Pacote p, int conn);
  void receberMensagemUnica(const redelora::Pacote& p, int conn);
  void receberCabecalho(const redelora::Pacote& p, int conn);
  void receberBloco(const redelora::Pacote& p, int conn);
  void receberAck(const redelora::Pacote& p);
  void receberNack(const redelora::Pacote& p);
  void verificarCompleta(Mensagem& m, int conn);
  void mensagemCompleta(Mensagem& m, int conn);
  void marcarEntregue(Mensagem& m, bool comAck);
  void repetirAck(Mensagem& m);
  void adiarReenvio(Mensagem& m);

  // Vizinhos (presença)
  void receberPresenca(const redelora::Pacote& p);
  void enviarPresenca();
  void anteciparReenvios();

  // Sincronização (resumo)
  void agendarResumo(uint32_t atrasoMs);
  void enviarResumo();
  void receberResumo(const redelora::Pacote& p);
  void aplicarResumo(uint32_t vizinho, std::vector<uint32_t>& pendentes, std::vector<uint32_t>& entregues);

  // Transmissão LoRa
  void enfileirarMensagem(const Mensagem& m, uint8_t ttl, uint32_t atrasoMs);
  void enfileirarTx(const redelora::Bytes& dados, uint32_t msgId, int16_t bloco, bool resposta,
                    bool controle, uint32_t atrasoMs);
  void enviarAck(uint32_t msgId, uint8_t ttl);
  void enviarNack(Mensagem& m);
  void removerDaFila(uint32_t msgId);
  void suprimirResposta(uint32_t msgId, int16_t bloco);
  bool naFila(uint32_t msgId) const;
  void processarFilaTx();

  // BLE
  void processarBle();
  void tratarControle(uint16_t conn, const uint8_t* d, size_t tam);
  bool entregarLocal(Mensagem& m);
  void enviarMensagemBle(uint16_t conn, const Mensagem& m);
  void enviarEvento(uint16_t conn, uint8_t evt, uint32_t msgId, int extra = -1);
  void enviarBle(uint16_t conn, bool controle, const redelora::Bytes& dados);
  void processarFilaBle();

  void manutencao();
  void processarPonte();
  void descartada(const Mensagem& m);
  uint32_t comVariacao(uint32_t ms) const;
  uint32_t intervaloReenvio(size_t n) const;
  void manterRadio();
  void salvar(const Mensagem& m) { pers_.salvar(m); }

  const Config& c_;
  IRadio& radio_;
  IBle& ble_;
  Persistencia& pers_;
  IRegistro& painel_;
  IPonte* ponte_ = nullptr;
  Tabela tabela_;
  std::map<uint16_t, Usuario> usuarios_;
  std::deque<ItemTx> filaTx_;
  std::deque<ItemBle> filaBle_;
  uint32_t idNo_;
  std::map<uint32_t, uint32_t> vizinhos_;  // ID do nó -> quando foi ouvido por último
  uint32_t proximaPresencaMs_ = 0, ultimaAntecipacaoMs_ = 0;
  bool radioEmFalha_ = false;
  struct ResumoParcial {  // resumo de um vizinho chegando em partes
    uint8_t total = 0;
    uint16_t recebidas = 0;  // bit i = parte i recebida
    uint32_t inicioMs = 0;
    std::vector<uint32_t> pendentes, entregues;
  };
  std::map<uint32_t, ResumoParcial> resumos_;
  bool resumoAgendado_ = false, jaEnviouResumo_ = false, aguardandoResumo_ = false;
  uint32_t proximoResumoMs_ = 0, ultimoResumoMs_ = 0, limiteResumoMs_ = 0, proximoResumoOciosoMs_ = 0;
  bool daPonte_ = false;  // tratando um pacote que veio da internet
  uint32_t contNet_ = 0;
  uint32_t ultimoTxMs_ = 0, ultimaNotificacaoMs_ = 0, ultimaManutencaoMs_ = 0;
  uint32_t contRx_ = 0, contTx_ = 0, contCrc_ = 0;
  uint8_t descartarBlocos_ = 0;
};
