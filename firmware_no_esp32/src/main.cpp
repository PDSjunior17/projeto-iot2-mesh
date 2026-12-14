// Firmware do nó da rede LoRa para ESP32 comum + SX1276 (sem display).
// A lógica é a mesma do nó da Heltec (firmware_no): config.ini, BLE, tabela,
// nó de internet. Ver docs/firmware_no.md e docs/configuracao.md.
#include <Arduino.h>
#include <LittleFS.h>
#include <RadioLib.h>
#include <SD.h>
#include <SPI.h>

#include "arquivos_fs.h"
#include "ble_gatt.h"
#include "carga_config.h"
#include "no.h"
#include "persistencia.h"
#include "pinos.h"
#include "ponte_mqtt.h"
#include "radio_sx1276.h"
#include "registro_serial.h"
#include "servidor_ble.h"

using namespace pinos_esp32;

static Config config;  // começa com os padrões; setup() aplica o config.ini
static RegistroSerial registro;
// Rádio e cartão SD no mesmo barramento SPI, cada um com seu CS.
static SPIClass spi(VSPI);
static SX1276 radio(new Module(LORA_NSS, LORA_DIO0, LORA_RST, RADIOLIB_NC, spi));
static RadioSX1276 radioLora(radio, config);
static ServidorBle ble;
static ArquivosFS arquivosSD(SD);
static ArquivosFS arquivosInternos(LittleFS);
static PersistenciaRAM persistenciaRAM;
static PersistenciaArquivos persistenciaSD(arquivosSD, "SD");
static Persistencia* persistencia = &persistenciaRAM;
static bool temCartao = false, temInterna = false;
static OrigemConfig origemConfig = OrigemConfig::Padrao;
static No* no;
static PonteMqtt* ponte = nullptr;

static const char* nomeOrigem(OrigemConfig o) {
  return o == OrigemConfig::Cartao ? "cartao SD" : o == OrigemConfig::Interna ? "memoria interna" : "padrao";
}

static void imprimir(const char* titulo, void (No::*provedor)(std::vector<std::string>&)) {
  std::vector<std::string> linhas;
  (no->*provedor)(linhas);
  Serial.printf("--- %s ---\n", titulo);
  for (auto& l : linhas) Serial.println(l.c_str());
}

void setup() {
  Serial.begin(115200);
  delay(200);
  pinMode(BOTAO, INPUT_PULLUP);
  uint64_t mac = ESP.getEfuseMac();
  uint16_t idCurto = ((mac >> 32) & 0xFF) << 8 | ((mac >> 40) & 0xFF);
  registro.log("Iniciando No %04X (ESP32 + SX1276)", idCurto);

  // Barramento SPI. O CS do rádio fica em nível alto enquanto o cartão inicia.
  pinMode(LORA_NSS, OUTPUT);
  digitalWrite(LORA_NSS, HIGH);
  spi.begin(LORA_SCK, LORA_MISO, LORA_MOSI);

  // Arquivos: cartão SD (se houver) e memória interna.
  // Com fios longos (jumpers) o cartão pode não responder a 10 MHz: tenta mais devagar.
  for (uint32_t hz : {SD_FREQUENCIA_HZ, 4000000u, 1000000u}) {
    temCartao = SD.begin(SD_CS, spi, hz);
    registro.log("SD a %lu kHz: %s", hz / 1000, temCartao ? "ok" : "nao respondeu");
    if (temCartao) break;
    SD.end();
  }
  temInterna = LittleFS.begin(true);  // formata na primeira vez
  if (temCartao) registro.log("Cartao SD %lluMB", SD.cardSize() / (1024ULL * 1024ULL));
  else registro.log("Sem cartao SD");

  // Configuração: cartão > memória interna > padrões do código.
  std::vector<std::string> avisos;
  origemConfig = carregarConfig(temCartao ? &arquivosSD : nullptr, temInterna ? &arquivosInternos : nullptr, config, avisos);
  char nome[24];
  if (config.NOME.empty()) snprintf(nome, sizeof nome, "%04X", idCurto);
  else snprintf(nome, sizeof nome, "%s", config.NOME.c_str());
  registro.ligado = config.LOG_SERIAL;
  registro.log("No %s  config: %s", nome, nomeOrigem(origemConfig));
  for (auto& a : avisos) registro.log("CONFIG %s", a.c_str());

  int s = radioLora.iniciar();
  if (s == RADIOLIB_ERR_NONE)
    registro.log("Radio SX1276 %.1fMHz SF%u BW%.0f %ddBm", config.FREQUENCIA_MHZ, config.SPREADING_FACTOR,
                 config.LARGURA_BANDA_KHZ, radioLora.potenciaUsada());
  else
    registro.log("Radio ERRO %d (confira os pinos em pinos.h)", s);

  if (temCartao && config.GRAVAR_NO_CARTAO) {
    if (persistenciaSD.iniciar()) persistencia = &persistenciaSD;
    else registro.log("Cartao SD ERRO: sem /rede");
  }

  char nomeBle[32];
  snprintf(nomeBle, sizeof nomeBle, "%s%s", redelora::gatt::PREFIXO_NOME, nome);
  registro.log(ble.iniciar(nomeBle, config) ? "BLE %s" : "BLE ERRO %s", nomeBle);

  // ID do nó nos anúncios de presença: os 4 últimos bytes do MAC.
  uint32_t idNo = (uint32_t)(__builtin_bswap64(mac) >> 16);
  no = new No(config, radioLora, ble, *persistencia, registro, idNo);
  no->iniciar();

  if (config.INTERNET) {
    std::vector<uint8_t> pem;
    if (!config.CERTIFICADO.empty()) {
      std::string arq = "/" + config.CERTIFICADO;
      bool achou = (temCartao && arquivosSD.ler(arq, pem)) || (temInterna && arquivosInternos.ler(arq, pem));
      if (!achou) registro.log("NET certificado nao encontrado");
    }
    ponte = new PonteMqtt(config, idNo);
    if (ponte->iniciar(std::string(pem.begin(), pem.end()))) {
      no->definirPonte(ponte);
      registro.log("NET %s rede %s", config.SERVIDOR.c_str(), config.REDE.c_str());
    } else {
      registro.log("NET ERRO ao iniciar");
    }
  }
}

