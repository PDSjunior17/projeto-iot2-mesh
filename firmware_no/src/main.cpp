// Firmware do nó da rede LoRa (Heltec WiFi LoRa 32 V3).
// Ver docs/firmware_no.md e docs/configuracao.md.

// Arduino.h precisa vir antes da biblioteca da Heltec, senão as macros de pinos
// dela conflitam com a definição da placa no PlatformIO.
#include <Arduino.h>
#include <heltec_unofficial.h>

#include <LittleFS.h>
#include <SD.h>
#include <SPI.h>

#include "arquivos_fs.h"
#include "bateria.h"
#include "ble_gatt.h"
#include "carga_config.h"
#include "no.h"
#include "painel.h"
#include "persistencia.h"
#include "pinos.h"
#include "ponte_mqtt.h"
#include "radio_lora.h"
#include "servidor_ble.h"

// A biblioteca da Heltec define `radio`, `display` e `button` no próprio header;
// por isso ela só é incluída aqui e os módulos recebem referências.
static Config config;  // começa com os padrões; setup() aplica o config.ini
static char titulo[32];
static Painel* painel;
static RadioLoRa radioLora(radio, config);
static ServidorBle ble;
// Com a definição de placa do PlatformIO a biblioteca da Heltec põe o rádio no
// barramento HSPI; o cartão SD fica no outro (FSPI). Os dois não podem coincidir.
static SPIClass spiSD(FSPI);
static ArquivosFS arquivosSD(SD);
static ArquivosFS arquivosInternos(LittleFS);
static PersistenciaRAM persistenciaRAM;
static PersistenciaArquivos persistenciaSD(arquivosSD, "SD");
static Persistencia* persistencia = &persistenciaRAM;
static bool temCartao = false, temInterna = false;
static OrigemConfig origemConfig = OrigemConfig::Padrao;
static No* no;
static PonteMqtt* ponte = nullptr;
static Bateria bateria;

static const char* nomeOrigem(OrigemConfig o) {
  return o == OrigemConfig::Cartao ? "cartao SD" : o == OrigemConfig::Interna ? "memoria interna" : "padrao";
}

void setup() {
  // Na V3.1/V3.2 o OLED é alimentado pela saída Vext, que a biblioteca da Heltec
  // só liga na Wireless Stick: sem isto o display fica apagado.
  heltec_ve(true);
  delay(50);
  heltec_setup();
  uint64_t mac = ESP.getEfuseMac();
  uint16_t idCurto = ((mac >> 32) & 0xFF) << 8 | ((mac >> 40) & 0xFF);
  snprintf(titulo, sizeof titulo, "No %04X", idCurto);
  painel = new Painel(display, titulo);
  painel->log("Iniciando %s", titulo);

  // Arquivos: cartão SD (se houver) e memória interna.
  spiSD.begin(pinos::SD_SCK, pinos::SD_MISO, pinos::SD_MOSI, pinos::SD_CS);
  temCartao = SD.begin(pinos::SD_CS, spiSD, pinos::SD_FREQUENCIA_HZ);
  temInterna = LittleFS.begin(true);  // formata na primeira vez
  if (temCartao) painel->log("Cartao SD %lluMB", SD.cardSize() / (1024ULL * 1024ULL));
  else painel->log("Sem cartao SD");

  // Configuração: cartão > memória interna > padrões do código.
  std::vector<std::string> avisos;
  origemConfig = carregarConfig(temCartao ? &arquivosSD : nullptr, temInterna ? &arquivosInternos : nullptr, config, avisos);
  char nome[24];
  if (config.NOME.empty()) snprintf(nome, sizeof nome, "%04X", idCurto);
  else snprintf(nome, sizeof nome, "%s", config.NOME.c_str());
  snprintf(titulo, sizeof titulo, "No %s", nome);
  painel->configurar(config.TELA_LIGADA, config.LOG_SERIAL, titulo);
  painel->log("Config: %s", nomeOrigem(origemConfig));
  for (auto& a : avisos) painel->log("CONFIG %s", a.c_str());

  int s = radioLora.iniciar();
  if (s == RADIOLIB_ERR_NONE)
    painel->log("Radio %.1fMHz SF%u BW%.0f", config.FREQUENCIA_MHZ, config.SPREADING_FACTOR, config.LARGURA_BANDA_KHZ);
  else
    painel->log("Radio ERRO %d", s);

  if (temCartao && config.GRAVAR_NO_CARTAO) {
    if (persistenciaSD.iniciar()) persistencia = &persistenciaSD;
    else painel->log("Cartao SD ERRO: sem /rede");
  }

  char nomeBle[32];
  snprintf(nomeBle, sizeof nomeBle, "%s%s", redelora::gatt::PREFIXO_NOME, nome);
  painel->log(ble.iniciar(nomeBle, config) ? "BLE %s" : "BLE ERRO %s", nomeBle);

  // ID do nó nos anúncios de presença: os 4 últimos bytes do MAC.
  no = new No(config, radioLora, ble, *persistencia, *painel, (uint32_t)(__builtin_bswap64(mac) >> 16));
  painel->definirProvedores([](std::vector<std::string>& l) { no->linhasStatus(l); },
                            [](std::vector<std::string>& l) { no->linhasTabela(l); });

  // Bateria: consumo estimado do nó quando o config.ini não diz (docs/energia.md).
  uint16_t consumoPadrao = (config.INTERNET ? 150 : 100) - (config.TELA_LIGADA ? 0 : 10);
  bateria.iniciar(config.BATERIA_MAH, config.CONSUMO_MA, consumoPadrao);
  if (bateria.ativa()) {
    painel->definirBateria([](std::string& texto, int& carga) {
      texto = bateria.textoCurto();
      carga = bateria.estado() == Bateria::SEM_BATERIA ? -1 : bateria.porcentagem();
    });
  }
  no->iniciar();

  if (config.INTERNET) {
    // Certificado da autoridade do servidor: no cartão ou na memória interna.
    std::vector<uint8_t> pem;
    if (!config.CERTIFICADO.empty()) {
      std::string arq = "/" + config.CERTIFICADO;
      bool achou = (temCartao && arquivosSD.ler(arq, pem)) || (temInterna && arquivosInternos.ler(arq, pem));
      if (!achou) painel->log("NET certificado nao encontrado");
    }
    uint32_t idNo = (uint32_t)(__builtin_bswap64(mac) >> 16);
    ponte = new PonteMqtt(config, idNo);
    if (ponte->iniciar(std::string(pem.begin(), pem.end()))) {
      no->definirPonte(ponte);
      painel->log("NET %s rede %s", config.SERVIDOR.c_str(), config.REDE.c_str());
    } else {
      painel->log("NET ERRO ao iniciar");
    }
  }
}

