// Exemplo de aplicação: estação remota com sensor e saída controlada à distância.
//
// A estação manda "T=..;U=.." para a CENTRAL a cada INTERVALO segundos e
// obedece aos comandos que a central enviar (ver Estacao.h): ler, led on/off,
// intervalo <s>, status. Fora do alcance de um nó ela guarda as leituras e
// envia quando a conexão voltar.
//
// Funciona num ESP32 DevKit sem nada ligado: usa o sensor de temperatura
// interno do chip e o LED da placa. Para um sensor de verdade, troque o
// conteúdo de lerSensor().
//
// Teste: grave, abra o monitor serial (115200) e, no aplicativo ou em outro
// ESP32 com o exemplo chat_serial e "id C0", mande para o ID da estação:
//   msg E5 status        msg E5 led on        msg E5 intervalo 30
#include <Preferences.h>
#include <RedeLoRa.h>

#include "Estacao.h"

// ---- Ajuste aqui ----
const uint32_t ID_ESTACAO = 0x000000E5;  // este dispositivo
const uint32_t ID_CENTRAL = 0x000000C0;  // quem recebe as leituras e manda comandos
const uint32_t INTERVALO_S = 60;
const int PINO_LED = 2;                  // LED da maioria das placas ESP32 DevKit
// Opcional: código de contato da central ("RL1:...") para cifrar tudo (nível 1).
// Com ele, o ID da estação passa a ser derivado da chave gerada no primeiro uso
// (aparece no monitor serial) e ID_ESTACAO / ID_CENTRAL acima são ignorados.
const char* CONTATO_CENTRAL = "";

ClienteRedeLoRa rede;
Estacao* estacao;
Preferences memoria;

Estacao::Leitura lerSensor() {
  // Troque por um DHT22, BME280 etc. Aqui: temperatura interna do chip e um valor de exemplo.
  return {temperatureRead(), 50.0f + (millis() / 1000 % 20)};
}

void setup() {
  Serial.begin(115200);
  pinMode(PINO_LED, OUTPUT);
  memoria.begin("estacao");

  rede.iniciar(ID_ESTACAO, "Estacao-LoRa");
  uint32_t central = ID_CENTRAL;

  if (strlen(CONTATO_CENTRAL)) {
    // Criptografia ponta a ponta: a chave privada é gerada uma vez e fica na flash.
    redelora::cripto::ParDeChaves chaves;
    if (memoria.getBytes("chave", chaves.privada, 32) == 32) {
      redelora::cripto::parDaPrivada(chaves.privada, chaves);
    } else {
      redelora::cripto::gerarPar(chaves);
      memoria.putBytes("chave", chaves.privada, 32);
    }
    rede.nucleo().definirIdentidade(chaves);
    uint8_t pubCentral[32];
    std::string nome;
    if (redelora::cripto::lerCodigoDeContato(CONTATO_CENTRAL, pubCentral, nome)) {
      central = rede.nucleo().adicionarContato(pubCentral);
      rede.nucleo().exigirCriptografia(true);  // nada sai em claro
    } else {
      Serial.println("CONTATO_CENTRAL invalido!");
    }
    Serial.printf("Meu codigo de contato (cadastre na central):\n%s\n",
                  redelora::cripto::codigoDeContato(chaves.publica, "Estacao").c_str());
  }

  estacao = new Estacao(rede.nucleo(), central);
  estacao->definirIntervalo(memoria.getUInt("intervalo", INTERVALO_S));
  estacao->aoLer(lerSensor);
  estacao->aoMudarSaida([](bool ligada) {
    digitalWrite(PINO_LED, ligada);
    Serial.printf("Saida %s\n", ligada ? "ligada" : "desligada");
  });
  estacao->aoMudarIntervalo([](uint32_t s) { memoria.putUInt("intervalo", s); });

  rede.aoMudarConexao([](bool ok) { Serial.println(ok ? "Conectado ao no" : "Sem no: guardando leituras"); });
  Serial.printf("Estacao %08lX -> central %08lX, leitura a cada %lu s\n", (unsigned long)rede.id(),
                (unsigned long)central, (unsigned long)estacao->intervalo());
  if (!rede.conectar()) Serial.printf("Ainda sem no (%s)\n", rede.ultimoErro().c_str());
}

void loop() {
  rede.loop();
  estacao->loop(rede.conectado());

  static uint32_t ultimoStatus = 0;
  if (millis() - ultimoStatus > 30000) {
    ultimoStatus = millis();
    Serial.printf("[%lus] enviadas %lu, entregues %lu, na fila %u\n", millis() / 1000,
                  (unsigned long)estacao->enviadas(), (unsigned long)estacao->entregues(), (unsigned)estacao->naFila());
  }
}