// Diagnóstico das ligações do cartão: manda o CMD0 (GO_IDLE) "na mão" e mostra
// a resposta. 01 = cartão respondeu; FF = ninguém respondeu (DO/MISO, CS ou
// alimentação); 00 = linha MISO presa em nível baixo.
static void testarCartao() {
  digitalWrite(LORA_NSS, HIGH);  // rádio fora do barramento
  pinMode(SD_CS, OUTPUT);
  digitalWrite(SD_CS, HIGH);
  spi.beginTransaction(SPISettings(400000, MSBFIRST, SPI_MODE0));
  for (int i = 0; i < 10; i++) spi.transfer(0xFF);  // 80 clocks com CS alto
  digitalWrite(SD_CS, LOW);
  const uint8_t cmd0[] = {0x40, 0, 0, 0, 0, 0x95};
  for (uint8_t b : cmd0) spi.transfer(b);
  Serial.print("SD teste CMD0 ->");
  uint8_t r = 0xFF;
  for (int i = 0; i < 10; i++) {
    r = spi.transfer(0xFF);
    Serial.printf(" %02X", r);
    if (r != 0xFF) break;
  }
  digitalWrite(SD_CS, HIGH);
  spi.transfer(0xFF);
  spi.endTransaction();
  Serial.println(r == 0x01 ? "  => cartao respondeu (ligacoes ok)"
                 : r == 0xFF ? "  => sem resposta: confira CS(13), DO->19, VCC/GND e o cartao"
                             : "  => resposta estranha: confira DI->27, DO->19 e CLK->5");
}

// Comandos pela serial (115200): os mesmos da Heltec + status e tabela.
static void executar(const String& linha) {
  if (linha.startsWith("perder ")) {
    int n = linha.substring(7).toInt();
    no->descartarProximosBlocos(n);
    registro.log("TESTE: perder %d blocos", n);
  } else if (linha == "sd teste") {
    testarCartao();
  } else if (linha == "status") {
    imprimir("STATUS", &No::linhasStatus);
  } else if (linha == "tabela") {
    imprimir("TABELA", &No::linhasTabela);
  } else if (linha == "config") {
    Serial.printf("# origem: %s\n%s# fim\n", nomeOrigem(origemConfig), gerarConfig(config, true).c_str());
  } else if (linha.startsWith("config+ ")) {
    std::vector<uint8_t> atual;
    arquivosInternos.ler(ARQUIVO_CONFIG, atual);
    String nova = linha.substring(8) + "\n";
    atual.insert(atual.end(), nova.begin(), nova.end());
    bool ok = temInterna && arquivosInternos.escrever(ARQUIVO_CONFIG, atual.data(), atual.size());
    Serial.println(ok ? "OK (reinicie para aplicar)" : "ERRO ao gravar");
  } else if (linha == "config limpar") {
    arquivosInternos.remover(ARQUIVO_CONFIG);
    Serial.println("OK config interna apagada (reinicie para aplicar)");
  } else if (linha == "reiniciar") {
    ESP.restart();
  } else if (linha.length()) {
    Serial.println("Comandos: status | tabela | sd teste | config | config+ <linha> | config limpar | reiniciar | perder <n>");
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

// Botão BOOT: imprime STATUS e TABELA (faz o papel das páginas do OLED).
static void lerBotao() {
  static bool antes = true;
  static uint32_t quando = 0;
  bool agora = digitalRead(BOTAO);
  if (agora != antes && millis() - quando > 50) {
    quando = millis();
    antes = agora;
    if (!agora) {
      imprimir("STATUS", &No::linhasStatus);
      imprimir("TABELA", &No::linhasTabela);
    }
  }
}

void loop() {
  lerSerial();
  lerBotao();
  no->loop();
  const char* estadoNet;
  if (ponte && ponte->estadoMudou(estadoNet)) registro.log("%s", estadoNet);
}
