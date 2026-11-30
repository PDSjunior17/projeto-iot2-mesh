// Servidor GATT do nó (NimBLE). Os callbacks do BLE rodam em outra tarefa do
// FreeRTOS, então eles só colocam eventos numa fila; o loop() processa.
#pragma once

#include <NimBLEDevice.h>

#include <stddef.h>
#include <stdint.h>

#include "configuracao.h"
#include "interfaces.h"

class ServidorBle : public IBle {
 public:
  // `nome` completo do dispositivo (ex.: RL-Casa); o anúncio leva os 8 primeiros caracteres.
  bool iniciar(const char* nome, const Config& config);
  bool proximoEvento(EventoBle& e) override;
  // Notificação para uma conexão específica. Retorna false se a pilha BLE
  // estiver sem memória (tentar de novo depois).
  bool notificarPacote(uint16_t conn, const uint8_t* dados, size_t tam) override;
  bool notificarControle(uint16_t conn, const uint8_t* dados, size_t tam) override;
  size_t conexoes() const override;
  uint16_t mtu(uint16_t conn) const;
  void desconectar(uint16_t conn) override;

  // Usado pelos callbacks.
  void publicar(EventoBle::Tipo tipo, uint16_t conn, const uint8_t* dados, size_t tam);
  void conectou(uint16_t conn);

 private:
  bool notificar(NimBLECharacteristic* c, uint16_t conn, const uint8_t* dados, size_t tam);

  QueueHandle_t fila_ = nullptr;
  uint8_t maxConexoes_ = 3;
  NimBLEServer* servidor_ = nullptr;
  NimBLECharacteristic* entrada_ = nullptr;
  NimBLECharacteristic* saida_ = nullptr;
  NimBLECharacteristic* controle_ = nullptr;
};
