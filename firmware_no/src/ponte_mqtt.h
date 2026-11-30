// Nó de internet: liga esta rede LoRa às de outras regiões por um servidor MQTT.
//
// Wi-Fi e MQTT rodam numa tarefa própria do FreeRTOS, porque conectar pode
// bloquear por vários segundos e o loop do nó não pode parar de ouvir o rádio.
// A troca com o loop é feita por duas filas.
//
// Tópico: redelora/<rede>/p    Conteúdo: id_do_no(4) + pacote da rede.
// Segurança: usuário e senha do broker, TLS (opcionalmente conferindo o
// certificado do servidor) e, no broker, permissão só para o tópico da rede.
#pragma once

#include <Arduino.h>

#include <string>

#include "configuracao.h"
#include "interfaces.h"

class PonteMqtt : public IPonte {
 public:
  PonteMqtt(const Config& config, uint32_t idNo) : c_(config), idNo_(idNo) {}

  // `certificadoPem`: conteúdo do arquivo [internet] certificado (vazio = não confere o servidor).
  bool iniciar(const std::string& certificadoPem);

  bool ligada() const override { return estado_ == Estado::Ligada; }
  bool publicar(const uint8_t* pacote, size_t tam) override;
  bool receber(uint8_t* buf, size_t cap, size_t& tam) override;

  // Para o log do nó (chamado no loop): true quando o estado mudou.
  bool estadoMudou(const char*& texto);

 private:
  enum class Estado : uint8_t { Parada, SemWifi, SemServidor, Ligada };
  struct Item {
    uint8_t tam;
    uint8_t dados[132];
  };
  static void tarefa(void* self);
  void rodar();
  void aoReceber(const uint8_t* dados, size_t tam);

  const Config& c_;
  uint32_t idNo_;
  std::string certificado_;
  std::string topico_;
  QueueHandle_t saida_ = nullptr, entrada_ = nullptr;
  volatile Estado estado_ = Estado::Parada;
  Estado estadoAvisado_ = Estado::Parada;
  volatile int ultimoErro_ = 0;
};