// Comandos pela serial (115200). Ver docs/configuracao.md.
static void executar(const String& linha) {
  if (linha.startsWith("perder ")) {
    int n = linha.substring(7).toInt();
    no->descartarProximosBlocos(n);
    painel->log("TESTE: perder %d blocos", n);
  } else if (linha == "config") {
    // Mostra o arquivo em uso (ou o que seria gerado com os valores atuais).
    Serial.printf("# origem: %s\n%s# fim\n", nomeOrigem(origemConfig), gerarConfig(config, true).c_str());
  } else if (linha.startsWith("config+ ")) {
    // Acrescenta uma linha ao config.ini da memória interna (vale no próximo reinício).
    std::vector<uint8_t> atual;
    arquivosInternos.ler(ARQUIVO_CONFIG, atual);
    String nova = linha.substring(8) + "\n";
    atual.insert(atual.end(), nova.begin(), nova.end());
    bool ok = temInterna && arquivosInternos.escrever(ARQUIVO_CONFIG, atual.data(), atual.size());
    Serial.println(ok ? "OK (reinicie para aplicar)" : "ERRO ao gravar");
  } else if (linha == "config limpar") {
    arquivosInternos.remover(ARQUIVO_CONFIG);
    Serial.println("OK config interna apagada (reinicie para aplicar)");
  } else if (linha == "bateria") {
    Serial.println(bateria.relatorio().c_str());
  } else if (linha == "reiniciar") {
    ESP.restart();
  } else if (linha.length()) {
    Serial.println("Comandos: config | config+ <linha> | config limpar | bateria | reiniciar | perder <n>");
  }
}

static void lerSerial() {
  static String linha;
  while (Serial.available()) {
    char c = Serial.read();
    if (c != '\n' && c != '\r') {
      if (linha.length() < 200) linha += c;
      continue;
    }
    linha.trim();
    executar(linha);
    linha = "";
  }
}

void loop() {
  heltec_loop();
  lerSerial();
  if (button.isSingleClick()) painel->proximaPagina();
  no->loop();
  bateria.loop();
  const char* estadoNet;
  if (ponte && ponte->estadoMudou(estadoNet)) painel->log("%s", estadoNet);
  painel->atualizar();
}
