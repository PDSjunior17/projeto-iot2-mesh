// Cliente da rede LoRa para dispositivos de usuário ESP32.
// Conecta a um nó via BLE, envia mensagens (comprime e divide em blocos)
// e recebe as mensagens guardadas para este usuário.
//
// Uso mínimo:
//   ClienteRedeLoRa rede;
//   rede.iniciar(0x1234);                      // meu ID na rede
//   rede.aoReceberMensagem([](const ClienteRedeLoRa::Mensagem& m) { ... });
//   rede.conectar();                           // nó de melhor sinal
//   rede.enviarTexto(0x5678, "ola");
//   loop() { rede.loop(); }                    // também reconecta sozinho
#pragma once

#ifdef ARDUINO

#include <Arduino.h>
#include <NimBLEDevice.h>

#include <functional>

#include "cliente_nucleo.h"

class ClienteRedeLoRa : private redelora::TransporteCliente {
 public:
  struct Mensagem : redelora::MensagemRecebida {
    Mensagem() = default;
    Mensagem(const redelora::MensagemRecebida& m) : redelora::MensagemRecebida(m) {}
    // Conteúdo como texto do Arduino (esconde texto() da base, que é std::string).
    String texto() const { return String((const char*)dados.data(), dados.size()); }
  };

  ClienteRedeLoRa() : nucleo_(*this) {}

  // Inicia o BLE. `meuId` identifica o usuário na rede (4 bytes, diferente de 0).
  bool iniciar(uint32_t meuId, const char* nomeBle = "RedeLoRa-usuario");
  void definirId(uint32_t id) { nucleo_.definirId(id); }
  uint32_t id() const { return nucleo_.id(); }
  bool adicionarGrupo(uint32_t grupo) { return nucleo_.adicionarGrupo(grupo); }  // máximo 8
  void limparGrupos() { nucleo_.limparGrupos(); }

  // Procura nós por `tempoBuscaS` segundos e conecta ao de melhor sinal
  // (ou ao primeiro cujo nome contém `filtroNome`). Já registra o usuário.
  bool conectar(const char* filtroNome = nullptr, uint32_t tempoBuscaS = 5);
  void desconectar();
  bool conectado();
  String nomeNo() const { return nomeNo_; }
  String ultimoErro() const { return ultimoErro_; }  // motivo da última falha de conexão
  bool registrar() { return nucleo_.registrar(); }   // reenvia ID e grupos

  // Se a conexão cair, loop() tenta conectar de novo a cada `intervaloS`
  // segundos (0 = desligado). Ligado por padrão depois do primeiro conectar().
  void reconectarSozinho(uint32_t intervaloS) { intervaloReconexaoMs_ = intervaloS * 1000; }

  // Retornam o msgId (0 = erro: desconectado ou mensagem grande demais).
  uint32_t enviar(uint32_t destino, const uint8_t* dados, size_t tam, bool grupo = false) {
    return nucleo_.enviar(destino, dados, tam, grupo);
  }
  uint32_t enviarTexto(uint32_t destino, const String& texto, bool grupo = false) {
    return nucleo_.enviar(destino, (const uint8_t*)texto.c_str(), texto.length(), grupo);
  }
  // Avisa o destinatário de um arquivo guardado no servidor IPFS (ver arquivo.h e arquivo_http.h).
  uint32_t enviarArquivo(uint32_t destino, const redelora::ReferenciaArquivo& ref, bool grupo = false) {
    return nucleo_.enviarArquivo(destino, ref, grupo);
  }

  void aoReceberMensagem(std::function<void(const Mensagem&)> cb) {
    nucleo_.aoReceberMensagem([cb](const redelora::MensagemRecebida& m) { cb(Mensagem(m)); });
  }
  void aoAceitar(std::function<void(uint32_t msgId)> cb) { nucleo_.aoAceitar(cb); }      // nó vai transmitir
  void aoEntregar(std::function<void(uint32_t msgId)> cb) { nucleo_.aoEntregar(cb); }    // destinatário confirmou
  void aoRegistrar(std::function<void(uint8_t pendentes)> cb) { nucleo_.aoRegistrar(cb); }
  void aoErro(std::function<void(uint8_t codigo, uint32_t msgId)> cb) { nucleo_.aoErro(cb); }
  void aoMudarConexao(std::function<void(bool conectado)> cb) { cbConexao_ = cb; }

  // Chamar no loop(): processa as notificações recebidas do nó e reconecta.
  void loop();

  // Acesso ao núcleo (criptografia, grupos etc.).
  redelora::NucleoCliente& nucleo() { return nucleo_; }

 private:
  struct Notificacao {
    bool controle;
    uint8_t tam;
    uint8_t dados[160];
  };
  void enfileirar(bool controle, const uint8_t* d, size_t tam);
  // TransporteCliente
  bool ligado() override { return conectado(); }
  bool escreverPacote(const uint8_t* dados, size_t tam) override;
  bool escreverControle(const uint8_t* dados, size_t tam) override;

  redelora::NucleoCliente nucleo_;
  NimBLEClient* cliente_ = nullptr;
  NimBLERemoteCharacteristic* entrada_ = nullptr;
  NimBLERemoteCharacteristic* saida_ = nullptr;
  NimBLERemoteCharacteristic* controle_ = nullptr;
  QueueHandle_t fila_ = nullptr;
  String nomeNo_;
  String ultimoErro_;
  String filtro_;
  bool temFiltro_ = false;
  bool estavaConectado_ = false;
  bool querConexao_ = false;
  uint32_t intervaloReconexaoMs_ = 15000;
  uint32_t ultimaTentativaMs_ = 0;
  std::function<void(bool)> cbConexao_;
};

#endif  // ARDUINO
