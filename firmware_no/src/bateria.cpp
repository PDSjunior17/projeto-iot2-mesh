#include "bateria.h"

#include <math.h>
#include <stdio.h>

namespace {

constexpr int PINO_ADC = 1;        // VBAT pelo divisor 390k/100k
constexpr int PINO_CONTROLE = 37;  // ADC_Ctrl: liga o divisor só durante a leitura
constexpr float DIVISOR = 4.9f;    // (390 + 100) / 100
constexpr uint32_t INTERVALO_MS = 10000;
constexpr float V_USB = 4.12f;     // acima disso o carregador está segurando a tensão

// Curva de descarga medida de uma Li-Po (biblioteca heltec_unofficial, ropg):
// tensão em 1/256 entre 3,04 e 4,26 V para cada 1% do tempo de descarga.
constexpr float V_MIN = 3.04f, V_MAX = 4.26f;
const uint8_t CURVA[100] = {
    254, 242, 230, 227, 223, 219, 215, 213, 210, 207, 206, 202, 202, 200, 200, 199, 198, 198, 196, 196,
    195, 195, 194, 192, 191, 188, 187, 185, 185, 185, 183, 182, 180, 179, 178, 175, 175, 174, 172, 171,
    170, 169, 168, 166, 166, 165, 165, 164, 161, 161, 159, 158, 158, 157, 156, 155, 151, 148, 147, 145,
    143, 142, 140, 140, 136, 132, 130, 130, 129, 126, 125, 124, 121, 120, 118, 116, 115, 114, 112, 112,
    110, 110, 108, 106, 106, 104, 102, 101, 99,  97,  94,  90,  81,  80,  76,  73,  66,  52,  32,  7};

}  // namespace

int Bateria::porcentagemDe(float v) {
  const float passo = (V_MAX - V_MIN) / 256;
  for (int n = 0; n < 100; n++)
    if (v > V_MIN + passo * CURVA[n]) return 100 - n;
  return 0;
}

void Bateria::iniciar(uint16_t capacidadeMah, uint16_t consumoMa, uint16_t consumoPadraoMa) {
  capacidade_ = capacidadeMah;
  consumoCfg_ = consumoMa;
  consumoPadrao_ = consumoPadraoMa;
  if (!ativa()) return;
  analogReadResolution(12);
  analogSetPinAttenuation(PINO_ADC, ADC_11db);
  float v = ler();
  tensao_ = v;
  for (auto& h : historico_) h = v;
  ultimaLeitura_ = ultimoMinuto_ = millis();
  ultimaLeitura_ -= INTERVALO_MS;  // processa já no primeiro loop()
}

float Bateria::ler() {
  // Na V3.2 o divisor liga com ADC_Ctrl em nível alto; na V3.1, em nível baixo.
  // Lê nos dois e fica com a maior tensão (a outra sai perto de zero ou de 3,3 V/4,9).
  float melhor = 0;
  for (int nivel = 0; nivel < 2; nivel++) {
    pinMode(PINO_CONTROLE, OUTPUT);
    digitalWrite(PINO_CONTROLE, nivel ? HIGH : LOW);
    delay(5);
    uint32_t soma = 0;
    for (int i = 0; i < 8; i++) soma += analogReadMilliVolts(PINO_ADC);
    float v = soma / 8.0f / 1000.0f * DIVISOR;
    if (v > melhor) melhor = v;
  }
  pinMode(PINO_CONTROLE, INPUT);
  bruta_ = melhor;
  return melhor;
}

