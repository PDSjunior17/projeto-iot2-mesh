// Teste rápido da cadeia inteira com um sensor infravermelho (obstáculo ou chama,
// módulo de 3 pinos: VCC, GND, OUT).
//
//   sensor ─ ESP32 ──BLE──▶ nó ~~LoRa~~▶ nó de internet ══MQTT══▶ receptor ──▶ Firestore ◀── site
//
// Manda "ir=<0|1>;det=<detecções>;T=<temperatura do chip>" para a central:
//   - a cada INTERVALO_S segundos;
//   - logo que o sensor muda de estado (no máximo uma vez a cada 10 s, para não
//     ocupar o rádio LoRa à toa).
// Aceita os mesmos comandos do estacao_sensor (ler, status, led on/off, intervalo <s>),
// então os botões do site funcionam.
//
// Não altera o Estacao.h (o contrato da estação real): é só um exemplo de teste.
// Precisa de um nó em `modo = internet` ligado e perto, e do receptor no ar.
#include <Preferences.h>
#include <RedeLoRa.h>

#include <deque>

// ---- Ajuste aqui ----
const uint32_t ID_ESTACAO = 0x000000E7;  // ID de teste (E5 = simulador, E6 = estação real)
const uint32_t ID_CENTRAL = 0x000000C0;  // ID do receptor (ID_RECEPTOR no .env)
const uint32_t INTERVALO_S = 60;
const int PINO_SENSOR = 4;               // GPIO onde está o OUT do sensor (confira na placa)
const bool SENSOR_ATIVO_EM_BAIXO = true; // a maioria dos módulos vai a 0 V quando detecta
const int PINO_LED = 2;                  // LED da placa ESP32 DevKit (comando "led on/off")
const uint32_t MIN_ENTRE_EVENTOS_MS = 10000;
const uint32_t FILTRO_MS = 200;          // ignora oscilações mais curtas que isso
const size_t MAX_FILA = 20;

ClienteRedeLoRa rede;
Preferences memoria;
std::deque<String> fila;  // leituras e respostas esperando o nó

uint32_t intervaloMs = INTERVALO_S * 1000;
uint32_t ultimaLeituraMs = 0, ultimoEventoMs = 0, mudouBrutoMs = 0;
uint32_t enviadas = 0, entregues = 0, deteccoes = 0;
bool comecou = false, ledLigado = false;
bool estadoIr = false, estadoBruto = false, eventoPendente = false;

bool lerIr() {
  bool nivel = digitalRead(PINO_SENSOR) == HIGH;
  return SENSOR_ATIVO_EM_BAIXO ? !nivel : nivel;
}

String textoDaLeitura() {
  char b[64];
  snprintf(b, sizeof b, "ir=%d;det=%lu;T=%.1f", estadoIr ? 1 : 0, (unsigned long)deteccoes, temperatureRead());
  return String(b);
}

void enfileirar(const String& texto) {
  if (fila.size() >= MAX_FILA) fila.pop_front();
  fila.push_back(texto);
}

// Os mesmos comandos e respostas do Estacao.h.
String executar(const String& comando) {
  if (comando == "ler") return textoDaLeitura();
  if (comando == "led on" || comando == "led off") {
    ledLigado = comando == "led on";
    digitalWrite(PINO_LED, ledLigado ? HIGH : LOW);
    return ledLigado ? "ok led on" : "ok led off";
  }
  if (comando.startsWith("intervalo ")) {
    long s = comando.substring(10).toInt();
    if (s < 10 || s > 86400) return "erro: intervalo de 10 a 86400";
    intervaloMs = (uint32_t)s * 1000;
    memoria.putUInt("intervalo", (uint32_t)s);
    return "ok intervalo " + String(s);
  }
  if (comando == "status") {
    char b[112];
    snprintf(b, sizeof b, "led=%s;intervalo=%lu;enviadas=%lu;entregues=%lu;ir=%d;det=%lu", ledLigado ? "on" : "off",
             (unsigned long)(intervaloMs / 1000), (unsigned long)enviadas, (unsigned long)entregues, estadoIr ? 1 : 0,
             (unsigned long)deteccoes);
    return String(b);
  }
  return "erro: comando desconhecido";
}

