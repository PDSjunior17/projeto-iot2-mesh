// Carga da bateria da Heltec V3 e estimativa de autonomia (para o display).
//
// A tensão vem do divisor da placa (VBAT -> 390 kΩ / 100 kΩ -> GPIO 1), ligado
// só durante a leitura pelo GPIO 37 (ADC_Ctrl). A porcentagem sai de uma curva
// de descarga de Li-Po medida (a mesma da biblioteca heltec_unofficial). Não há
// pino que diga se o USB está ligado: o nó deduz pela tensão (o carregador
// segura a bateria perto de 4,2 V) e pela tendência dela nos últimos minutos:
// subindo = carregando no USB; caindo = na bateria. Nos 3 primeiros minutos
// depois de ligar o estado é AVALIANDO e o display mostra só a porcentagem.
//
// Tempo restante = carga (mAh) / consumo (mA). O consumo vem do config.ini
// (consumo_ma) ou de uma estimativa; depois de 30 min na bateria, com queda de
// pelo menos 3 pontos, passa a usar o consumo medido pela própria queda.
// Ver docs/energia.md.
#pragma once

#include <Arduino.h>

#include <string>

class Bateria {
 public:
  enum Estado { SEM_BATERIA, AVALIANDO, NA_BATERIA, NO_USB };

  // capacidadeMah = 0 desliga a medição; consumoMa = 0 usa consumoPadraoMa.
  void iniciar(uint16_t capacidadeMah, uint16_t consumoMa, uint16_t consumoPadraoMa);
  void loop();  // lê a cada 10 s

  bool ativa() const { return capacidade_ > 0; }
  Estado estado() const { return estado_; }
  float tensao() const { return tensao_; }
  int porcentagem() const { return pct_; }
  float consumoMa() const;          // o usado na estimativa
  bool consumoMedido() const { return medidoMa_ > 0; }
  int minutosRestantes() const;     // -1 = sem estimativa (USB ou sem bateria)
  std::string textoCurto() const;   // cabeçalho do display: "87% 9h30", "USB 92%"
  std::string relatorio() const;    // comando "bateria" da serial

  static int porcentagemDe(float v);

 private:
  float ler();

  uint16_t capacidade_ = 0, consumoCfg_ = 0, consumoPadrao_ = 100;
  float tensao_ = 0, bruta_ = 0;
  int pct_ = 0;
  Estado estado_ = AVALIANDO;
  uint32_t ultimaLeitura_ = 0;
  // Tendência: média de 1 min atrás e de 5 min atrás.
  float historico_[6] = {0};
  uint32_t ultimoMinuto_ = 0;
  int amostrasHist_ = 0;
  // Medição do consumo pela queda (só na bateria).
  uint32_t inicioDescarga_ = 0;
  int pctInicio_ = -1;
  float medidoMa_ = 0;
  float tendencia_ = 0;  // mV/min
};
