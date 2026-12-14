#include "radio_sx1276.h"

#include "pinos.h"

volatile bool RadioSX1276::sinal_ = false;

void IRAM_ATTR RadioSX1276::aoInterromper() { sinal_ = true; }

int RadioSX1276::iniciar() {
  int s = configurar();
  if (s != RADIOLIB_ERR_NONE) return s;
  voltarARecepcao();
  return RADIOLIB_ERR_NONE;
}

int RadioSX1276::configurar() {
  // PA_BOOST: 2..17 dBm, ou 20. O config.ini da Heltec pode pedir até 22.
  potencia_ = c_.POTENCIA_DBM;
  if (potencia_ < 2) potencia_ = 2;
  if (potencia_ > 17 && potencia_ != 20) potencia_ = 17;
  int s = radio_.begin(c_.FREQUENCIA_MHZ, c_.LARGURA_BANDA_KHZ, c_.SPREADING_FACTOR, c_.CODING_RATE,
                       c_.PALAVRA_SINCRONIA, potencia_, c_.PREAMBULO);
  if (s != RADIOLIB_ERR_NONE) return s;
  // Proteção de sobrecorrente do PA: o padrão (100 mA) corta a 17/20 dBm.
  radio_.setCurrentLimit(140);
  // CRC-16 do LoRa: pacote corrompido volta RADIOLIB_ERR_CRC_MISMATCH no readData().
  return radio_.setCRC(true);
}

bool RadioSX1276::voltarARecepcao() {
  sinal_ = false;
  radio_.setDio0Action(aoInterromper, RISING);
  ouvindo_ = radio_.startReceive() == RADIOLIB_ERR_NONE;
  ultimoEventoMs_ = millis();
  return ouvindo_;
}

IRadio::Manutencao RadioSX1276::manter() {
  uint32_t agora = millis();
  if (ouvindo_) {
    if (sinal_ || agora - ultimoEventoMs_ < c_.RADIO_REARME_MS) return Manutencao::Nada;
    // Muito tempo sem nada: rearma, mas não no meio de um pacote chegando.
    if (radio_.getRSSI(false, true) > c_.LIMIAR_CANAL_OCUPADO_DBM) {
      ultimoEventoMs_ = agora - c_.RADIO_REARME_MS + 1000;
      return Manutencao::Nada;
    }
    if (voltarARecepcao()) return Manutencao::Rearmado;
  }
  if ((int32_t)(agora - proximaTentativaMs_) < 0) return Manutencao::Nada;
  proximaTentativaMs_ = agora + 1000;
  if (voltarARecepcao()) return Manutencao::Rearmado;
  if (configurar() == RADIOLIB_ERR_NONE && voltarARecepcao()) return Manutencao::Reiniciado;
  return Manutencao::Falha;
}

bool RadioSX1276::receber(uint8_t* buf, size_t cap, size_t& tam, bool& erroCrc) {
  erroCrc = false;
  if (!sinal_) return false;
  sinal_ = false;
  size_t n = radio_.getPacketLength();
  if (n == 0 || n > cap) {
    voltarARecepcao();
    return false;
  }
  int s = radio_.readData(buf, n);
  ultimoRxMs_ = millis();
  rssi_ = radio_.getRSSI();
  snr_ = radio_.getSNR();
  voltarARecepcao();
  if (s == RADIOLIB_ERR_CRC_MISMATCH) {
    erroCrc = true;
    return false;
  }
  if (s != RADIOLIB_ERR_NONE) return false;
  tam = n;
  return true;
}

bool RadioSX1276::canalLivre() {
  if (sinal_) return false;  // chegou algo: deixa o loop ler primeiro
  // RSSI instantâneo primeiro (o rádio está em recepção contínua).
  if (radio_.getRSSI(false, true) > c_.LIMIAR_CANAL_OCUPADO_DBM) return false;
  // CAD. O scanChannel() do RadioLib espera o DIO1 (CadDetected), que esta
  // placa não liga: espera o CadDone no DIO0 e lê o resultado no registrador.
  radio_.clearDio0Action();
  bool livre = true;
  if (radio_.startChannelScan() == RADIOLIB_ERR_NONE) {
    uint32_t t = millis();
    while (!digitalRead(pinos_esp32::LORA_DIO0) && millis() - t < 300) yield();
    livre = !(radio_.getIrqFlags() & RADIOLIB_SX127X_CLEAR_IRQ_FLAG_CAD_DETECTED);
  }
  voltarARecepcao();
  return livre;
}

bool RadioSX1276::transmitir(const uint8_t* buf, size_t tam, uint32_t& duracaoMs) {
  radio_.clearDio0Action();
  uint32_t t = millis();
  int s = radio_.transmit(buf, tam);
  duracaoMs = millis() - t;
  voltarARecepcao();
  return s == RADIOLIB_ERR_NONE;
}