void setup() {
  Serial.begin(115200);
  pinMode(PINO_LED, OUTPUT);
  digitalWrite(PINO_LED, LOW);
  pinMode(PINO_SENSOR, INPUT);  // os módulos já têm resistor na saída
  memoria.begin("estacao_ir");
  intervaloMs = memoria.getUInt("intervalo", INTERVALO_S) * 1000;
  estadoIr = estadoBruto = lerIr();

  rede.iniciar(ID_ESTACAO, "Estacao-IR");
  rede.aoReceberMensagem([](const ClienteRedeLoRa::Mensagem& m) {
    // Só a central manda comandos (sem criptografia o ID pode ser forjado: é só um teste).
    if (m.remetente != ID_CENTRAL || m.grupo || m.ilegivel) return;
    String comando = m.texto();
    comando.trim();
    String resposta = executar(comando);
    Serial.printf("Comando \"%s\" -> \"%s\"\n", comando.c_str(), resposta.c_str());
    enfileirar(resposta);
  });
  rede.aoEntregar([](uint32_t) { entregues++; });
  rede.aoMudarConexao([](bool ok) { Serial.println(ok ? "Conectado ao no" : "Sem no: guardando leituras"); });

  Serial.printf("Estacao IR %08lX -> central %08lX, sensor no GPIO %d (agora: %s), leitura a cada %lu s\n",
                (unsigned long)rede.id(), (unsigned long)ID_CENTRAL, PINO_SENSOR, estadoIr ? "DETECTANDO" : "livre",
                (unsigned long)(intervaloMs / 1000));
  if (!rede.conectar()) Serial.printf("Ainda sem no (%s)\n", rede.ultimoErro().c_str());
}

void loop() {
  rede.loop();
  uint32_t agora = millis();

  // Sensor, com filtro contra oscilação.
  bool bruto = lerIr();
  if (bruto != estadoBruto) {
    estadoBruto = bruto;
    mudouBrutoMs = agora;
  }
  if (bruto != estadoIr && agora - mudouBrutoMs >= FILTRO_MS) {
    estadoIr = bruto;
    if (estadoIr) deteccoes++;
    Serial.printf("Sensor: %s (deteccoes: %lu)\n", estadoIr ? "DETECTOU" : "livre", (unsigned long)deteccoes);
    eventoPendente = true;
  }

  // Mudança de estado: manda já (respeitando o intervalo mínimo entre eventos).
  if (eventoPendente && agora - ultimoEventoMs >= MIN_ENTRE_EVENTOS_MS) {
    eventoPendente = false;
    ultimoEventoMs = agora;
    ultimaLeituraMs = agora;
    comecou = true;
    enfileirar(textoDaLeitura());
  }
  // Leitura periódica.
  if (!comecou || agora - ultimaLeituraMs >= intervaloMs) {
    comecou = true;
    ultimaLeituraMs = agora;
    enfileirar(textoDaLeitura());
  }

  // Sem nó por perto, as mensagens esperam na fila.
  while (rede.conectado() && !fila.empty()) {
    if (!rede.enviarTexto(ID_CENTRAL, fila.front())) break;
    Serial.printf("Enviado: %s\n", fila.front().c_str());
    fila.pop_front();
    enviadas++;
  }

  static uint32_t ultimoStatus = 0;
  if (agora - ultimoStatus > 30000) {
    ultimoStatus = agora;
    Serial.printf("[%lus] enviadas %lu, entregues %lu, na fila %u, sensor %s\n", (unsigned long)(agora / 1000), (unsigned long)enviadas,
                  (unsigned long)entregues, (unsigned)fila.size(), estadoIr ? "DETECTANDO" : "livre");
  }
}
