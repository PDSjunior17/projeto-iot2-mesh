#include "ponte_mqtt.h"

#include <PubSubClient.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <time.h>

#include "protocolo.h"

namespace {
constexpr uint32_t TENTAR_WIFI_MS = 15000;
constexpr uint32_t TENTAR_SERVIDOR_MS = 10000;
}  // namespace

bool PonteMqtt::iniciar(const std::string& certificadoPem) {
  certificado_ = certificadoPem;
  topico_ = "redelora/" + c_.REDE + "/p";
  saida_ = xQueueCreate(24, sizeof(Item));
  entrada_ = xQueueCreate(24, sizeof(Item));
  if (!saida_ || !entrada_) return false;
  estado_ = Estado::SemWifi;
  // Pilha grande por causa do TLS.
  return xTaskCreatePinnedToCore(tarefa, "ponte", 12288, this, 1, nullptr, 0) == pdPASS;
}

bool PonteMqtt::publicar(const uint8_t* pacote, size_t tam) {
  if (!ligada() || tam > redelora::MAX_PACOTE) return false;
  Item it;
  it.tam = tam + 4;
  for (int i = 0; i < 4; i++) it.dados[i] = idNo_ >> (8 * i);
  memcpy(it.dados + 4, pacote, tam);
  return xQueueSend(saida_, &it, 0) == pdTRUE;
}

bool PonteMqtt::receber(uint8_t* buf, size_t cap, size_t& tam) {
  Item it;
  if (!entrada_ || xQueueReceive(entrada_, &it, 0) != pdTRUE) return false;
  if (it.tam > cap) return false;
  memcpy(buf, it.dados, it.tam);
  tam = it.tam;
  return true;
}

bool PonteMqtt::estadoMudou(const char*& texto) {
  Estado e = estado_;
  if (e == estadoAvisado_) return false;
  estadoAvisado_ = e;
  static char buf[40];
  switch (e) {
    case Estado::Ligada: texto = "NET ligada ao servidor"; break;
    case Estado::SemWifi: texto = "NET sem Wi-Fi"; break;
    case Estado::SemServidor:
      snprintf(buf, sizeof buf, "NET sem servidor (%d)", ultimoErro_);
      texto = buf;
      break;
    default: texto = "NET parada"; break;
  }
  return true;
}

void PonteMqtt::aoReceber(const uint8_t* dados, size_t tam) {
  if (tam <= 4 || tam > 4 + redelora::MAX_PACOTE) return;
  uint32_t origem = dados[0] | (dados[1] << 8) | (dados[2] << 16) | ((uint32_t)dados[3] << 24);
  if (origem == idNo_) return;  // o que nós mesmos publicamos
  Item it;
  it.tam = tam - 4;
  memcpy(it.dados, dados + 4, it.tam);
  xQueueSend(entrada_, &it, 0);  // fila cheia: descarta (a rede reenvia depois)
}

void PonteMqtt::tarefa(void* self) { static_cast<PonteMqtt*>(self)->rodar(); }

void PonteMqtt::rodar() {
  WiFiClient claro;
  WiFiClientSecure cifrado;
  PubSubClient mqtt;
  if (c_.TLS) {
    if (certificado_.empty()) cifrado.setInsecure();  // cifra, mas não confere quem é o servidor
    else cifrado.setCACert(certificado_.c_str());
    mqtt.setClient(cifrado);
  } else {
    mqtt.setClient(claro);
  }
  mqtt.setServer(c_.SERVIDOR.c_str(), c_.PORTA);
  mqtt.setBufferSize(256);
  mqtt.setKeepAlive(30);
  mqtt.setSocketTimeout(8);
  mqtt.setCallback([this](char*, uint8_t* dados, unsigned int tam) { aoReceber(dados, tam); });

  char idCliente[24];
  snprintf(idCliente, sizeof idCliente, "rl-%08lx", (unsigned long)idNo_);
  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  uint32_t ultimoWifi = 0, ultimoServidor = 0;
  bool relogioPedido = false, primeira = true;

  for (;;) {
    uint32_t agora = millis();
    if (WiFi.status() != WL_CONNECTED) {
      estado_ = Estado::SemWifi;
      if (primeira || agora - ultimoWifi >= TENTAR_WIFI_MS) {
        primeira = false;
        ultimoWifi = agora;
        WiFi.disconnect();
        WiFi.begin(c_.WIFI_SSID.c_str(), c_.WIFI_SENHA.empty() ? nullptr : c_.WIFI_SENHA.c_str());
      }
      vTaskDelay(pdMS_TO_TICKS(250));
      continue;
    }
    if (!relogioPedido) {
      // Conferir o certificado do servidor exige a data certa.
      configTime(0, 0, "pool.ntp.org", "time.google.com");
      relogioPedido = true;
      if (c_.TLS && !certificado_.empty())
        for (int i = 0; i < 40 && time(nullptr) < 1700000000; i++) vTaskDelay(pdMS_TO_TICKS(250));
    }
    if (!mqtt.connected()) {
      if (estado_ == Estado::Ligada) estado_ = Estado::SemServidor;
      if (ultimoServidor == 0 || agora - ultimoServidor >= TENTAR_SERVIDOR_MS) {
        ultimoServidor = agora ? agora : 1;
        bool ok = c_.USUARIO.empty() ? mqtt.connect(idCliente)
                                     : mqtt.connect(idCliente, c_.USUARIO.c_str(), c_.SENHA.c_str());
        if (ok && mqtt.subscribe(topico_.c_str())) {
          xQueueReset(saida_);
          estado_ = Estado::Ligada;
        } else {
          ultimoErro_ = mqtt.state();
          estado_ = Estado::SemServidor;
          mqtt.disconnect();
        }
      }
      vTaskDelay(pdMS_TO_TICKS(100));
      continue;
    }
    mqtt.loop();
    Item it;
    while (xQueueReceive(saida_, &it, 0) == pdTRUE) mqtt.publish(topico_.c_str(), it.dados, it.tam);
    vTaskDelay(pdMS_TO_TICKS(10));
  }
}