void Bateria::loop() {
  if (!ativa()) return;
  uint32_t agora = millis();
  if (agora - ultimaLeitura_ < INTERVALO_MS) return;
  ultimaLeitura_ = agora;

  float v = ler();
  tensao_ = tensao_ * 0.7f + v * 0.3f;  // média móvel: o rádio transmitindo derruba a tensão por instantes
  if (agora - ultimoMinuto_ >= 60000) {
    ultimoMinuto_ = agora;
    for (int i = 5; i > 0; i--) historico_[i] = historico_[i - 1];
    historico_[0] = tensao_;
    if (amostrasHist_ < 6) amostrasHist_++;
  }

  // Tendência em mV/min sobre a janela disponível (até 5 min). Carregando, a
  // tensão sobe uns 2 a 5 mV/min; na bateria, com ~100 mA, cai 1 a 2 mV/min.
  // Limiares diferentes para entrar e sair de cada estado evitam pisca-pisca.
  Estado antes = estado_;
  int n = amostrasHist_ < 5 ? amostrasHist_ : 5;
  float mvMin = n > 0 ? (tensao_ - historico_[n]) * 1000.0f / n : 0;
  if (tensao_ < 2.5f || tensao_ > 4.6f) estado_ = SEM_BATERIA;
  else if (tensao_ >= V_USB) estado_ = NO_USB;
  else if (n < 3) estado_ = antes == SEM_BATERIA ? AVALIANDO : antes;
  else if (antes == NO_USB) estado_ = mvMin < -0.4f ? NA_BATERIA : NO_USB;
  else if (antes == NA_BATERIA) estado_ = mvMin > 1.0f ? NO_USB : NA_BATERIA;
  else estado_ = mvMin > 0.5f ? NO_USB : NA_BATERIA;
  tendencia_ = mvMin;
  pct_ = porcentagemDe(tensao_);

  // Consumo medido pela queda da carga, só enquanto está na bateria.
  if (estado_ != NA_BATERIA) {
    pctInicio_ = -1;
  } else if (antes != NA_BATERIA || pctInicio_ < 0) {
    pctInicio_ = pct_;
    inicioDescarga_ = agora;
  } else {
    float horas = (agora - inicioDescarga_) / 3600000.0f;
    int queda = pctInicio_ - pct_;
    if (horas >= 0.5f && queda >= 3) {
      float ma = queda / 100.0f * capacidade_ / horas;
      if (ma >= 20 && ma <= 1000) medidoMa_ = medidoMa_ > 0 ? medidoMa_ * 0.5f + ma * 0.5f : ma;
    }
  }
}

float Bateria::consumoMa() const {
  if (consumoCfg_ > 0) return consumoCfg_;
  if (medidoMa_ > 0) return medidoMa_;
  return consumoPadrao_;
}

int Bateria::minutosRestantes() const {
  if (estado_ != NA_BATERIA) return -1;
  return (int)lroundf(pct_ / 100.0f * capacidade_ / consumoMa() * 60.0f);
}

std::string Bateria::textoCurto() const {
  char b[20];
  if (estado_ == SEM_BATERIA) return "USB";
  if (estado_ == AVALIANDO) {
    snprintf(b, sizeof b, "%d%%", pct_);
    return b;
  }
  if (estado_ == NO_USB) {
    snprintf(b, sizeof b, "USB %d%%", pct_);
    return b;
  }
  int m = minutosRestantes();
  if (m >= 600) snprintf(b, sizeof b, "%d%% %dh", pct_, m / 60);
  else if (m >= 60) snprintf(b, sizeof b, "%d%% %dh%02d", pct_, m / 60, m % 60);
  else snprintf(b, sizeof b, "%d%% %dmin", pct_, m);
  return b;
}

std::string Bateria::relatorio() const {
  if (!ativa()) return "bateria: desligada (bateria_mah = 0)";
  char b[240];
  const char* est = estado_ == NA_BATERIA  ? "na bateria"
                    : estado_ == NO_USB    ? "no USB (carregando ou carregada)"
                    : estado_ == AVALIANDO ? "avaliando (3 min)"
                                           : "sem bateria";
  int m = minutosRestantes();
  char resto[40] = "-";
  if (m >= 0) snprintf(resto, sizeof resto, "%dh%02d", m / 60, m % 60);
  snprintf(b, sizeof b, "bateria: %.3f V (ultima %.3f V, %+.1f mV/min) | %d%% | %s | %u mAh | consumo %.0f mA (%s) | restante %s",
           tensao_, bruta_, tendencia_, pct_, est, capacidade_, consumoMa(),
           consumoCfg_ ? "config.ini" : medidoMa_ > 0 ? "medido" : "estimado", resto);
  return b;
}
