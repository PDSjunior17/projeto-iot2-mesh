// O que a lógica do nó precisa do hardware. No ESP32 quem implementa são o
// SX1262 (radio_lora), o NimBLE (servidor_ble), o OLED (painel) e o Wi-Fi
// (ponte_mqtt); no PC, o simulador (lib/simulador).
#pragma once

#include <stddef.h>
#include <stdint.h>

struct EventoBle {
  enum Tipo : uint8_t { Conectou, Desconectou, Pacote, Controle };
  Tipo tipo;
  uint16_t conn;
  uint8_t tam;
  uint8_t dados[160];
};

class IRadio {
 public:
  enum class Manutencao { Nada, Rearmado, Reiniciado, Falha };
  virtual ~IRadio() = default;
  // Se chegou um pacote, copia para `buf` e retorna true.
  // `erroCrc` indica pacote descartado por CRC inválido.
  virtual bool receber(uint8_t* buf, size_t cap, size_t& tam, bool& erroCrc) = 0;
  virtual bool canalLivre() = 0;
  virtual bool transmitir(const uint8_t* buf, size_t tam, uint32_t& duracaoMs) = 0;
  // Chamar no loop: garante que o rádio continua ouvindo.
  virtual Manutencao manter() = 0;
  virtual float ultimoRssi() const = 0;
  virtual float ultimoSnr() const = 0;
  virtual uint32_t ultimoRxMs() const = 0;
};

class IBle {
 public:
  virtual ~IBle() = default;
  virtual bool proximoEvento(EventoBle& e) = 0;
  // Notificação para uma conexão. false = pilha sem memória (tentar depois).
  virtual bool notificarPacote(uint16_t conn, const uint8_t* dados, size_t tam) = 0;
  virtual bool notificarControle(uint16_t conn, const uint8_t* dados, size_t tam) = 0;
  virtual size_t conexoes() const = 0;
  virtual void desconectar(uint16_t conn) = 0;
};

class IRegistro {
 public:
  virtual ~IRegistro() = default;
  virtual void log(const char* fmt, ...) __attribute__((format(printf, 2, 3))) = 0;
};

// Ligação do "nó de internet" com os nós de internet de outras regiões.
// Cada pacote publicado chega a todos os outros nós ligados à mesma rede.
class IPonte {
 public:
  virtual ~IPonte() = default;
  virtual bool ligada() const = 0;
  virtual bool publicar(const uint8_t* pacote, size_t tam) = 0;
  virtual bool receber(uint8_t* buf, size_t cap, size_t& tam) = 0;
};
