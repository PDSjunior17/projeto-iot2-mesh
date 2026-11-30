// Camada de rádio: configura o SX1262, recebe por interrupção, verifica o canal
// (CAD) e transmite. O CRC-16 é do próprio LoRa: pacotes corrompidos são descartados.
#pragma once

#include <RadioLib.h>

#include "configuracao.h"
#include "interfaces.h"

class RadioLoRa : public IRadio {
 public:
  RadioLoRa(SX1262& radio, const Config& config) : radio_(radio), c_(config) {}

  int iniciar();  // retorna o código do RadioLib (0 = ok)

  // Se chegou um pacote, copia para `buf` e retorna true.
  // `erroCrc` indica pacote descartado por CRC inválido.
  bool receber(uint8_t* buf, size_t cap, size_t& tam, bool& erroCrc) override;
  bool canalLivre() override;
  bool transmitir(const uint8_t* buf, size_t tam, uint32_t& duracaoMs) override;

  // Chamar no loop. Garante que o rádio continua ouvindo: se a volta à recepção
  // falhou, ou se não há evento há muito tempo, rearma (e reinicia o chip se
  // preciso). Retorna Rearmado/Reiniciado/Falha quando fez algo.
  Manutencao manter() override;

  float ultimoRssi() const override { return rssi_; }
  float ultimoSnr() const override { return snr_; }
  uint32_t ultimoRxMs() const override { return ultimoRxMs_; }
  uint32_t tempoNoAr(size_t tam) { return radio_.getTimeOnAir(tam) / 1000; }

 private:
  static void IRAM_ATTR aoInterromper();
  bool voltarARecepcao();
  int configurar();

  SX1262& radio_;
  const Config& c_;
  float rssi_ = 0, snr_ = 0;
  uint32_t ultimoRxMs_ = 0;
  uint32_t ultimoEventoMs_ = 0;   // último pacote, transmissão ou rearme
  uint32_t proximaTentativaMs_ = 0;
  bool ouvindo_ = false;          // o último startReceive() deu certo
  static volatile bool sinal_;
};
