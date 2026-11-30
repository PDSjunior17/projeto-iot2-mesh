#include "radio_lora.h"


volatile bool RadioLoRa::sinal_ = false;

void IRAM_ATTR RadioLoRa::aoInterromper() { sinal_ = true; }

int RadioLoRa::iniciar() {
  int s = configurar();
  if (s != RADIOLIB_ERR_NONE) return s;
  voltarARecepcao();
  return RADIOLIB_ERR_NONE;
}

int RadioLoRa::configurar() {
  int s = radio_.begin(c_.FREQUENCIA_MHZ, c_.LARGURA_BANDA_KHZ, c_.SPREADING_FACTOR,
                       c_.CODING_RATE, c_.PALAVRA_SINCRONIA, c_.POTENCIA_DBM, c_.PREAMBULO);
  if (s != RADIOLIB_ERR_NONE) return s;
  // CRC-16 do LoRa (já é o padrão do begin(); deixado explícito). Com cabeçalho
  // explícito o receptor sabe que há CRC e o readData() devolve
  // RADIOLIB_ERR_CRC_MISMATCH quando o pacote chega corrompido.
  return radio_.setCRC(2);
}

bool RadioLoRa::voltarARecepcao() {
  sinal_ = false;
  radio_.setDio1Action(aoInterromper);
  ouvindo_ = radio_.startReceive(RADIOLIB_SX126X_RX_TIMEOUT_INF) == RADIOLIB_ERR_NONE;
  ultimoEventoMs_ = millis();
  return ouvindo_;
}

IRadio::Manutencao RadioLoRa::manter() {
  uint32_t agora = millis();
  if (ouvindo_) {
    if (sinal_ || agora - ultimoEventoMs_ < c_.RADIO_REARME_MS) return Manutencao::Nada;
    // Muito tempo sem nada: rearma, mas não no meio de um pacote chegando.
    if (radio_.getRSSI(false) > c_.LIMIAR_CANAL_OCUPADO_DBM) {
      ultimoEventoMs_ = agora - c_.RADIO_REARME_MS + 1000;  // tenta de novo em 1 s
      return Manutencao::Nada;
    }
    if (voltarARecepcao()) return Manutencao::Rearmado;
  }
  // O rádio não voltou a ouvir: tenta de novo e, se não der, reinicia o chip.
  if ((int32_t)(agora - proximaTentativaMs_) < 0) return Manutencao::Nada;
  proximaTentativaMs_ = agora + 1000;
  if (voltarARecepcao()) return Manutencao::Rearmado;
  if (configurar() == RADIOLIB_ERR_NONE && voltarARecepcao()) return Manutencao::Reiniciado;
  return Manutencao::Falha;
}

bool RadioLoRa::receber(uint8_t* buf, size_t cap, size_t& tam, bool& erroCrc) {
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

bool RadioLoRa::canalLivre() {
  if (sinal_) return false;  // chegou algo: deixa o loop ler primeiro
  // Primeiro o RSSI instantâneo (não atrapalha a recepção). Só se o canal
  // parecer quieto fazemos o CAD, que detecta preâmbulos abaixo do ruído.
  if (radio_.getRSSI(false) > c_.LIMIAR_CANAL_OCUPADO_DBM) return false;
  radio_.clearDio1Action();
  int s = radio_.scanChannel();
  voltarARecepcao();
  return s == RADIOLIB_CHANNEL_FREE;
}

bool RadioLoRa::transmitir(const uint8_t* buf, size_t tam, uint32_t& duracaoMs) {
  radio_.clearDio1Action();
  uint32_t t = millis();
  int s = radio_.transmit(buf, tam);
  duracaoMs = millis() - t;
  voltarARecepcao();
  return s == RADIOLIB_ERR_NONE;
}
