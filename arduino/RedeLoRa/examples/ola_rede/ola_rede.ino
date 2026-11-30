// O menor programa que usa a rede LoRa: conecta ao nó mais próximo, manda um
// "ola" para outro usuário e mostra o que chegar. Monitor serial em 115200.
//
// Troque MEU_ID e ID_DESTINO (4 bytes, em hexadecimal, diferentes de 0).
#include <RedeLoRa.h>

const uint32_t MEU_ID = 0x00000010;
const uint32_t ID_DESTINO = 0x00000020;

ClienteRedeLoRa rede;
uint32_t ultimoEnvio = 0;

void setup() {
  Serial.begin(115200);
  rede.iniciar(MEU_ID);

  rede.aoReceberMensagem([](const ClienteRedeLoRa::Mensagem& m) {
    Serial.printf("Chegou de %08lX: %s\n", (unsigned long)m.remetente, m.texto().c_str());
  });
  rede.aoEntregar([](uint32_t msgId) {  // o destinatário recebeu (pode demorar: a rede guarda a mensagem)
    Serial.printf("Mensagem %08lX entregue\n", (unsigned long)msgId);
  });
  rede.aoMudarConexao([](bool conectado) { Serial.println(conectado ? "Conectado ao no" : "Sem no"); });

  if (!rede.conectar()) Serial.printf("Ainda sem no (%s); vou continuar tentando\n", rede.ultimoErro().c_str());
}

void loop() {
  rede.loop();  // processa o que chega e reconecta sozinho se o nó sumir

  if (rede.conectado() && millis() - ultimoEnvio > 60000) {
    ultimoEnvio = millis();
    uint32_t id = rede.enviarTexto(ID_DESTINO, "ola pela rede LoRa");
    if (id) Serial.printf("Enviada %08lX\n", (unsigned long)id);
  }
}
