// Camada de rádio para o SX1276: mesma interface (IRadio) e mesmo comportamento
// do radio_lora da Heltec (SX1262), com as diferenças do chip:
//  - a interrupção vem do DIO0 (RxDone / TxDone / CadDone), não do DIO1;
//  - a placa não liga o DIO1, então o resultado do CAD é lido no registrador;
//  - potência: PA_BOOST de 2 a 17 dBm (ou 20); acima disso é limitada a 17.
// Com a mesma frequência, BW, SF, CR e palavra de sincronia 0x12, conversa com
// o SX1262 (o RadioLib converte 0x12 para o 0x1424 do SX126x).
#pragma once

#include <RadioLib.h>

#include "configuracao.h"
#include "interfaces.h"

class RadioSX1276 : public IRadio {
 public:
  RadioSX1276(SX1276& radio, const Config& config) : radio_(radio), c_(config) {}

  int iniciar();  // retorna o código do RadioLib (0 = ok)

  bool receber(uint8_t* buf, size_t cap, size_t& tam, bool& erroCrc) override;
  bool canalLivre() override;
  bool transmitir(const uint8_t* buf, size_t tam, uint32_t& duracaoMs) override;
  Manutencao manter() override;

  float ultimoRssi() const override { return rssi_; }
  float ultimoSnr() const override { return snr_; }
  uint32_t ultimoRxMs() const override { return ultimoRxMs_; }
  int8_t potenciaUsada() const { return potencia_; }

 private:
  static void IRAM_ATTR aoInterromper();
  bool voltarARecepcao();
  int configurar();

  SX1276& radio_;
  const Config& c_;
  float rssi_ = 0, snr_ = 0;
  uint32_t ultimoRxMs_ = 0;
  uint32_t ultimoEventoMs_ = 0;
  uint32_t proximaTentativaMs_ = 0;
  int8_t potencia_ = 0;
  bool ouvindo_ = false;
  static volatile bool sinal_;
};
