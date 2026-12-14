// Ligações físicas do nó ESP32 + SX1276.
#pragma once

#include <stdint.h>

namespace pinos_esp32 {

// Rádio SX1276 (barramento VSPI com pinos remapeados).
constexpr int LORA_SCK = 5;
constexpr int LORA_MISO = 19;
constexpr int LORA_MOSI = 27;
constexpr int LORA_NSS = 18;
constexpr int LORA_RST = 14;
constexpr int LORA_DIO0 = 26;

// Cartão SD (opcional): divide o barramento do rádio (SCK 5, MISO 19, MOSI 27)
// e só tem o CS próprio. GPIO 13 não é pino de boot. Sem cartão, o nó usa a
// memória interna (LittleFS) para o config.ini e a RAM para as mensagens.
constexpr int SD_CS = 13;
constexpr uint32_t SD_FREQUENCIA_HZ = 10000000;

// Botão BOOT: um clique mostra STATUS e TABELA na serial.
constexpr int BOTAO = 0;

}  // namespace pinos_esp32
