// Estação de teste com um botão, um sensor de luz (LDR) e um display de 7 segmentos
// (1 dígito, catodo comum).
//
//   botão ─ ESP32 ──BLE──▶ nó de internet ══MQTT══▶ receptor ──▶ Firestore ──▶ site
//   display ◀── ESP32 ◀──BLE── nó ◀══MQTT══ receptor ◀── comando "display <n>" do site
//
// - Cada clique no botão soma 1 em "cont" e manda "cont=<n>;luz=<%>;disp=<d>" para a central
//   (no máximo uma mensagem a cada 2 s; cliques rápidos são somados na mesma).
// - "luz" é a luminosidade de 0 a 100 % (LDR, sem calibração em lux). Mudança de 10 pontos
//   ou mais também manda uma leitura (no máximo uma a cada 5 s).
// - O comando "display <0-9>" mostra o número no display e responde "ok display <n>".
// - O comando "zerar" volta a contagem de cliques a 0 e responde "ok zerar".
// - Também aceita ler, status, led on/off e intervalo <s>, como a estação do contrato.
// Contador e número do display ficam salvos na flash (sobrevivem a reinícios).
//
// Montagem: a do dado eletrônico (~/Downloads/extensao/dado_eletronico), versão ESP32:
//   segmentos a..g nos GPIO 13, 14, 27, 26, 25, 33, 32; COM -> resistor -> GND;
//   botão entre o GPIO 23 e o GND.
// LDR: 3V3 -> LDR -> GPIO 34 -> resistor de 10 kOhm -> GND (mais luz = tensão maior).
#include <Preferences.h>
#include <RedeLoRa.h>

#include <deque>

// ---- Ajuste aqui ----
const uint32_t ID_ESTACAO = 0x000000E8;  // E5 = simulador, E6 = estação real, E7 = infravermelho
const uint32_t ID_CENTRAL = 0x000000C0;  // ID do receptor (ID_RECEPTOR no .env)
const char* NO_PREFERIDO = "";           // "" = qualquer nó da rede (o primeiro que achar); ex.: "RL-E514" fixa um nó
const uint32_t INTERVALO_S = 60;         // leitura periódica, mesmo sem clique
const int PINO_BOTAO = 23;
const int SEGMENTOS[7] = {13, 14, 27, 26, 25, 33, 32};  // a, b, c, d, e, f, g
const int PINO_LUZ = 34;                 // entrada analógica (ADC1), só entrada
const int PINO_LED = 2;                  // LED da placa (comando "led on/off")
const uint32_t MIN_ENTRE_ENVIOS_MS = 2000;
const uint32_t FILTRO_MS = 40;
const int MUDANCA_LUZ = 10;              // pontos de % que disparam uma leitura
const uint32_t MIN_ENTRE_LUZ_MS = 5000;           // trepidação do botão
const size_t MAX_FILA = 20;

// 1 = aceso; colunas a b c d e f g.
const uint8_t DIGITOS[10][7] = {
    {1, 1, 1, 1, 1, 1, 0},  // 0
    {0, 1, 1, 0, 0, 0, 0},  // 1
    {1, 1, 0, 1, 1, 0, 1},  // 2
    {1, 1, 1, 1, 0, 0, 1},  // 3
    {0, 1, 1, 0, 0, 1, 1},  // 4
    {1, 0, 1, 1, 0, 1, 1},  // 5
    {1, 0, 1, 1, 1, 1, 1},  // 6
    {1, 1, 1, 0, 0, 0, 0},  // 7
    {1, 1, 1, 1, 1, 1, 1},  // 8
    {1, 1, 1, 1, 0, 1, 1},  // 9
};

ClienteRedeLoRa rede;
Preferences memoria;
std::deque<String> fila;

uint32_t cliques = 0;
int numeroDisplay = -1;  // -1 = nenhum ainda (mostra um traço)
uint32_t intervaloMs = INTERVALO_S * 1000;
uint32_t ultimaLeituraMs = 0, ultimoEnvioMs = 0, mudouMs = 0;
uint32_t enviadas = 0, entregues = 0;
int luz = 0, luzEnviada = -100;          // % de luminosidade (média) e a última enviada
uint32_t ultimaLuzMs = 0;
bool comecou = false, ledLigado = false, pendente = false;
bool botaoBruto = HIGH, botaoEstavel = HIGH;

void mostrar(int n) {
  for (int i = 0; i < 7; i++) {
    bool aceso = (n >= 0 && n <= 9) ? DIGITOS[n][i] : (i == 6);  // fora de 0-9: traço (g)
    digitalWrite(SEGMENTOS[i], aceso ? HIGH : LOW);
  }
}

// Luminosidade em %: média de 16 leituras em mV (3,3 V = 100 %).
int lerLuz() {
  uint32_t soma = 0;
  for (int i = 0; i < 16; i++) soma += analogReadMilliVolts(PINO_LUZ);
  int p = (int)((soma / 16) * 100 / 3300);
  return p > 100 ? 100 : p;
}

