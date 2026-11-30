// Lógica de uma estação remota: manda leituras de tempos em tempos para uma
// "central" e obedece a comandos de texto que só a central pode dar.
//
// Não depende do Arduino nem do Bluetooth: fala com a rede pelo núcleo da
// biblioteca (redelora::NucleoCliente). Por isso a MESMA classe roda no ESP32
// (estacao_sensor.ino) e no simulador do PC (firmware_no/test/test_exemplo_estacao),
// onde ela é testada sem hardware. Use este formato nas suas aplicações.
//
// Comandos (texto, vindos da central):
//   ler             manda uma leitura agora
//   led on|off      liga ou desliga a saída
//   intervalo <s>   muda o intervalo das leituras (10 a 86400 segundos)
//   status          responde com o estado atual
// Respostas e leituras são texto: "T=23.5;U=61.0", "ok led on", "erro: ...".
#pragma once

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include <deque>
#include <functional>
#include <string>

#include "cliente_nucleo.h"
#include "plataforma.h"

class Estacao {
 public:
  struct Leitura {
    float temperatura;
    float umidade;
  };

  // `central`: ID de quem recebe as leituras e pode dar comandos.
  Estacao(redelora::NucleoCliente& rede, uint32_t central) : rede_(rede), central_(central) {
    rede_.aoReceberMensagem([this](const redelora::MensagemRecebida& m) { aoReceber(m); });
    rede_.aoEntregar([this](uint32_t) { entregues_++; });
  }

  // O que é do hardware entra por funções: no ESP32 leem pinos, no teste devolvem valores fixos.
  void aoLer(std::function<Leitura()> f) { ler_ = f; }
  void aoMudarSaida(std::function<void(bool ligada)> f) { saida_ = f; }
  // Chamado quando o intervalo muda, para a aplicação guardar na memória permanente.
  void aoMudarIntervalo(std::function<void(uint32_t segundos)> f) { salvarIntervalo_ = f; }

  void definirIntervalo(uint32_t segundos) { intervaloMs_ = segundos * 1000; }
  uint32_t intervalo() const { return intervaloMs_ / 1000; }
  bool saidaLigada() const { return ligada_; }
  size_t naFila() const { return fila_.size(); }
  uint32_t enviadas() const { return enviadas_; }
  uint32_t entregues() const { return entregues_; }

  // Chamar no loop(), com `conectado` = há um nó ao alcance.
  void loop(bool conectado) {
    uint32_t agora = redelora::agoraMs();
    if (!comecou_ || agora - ultimaLeituraMs_ >= intervaloMs_) {
      comecou_ = true;
      ultimaLeituraMs_ = agora;
      enfileirar(textoDaLeitura());
    }
    // Sem nó por perto as leituras esperam na fila (as mais antigas saem se encher).
    while (conectado && !fila_.empty()) {
      if (!rede_.enviarTexto(central_, fila_.front())) break;
      fila_.pop_front();
      enviadas_++;
    }
  }

 private:
  static constexpr size_t MAX_FILA = 20;

  std::string textoDaLeitura() {
    Leitura l = ler_ ? ler_() : Leitura{0, 0};
    char b[48];
    snprintf(b, sizeof b, "T=%.1f;U=%.1f", l.temperatura, l.umidade);
    return b;
  }

  void enfileirar(const std::string& texto) {
    if (fila_.size() >= MAX_FILA) fila_.pop_front();
    fila_.push_back(texto);
  }

  void aoReceber(const redelora::MensagemRecebida& m) {
    // Só a central manda aqui. Sem criptografia o ID do remetente pode ser forjado;
    // com identidade + contato da central + exigirCriptografia(true), a biblioteca só
    // entrega o que a central cifrou com a chave dela.
    if (m.remetente != central_ || m.grupo || m.ilegivel) return;
    enfileirar(executar(m.texto()));
  }

  std::string executar(const std::string& comando) {
    if (comando == "ler") return textoDaLeitura();
    if (comando == "led on" || comando == "led off") {
      ligada_ = comando == "led on";
      if (saida_) saida_(ligada_);
      return ligada_ ? "ok led on" : "ok led off";
    }
    if (comando.compare(0, 10, "intervalo ") == 0) {
      long s = strtol(comando.c_str() + 10, nullptr, 10);
      if (s < 10 || s > 86400) return "erro: intervalo de 10 a 86400";
      intervaloMs_ = (uint32_t)s * 1000;
      if (salvarIntervalo_) salvarIntervalo_((uint32_t)s);
      return "ok intervalo " + std::to_string(s);
    }
    if (comando == "status") {
      char b[80];
      snprintf(b, sizeof b, "led=%s;intervalo=%lu;enviadas=%lu;entregues=%lu", ligada_ ? "on" : "off",
               (unsigned long)(intervaloMs_ / 1000), (unsigned long)enviadas_, (unsigned long)entregues_);
      return b;
    }
    return "erro: comando desconhecido";
  }

  redelora::NucleoCliente& rede_;
  uint32_t central_;
  std::function<Leitura()> ler_;
  std::function<void(bool)> saida_;
  std::function<void(uint32_t)> salvarIntervalo_;
  std::deque<std::string> fila_;
  uint32_t intervaloMs_ = 300000;  // 5 min
  uint32_t ultimaLeituraMs_ = 0;
  uint32_t enviadas_ = 0, entregues_ = 0;
  bool comecou_ = false, ligada_ = false;
};
