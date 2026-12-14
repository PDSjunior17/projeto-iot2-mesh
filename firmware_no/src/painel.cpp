#include "painel.h"

#include <stdarg.h>

Painel::Painel(SSD1306Wire& display, const char* titulo) : display_(display), titulo_(titulo) {}

void Painel::log(const char* fmt, ...) {
  char buf[96];
  va_list args;
  va_start(args, fmt);
  vsnprintf(buf, sizeof buf, fmt, args);
  va_end(args);
  uint32_t s = millis() / 1000;
  if (serial_) Serial.printf("[%02lu:%02lu:%02lu] %s\n", s / 3600, (s / 60) % 60, s % 60, buf);
  linhas_.push_back(buf);
  while (linhas_.size() > LINHAS_LOG) linhas_.pop_front();
  if (pagina_ == LOG) sujo_ = true;
}

void Painel::configurar(bool display, bool serial, const char* titulo) {
  serial_ = serial;
  titulo_ = titulo;
  if (display_ligado_ && !display) {
    display_.clear();
    display_.display();
    display_.displayOff();
  }
  display_ligado_ = display;
  sujo_ = true;
}

void Painel::definirProvedores(Provedor status, Provedor tabela) {
  status_ = status;
  tabela_ = tabela;
}

void Painel::proximaPagina() {
  pagina_ = (pagina_ + 1) % TOTAL;
  trocaPagina_ = millis();
  sujo_ = true;
}

void Painel::atualizar() {
  if (!display_ligado_) return;
  uint32_t agora = millis();
  // Status, tabela e bateria mudam sozinhos: redesenha a cada 1 s.
  if (agora - ultimoDesenho_ > 1000) sujo_ = true;
  if (!sujo_ || agora - ultimoDesenho_ < 250) return;
  ultimoDesenho_ = agora;
  sujo_ = false;

  std::vector<std::string> linhas;
  switch (pagina_) {
    case LOG:
      linhas.assign(linhas_.begin(), linhas_.end());
      desenhar("LOG", linhas);
      break;
    case STATUS:
      if (status_) status_(linhas);
      desenhar("STATUS", linhas);
      break;
    case TABELA:
      if (tabela_) tabela_(linhas);
      desenhar("TABELA", linhas);
      break;
  }
}

void Painel::desenhar(const char* nome, const std::vector<std::string>& linhas) {
  display_.clear();
  display_.setFont(ArialMT_Plain_10);
  display_.setTextAlignment(TEXT_ALIGN_LEFT);
  display_.drawString(0, 0, titulo_);
  std::string bat;
  int carga = -1;
  if (bateria_) bateria_(bat, carga);
  display_.setTextAlignment(TEXT_ALIGN_RIGHT);
  if (bat.empty() || millis() - trocaPagina_ < 2000) {
    display_.drawString(127, 0, nome);
  } else {
    int x = 127;
    if (carga >= 0) {
      // Ícone de pilha 13x7 com o nível preenchido.
      x = 127 - 14;
      display_.drawRect(x, 2, 12, 7);
      display_.fillRect(x + 12, 4, 2, 3);
      int w = (carga * 10 + 50) / 100;
      if (w > 0) display_.fillRect(x + 1, 3, w, 5);
      x -= 2;
    }
    display_.drawString(x, 0, bat.c_str());
  }
  display_.setTextAlignment(TEXT_ALIGN_LEFT);
  display_.drawHorizontalLine(0, 12, 128);
  int y = 13;
  for (size_t i = 0; i < linhas.size() && i < LINHAS_LOG; i++, y += 10) display_.drawString(0, y, linhas[i].c_str());
  display_.display();
}
