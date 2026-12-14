// Configuração do nó. Os valores abaixo são os padrões; o arquivo /config.ini
// (cartão SD ou, sem cartão, memória interna) troca qualquer um deles sem
// recompilar. Formato e explicação de cada chave: docs/configuracao.md.
#pragma once

#include <stddef.h>
#include <stdint.h>

#include <string>
#include <vector>

struct Config {
  // ---- [no] ----
  std::string NOME;            // vazio = 2 últimos bytes do MAC (ex.: "AEA4")
  bool INTERNET = false;       // modo = internet: liga esta rede LoRa a outras pela internet
  bool TELA_LIGADA = true;
  bool LOG_SERIAL = true;
  uint16_t BATERIA_MAH = 1000;  // capacidade da bateria ligada ao conector JST (0 = sem bateria)
  uint16_t CONSUMO_MA = 0;      // consumo médio para a estimativa de autonomia (0 = estimado pelo nó)

  // ---- [radio] (Brasil: 902-907,5 e 915-928 MHz) ----
  // 500 kHz de banda enquadra o LoRa como "modulação digital" (Ato 14448 da
  // Anatel, item 10.3), que dispensa o salto de frequência. Com 125 ou 250 kHz
  // o salto seria obrigatório. Ver docs/regulamentacao.md.
  float FREQUENCIA_MHZ = 917.0;
  float LARGURA_BANDA_KHZ = 500.0;
  uint8_t SPREADING_FACTOR = 10;
  uint8_t CODING_RATE = 5;           // 4/5
  int8_t POTENCIA_DBM = 2;           // bancada; até 22 dBm com antena
  uint8_t PALAVRA_SINCRONIA = 0x12;  // rede privada (LoRaWAN usa 0x34)
  uint16_t PREAMBULO = 8;

  // ---- [acesso] (acesso ao meio) ----
  uint32_t ATRASO_TX_MIN_MS = 100;   // atraso aleatório antes de transmitir/retransmitir
  uint32_t ATRASO_TX_MAX_MS = 1200;
  uint32_t INTERVALO_ENTRE_TX_MS = 30;       // folga entre pacotes da mesma mensagem
  uint32_t PAUSA_ENTRE_MSGS_MIN_MS = 2000;   // deixa os vizinhos retransmitirem a anterior
  uint32_t PAUSA_ENTRE_MSGS_MAX_MS = 3500;
  uint32_t SILENCIO_APOS_RX_MS = 500;        // não transmite logo após ouvir alguém
  uint8_t MAX_TENTATIVAS_CAD = 8;            // canal ocupado: tenta de novo depois
  float LIMIAR_CANAL_OCUPADO_DBM = -100.0;   // RSSI acima disso = alguém transmitindo
  uint32_t RADIO_REARME_MS = 90000;          // sem eventos: rearma a recepção

  // ---- [mensagens] ----
  uint32_t EXPIRACAO_PENDENTE_MS = 72UL * 3600 * 1000;      // não entregue: 72 h
  uint32_t EXPIRACAO_ENTREGUE_MS = 7UL * 24 * 3600 * 1000;  // registro de entregue: 7 dias
  std::vector<uint32_t> REENVIOS_MS = {2 * 60000UL, 10 * 60000UL, 30 * 60000UL};
  uint32_t REENVIO_DEPOIS_MS = 2UL * 3600 * 1000;
  uint8_t VARIACAO_REENVIO_PCT = 20;  // ±20% para os nós não reenviarem juntos
  uint32_t NACK_ESPERA_MS = 5000;     // sem blocos novos -> NACK
  uint8_t NACK_MAX = 3;
  uint32_t RESPOSTA_NACK_MAX_MS = 1500;  // atraso aleatório da resposta (supressão)
  uint32_t ACK_REPETIDO_MIN_MS = 60000;  // reenvio de ACK para cópia atrasada
  uint32_t INTERVALO_MANUTENCAO_MS = 1000;
  // Eco: o nó de origem espera ouvir um vizinho repassar (ou o ACK). Sem isso, repete logo,
  // em vez de esperar o primeiro reenvio periódico.
  uint32_t ECO_ESPERA_MS = 12000;
  uint8_t ECO_MAX = 2;  // repetições por falta de eco (0 = desligado)

  // ---- [vizinhos] ----
  uint32_t PRESENCA_INTERVALO_MS = 20000;  // anúncio de presença (IDI 6), ±20%
  uint32_t VIZINHO_PERDIDO_MS = 60000;     // sem ouvir por este tempo = saiu do alcance
  size_t MAX_VIZINHOS = 16;
  uint32_t ANTECIPACAO_MIN_MS = 30000;     // vizinho no limite do alcance não gera rajadas
  uint32_t ANTECIPACAO_ATRASO_MIN_MS = 1000;
  uint32_t ANTECIPACAO_ATRASO_MAX_MS = 8000;
  // Sincronização (IDI 7): os nós trocam a lista de IDs que têm e só mandam o que falta ao outro.
  uint32_t RESUMO_INTERVALO_MS = 30UL * 60000;  // com a rede parada, repete a cada 30 min (0 = nunca)
  uint32_t RESUMO_ESPERA_MS = 20000;   // vizinho novo não respondeu com o resumo: reenvia tudo
  uint32_t RESUMO_MIN_MS = 10000;      // intervalo mínimo entre dois resumos deste nó

  // ---- [memoria] ----
  size_t MAX_MENSAGENS = 96;            // inclui registros de entregues
  size_t MAX_BYTES_DADOS = 48 * 1024;
  bool GRAVAR_NO_CARTAO = true;         // guarda as mensagens no cartão SD, se houver

  // ---- [ble] ----
  uint8_t MAX_CONEXOES_BLE = 3;
  int8_t POTENCIA_BLE_DBM = 9;
  uint32_t INTERVALO_NOTIFICACAO_MS = 15;
  uint16_t MAX_FALHAS_NOTIFICACAO = 200;  // ~3 s travado: derruba a conexão

  // ---- [wifi] e [internet] (só no modo internet) ----
  std::string WIFI_SSID;
  std::string WIFI_SENHA;
  std::string SERVIDOR;          // endereço do broker MQTT
  uint16_t PORTA = 8883;
  bool TLS = true;
  std::string USUARIO;
  std::string SENHA;
  std::string REDE = "publica";  // nós com o mesmo nome de rede trocam pacotes entre si
  std::string CERTIFICADO;       // arquivo .pem da CA no cartão (vazio = não confere o servidor)
};

// Lê o texto de um config.ini sobre `c` (que já deve ter os padrões). Chaves
// desconhecidas e valores inválidos não interrompem a leitura: viram avisos e
// o padrão é mantido. Retorna quantas chaves foram aplicadas.
size_t lerConfig(const std::string& texto, Config& c, std::vector<std::string>& avisos);

// Texto de um config.ini comentado com os valores de `c` (gravado no cartão
// quando ele ainda não tem o arquivo).
// Com `ocultarSenhas`, as senhas saem como ******** (para mostrar na serial).
std::string gerarConfig(const Config& c, bool ocultarSenhas = false);
