// Relógio e números aleatórios, para o mesmo código rodar no ESP32 e no PC.
// No ESP32 vêm de millis() e esp_random(); no PC (testes e simulador) quem
// liga o programa define as duas funções (relógio virtual, sorteio com semente).
#pragma once

#include <stdint.h>

namespace redelora {

uint32_t agoraMs();      // milissegundos desde o boot (dá a volta em 49 dias)
uint32_t aleatorio32();  // 32 bits aleatórios

}  // namespace redelora
