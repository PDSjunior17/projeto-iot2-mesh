// Ligações físicas do nó (Heltec WiFi LoRa 32 V3). O que muda sem recompilar
// fica no config.ini; os pinos não, porque o próprio arquivo está no cartão.
#pragma once

#include <stdint.h>

namespace pinos {

// Mini módulo micro SD (Eletrogate H8-003, 3,3 V) num barramento SPI só dele
// (FSPI). O rádio fica no HSPI, GPIO 8 a 14; ver docs/hardware.md.
constexpr int SD_CS = 4;
constexpr int SD_SCK = 5;
constexpr int SD_MOSI = 6;
constexpr int SD_MISO = 7;
constexpr uint32_t SD_FREQUENCIA_HZ = 10000000;

}  // namespace pinos
