// Interface BLE entre o nó (servidor GATT) e o dispositivo do usuário (cliente).
// Ver docs/especificacao_protocolo.md, seção "BLE".
#pragma once

#include <stdint.h>

namespace redelora {
namespace gatt {

constexpr const char* UUID_SERVICO = "6e4c0001-7b3a-4c8e-9f2a-1a2b3c4d5e6f";
// Dispositivo -> nó: um pacote da rede por escrita (com resposta).
constexpr const char* UUID_PACOTE_ENTRADA = "6e4c0002-7b3a-4c8e-9f2a-1a2b3c4d5e6f";
// Nó -> dispositivo: um pacote da rede por notificação.
constexpr const char* UUID_PACOTE_SAIDA = "6e4c0003-7b3a-4c8e-9f2a-1a2b3c4d5e6f";
// Comandos e eventos (escrita + notificação).
constexpr const char* UUID_CONTROLE = "6e4c0004-7b3a-4c8e-9f2a-1a2b3c4d5e6f";

constexpr const char* PREFIXO_NOME = "RL-";  // nome curto para caber no anúncio BLE
constexpr uint16_t MTU = 185;  // precisa ser >= 131 (128 B + 3 B do ATT)
constexpr unsigned MAX_GRUPOS = 8;

// Comandos dispositivo -> nó (primeiro byte da escrita em CONTROLE)
constexpr uint8_t CMD_REGISTRAR = 0x01;  // id(4) n(1) grupos(4*n)
constexpr uint8_t CMD_CONFIRMAR = 0x02;  // msgId(4): mensagem recebida e decodificada

// Eventos nó -> dispositivo (notificação em CONTROLE)
constexpr uint8_t EVT_REGISTRADO = 0x81;  // pendentes(1): quantas serão entregues agora
constexpr uint8_t EVT_ACEITA = 0x82;      // msgId(4): nó recebeu a mensagem inteira e vai transmitir
constexpr uint8_t EVT_ENTREGUE = 0x83;    // msgId(4): chegou o ACK do destinatário
constexpr uint8_t EVT_ERRO = 0x8F;        // codigo(1) msgId(4)

constexpr uint8_t ERRO_NAO_REGISTRADO = 1;
constexpr uint8_t ERRO_PACOTE_INVALIDO = 2;
constexpr uint8_t ERRO_SEM_ESPACO = 3;

}  // namespace gatt
}  // namespace redelora
