// Registro do nó sem display: tudo vai para a serial (115200), com o tempo
// desde o boot, no mesmo formato do Painel da Heltec.
#pragma once

#include <Arduino.h>
#include <stdarg.h>

#include "interfaces.h"

class RegistroSerial : public IRegistro {
 public:
  void log(const char* fmt, ...) override __attribute__((format(printf, 2, 3))) {
    if (!ligado) return;
    char buf[128];
    va_list args;
    va_start(args, fmt);
    vsnprintf(buf, sizeof buf, fmt, args);
    va_end(args);
    uint32_t s = millis() / 1000;
    Serial.printf("[%02lu:%02lu:%02lu] %s\n", s / 3600, (s / 60) % 60, s % 60, buf);
  }
  bool ligado = true;  // LOG_SERIAL do config.ini
};