String textoDaLeitura() {
  luzEnviada = luz;
  String t = "cont=" + String(cliques) + ";luz=" + String(luz);
  if (numeroDisplay >= 0) t += ";disp=" + String(numeroDisplay);
  return t;
}

void enfileirar(const String& texto) {
  if (fila.size() >= MAX_FILA) fila.pop_front();
  fila.push_back(texto);
}

String executar(const String& comando) {
  if (comando.startsWith("display ")) {
    String arg = comando.substring(8);
    arg.trim();
    if (arg.length() != 1 || !isDigit(arg[0])) return "erro: display de 0 a 9";
    numeroDisplay = arg[0] - '0';
    mostrar(numeroDisplay);
    memoria.putInt("display", numeroDisplay);
    pendente = true;  // a próxima leitura leva o disp novo para o site
    return "ok display " + arg;
  }
  if (comando == "zerar") {
    cliques = 0;
    memoria.putUInt("cliques", 0);
    pendente = true;  // a próxima leitura leva cont=0 para o site
    return "ok zerar";
  }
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
    snprintf(b, sizeof b, "led=%s;intervalo=%lu;enviadas=%lu;entregues=%lu;cont=%lu;luz=%d;disp=%d",
             ledLigado ? "on" : "off", (unsigned long)(intervaloMs / 1000), (unsigned long)enviadas,
             (unsigned long)entregues, (unsigned long)cliques, luz, numeroDisplay);
    return String(b);
  }
  return "erro: comando desconhecido";
}

void setup() {
  Serial.begin(115200);
  for (int i = 0; i < 7; i++) pinMode(SEGMENTOS[i], OUTPUT);
  pinMode(PINO_BOTAO, INPUT_PULLUP);
  pinMode(PINO_LED, OUTPUT);
  digitalWrite(PINO_LED, LOW);
  analogSetPinAttenuation(PINO_LUZ, ADC_11db);  // faixa até ~3,1 V
  luz = lerLuz();

  memoria.begin("estacao_disp");
  cliques = memoria.getUInt("cliques", 0);
  numeroDisplay = memoria.getInt("display", -1);
  intervaloMs = memoria.getUInt("intervalo", INTERVALO_S) * 1000;
  mostrar(numeroDisplay);

  rede.iniciar(ID_ESTACAO, "Estacao-Display");
  rede.reconectarSozinho(10);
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

  Serial.printf("Estacao display %08lX -> central %08lX, cliques %lu, luz %d%%, display %d\n",
                (unsigned long)rede.id(), (unsigned long)ID_CENTRAL, (unsigned long)cliques, luz, numeroDisplay);
  if (!rede.conectar(strlen(NO_PREFERIDO) ? NO_PREFERIDO : nullptr))
    Serial.printf("Ainda sem no (%s)\n", rede.ultimoErro().c_str());
}

void loop() {
  rede.loop();
  uint32_t agora = millis();

  // Botão com filtro: conta na descida (solto = HIGH, apertado = LOW).
  bool bruto = digitalRead(PINO_BOTAO);
  if (bruto != botaoBruto) {
    botaoBruto = bruto;
    mudouMs = agora;
  }
  if (bruto != botaoEstavel && agora - mudouMs >= FILTRO_MS) {
    botaoEstavel = bruto;
    if (botaoEstavel == LOW) {
      cliques++;
      memoria.putUInt("cliques", cliques);
      pendente = true;
      Serial.printf("Clique %lu\n", (unsigned long)cliques);
    }
  }

  // Luz: lê 5 vezes por segundo; mudança grande manda uma leitura.
  static uint32_t ultimaAmostraMs = 0;
  if (agora - ultimaAmostraMs >= 200) {
    ultimaAmostraMs = agora;
    luz = lerLuz();
    if (abs(luz - luzEnviada) >= MUDANCA_LUZ && agora - ultimaLuzMs >= MIN_ENTRE_LUZ_MS) {
      ultimaLuzMs = agora;
      pendente = true;
    }
  }

  // Clique, display novo ou luz mudou: manda logo (cliques rápidos vão juntos na mesma mensagem).
  if (pendente && agora - ultimoEnvioMs >= MIN_ENTRE_ENVIOS_MS) {
    pendente = false;
    ultimoEnvioMs = ultimaLeituraMs = agora;
    comecou = true;
    enfileirar(textoDaLeitura());
  }
  if (!comecou || agora - ultimaLeituraMs >= intervaloMs) {
    comecou = true;
    ultimaLeituraMs = agora;
    enfileirar(textoDaLeitura());
  }

  while (rede.conectado() && !fila.empty()) {
    if (!rede.enviarTexto(ID_CENTRAL, fila.front())) break;
    Serial.printf("Enviado: %s\n", fila.front().c_str());
    fila.pop_front();
    enviadas++;
  }

  static uint32_t ultimoStatus = 0;
  if (agora - ultimoStatus > 30000) {
    ultimoStatus = agora;
    Serial.printf("[%lus] enviadas %lu, entregues %lu, na fila %u, conectado %s\n", (unsigned long)(agora / 1000),
                  (unsigned long)enviadas, (unsigned long)entregues, (unsigned)fila.size(),
                  rede.conectado() ? "sim" : "nao");
  }
}
