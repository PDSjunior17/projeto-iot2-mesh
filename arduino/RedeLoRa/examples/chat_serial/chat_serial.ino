// Exemplo: dispositivo de usuário ESP32 controlado pelo monitor serial (115200).
//
// Comandos:
//   id <hex>             define o meu ID (fica salvo na flash)
//   grupo <hex>          entra num grupo
//   conectar [nome]      conecta ao nó de melhor sinal (ou cujo nome contém [nome])
//   sair                 desconecta
//   msg <hex> <texto>    envia texto para um usuário
//   gmsg <hex> <texto>   envia texto para um grupo
//   longa <hex> <n>      envia um texto de n bytes (testa a divisão em blocos)
//   chave                liga a criptografia nível 1: gera (uma vez) o par de chaves e mostra
//                        o meu código de contato; o ID passa a ser o da chave
//   contato <RL1:...>    cadastra a chave de alguém; as mensagens para ele saem cifradas
//   gprivado <nome> <senha>   entra num grupo privado (mostra o ID do grupo)
//   status
#include <Preferences.h>
#include <RedeLoRa.h>

ClienteRedeLoRa cliente;
Preferences prefs;
String linha;

uint32_t hex(const String& s) { return strtoul(s.c_str(), nullptr, 16); }

// Gera o par de chaves na primeira vez e guarda a privada na flash.
void ligarCriptografia(bool criar) {
  redelora::cripto::ParDeChaves chaves;
  if (prefs.getBytes("chave", chaves.privada, 32) == 32) {
    redelora::cripto::parDaPrivada(chaves.privada, chaves);
  } else if (criar) {
    redelora::cripto::gerarPar(chaves);
    prefs.putBytes("chave", chaves.privada, 32);
  } else {
    return;
  }
  cliente.nucleo().definirIdentidade(chaves);
  Serial.printf("CRIPTOGRAFIA ligada. ID = %08lX. Meu codigo de contato:\n%s\n", (unsigned long)cliente.id(),
                redelora::cripto::codigoDeContato(chaves.publica).c_str());
}

void imprimirAjuda() {
  Serial.println("Comandos: id <hex> | grupo <hex> | conectar [nome] | sair | msg <hex> <texto> |");
  Serial.println("          gmsg <hex> <texto> | longa <hex> <n> | status");
  Serial.println("          chave | contato <RL1:...> | gprivado <nome> <senha>");
}

void executar(String cmd) {
  cmd.trim();
  if (cmd.isEmpty()) return;
  int esp = cmd.indexOf(' ');
  String nome = esp < 0 ? cmd : cmd.substring(0, esp);
  String resto = esp < 0 ? "" : cmd.substring(esp + 1);
  resto.trim();
  int esp2 = resto.indexOf(' ');
  String arg1 = esp2 < 0 ? resto : resto.substring(0, esp2);
  String arg2 = esp2 < 0 ? "" : resto.substring(esp2 + 1);

  if (nome == "id" && arg1.length()) {
    uint32_t id = hex(arg1);
    if (!id) return (void)Serial.println("ERRO: ID 0 é inválido");
    cliente.definirId(id);
    prefs.putUInt("id", id);
    Serial.printf("ID = %08lX\n", (unsigned long)id);
  } else if (nome == "grupo" && arg1.length()) {
    Serial.println(cliente.adicionarGrupo(hex(arg1)) ? "OK grupo" : "ERRO grupo");
  } else if (nome == "conectar") {
    Serial.println("Procurando nós...");
    if (cliente.conectar(arg1.length() ? arg1.c_str() : nullptr))
      Serial.printf("CONECTADO a %s como %08lX\n", cliente.nomeNo().c_str(), (unsigned long)cliente.id());
    else
      Serial.printf("ERRO: %s\n", cliente.ultimoErro().c_str());
  } else if (nome == "sair") {
    cliente.desconectar();
    Serial.println("DESCONECTADO");
  } else if ((nome == "msg" || nome == "gmsg") && arg1.length() && arg2.length()) {
    uint32_t id = cliente.enviarTexto(hex(arg1), arg2, nome == "gmsg");
    if (id) Serial.printf("ENVIADA %08lX (%u bytes)\n", (unsigned long)id, arg2.length());
    else Serial.println("ERRO ao enviar");
  } else if (nome == "longa" && arg1.length() && arg2.length()) {
    int n = arg2.toInt();
    String t;
    for (int i = 0; (int)t.length() < n; i++) t += "Linha " + String(i) + " da mensagem longa de teste. ";
    t = t.substring(0, n);
    uint32_t id = cliente.enviarTexto(hex(arg1), t);
    if (id) Serial.printf("ENVIADA %08lX (%d bytes)\n", (unsigned long)id, n);
    else Serial.println("ERRO ao enviar");
  } else if (nome == "chave") {
    ligarCriptografia(true);
  } else if (nome == "contato" && arg1.length()) {
    uint8_t pub[32];
    std::string quem;
    if (!redelora::cripto::lerCodigoDeContato(std::string(resto.c_str()), pub, quem)) return (void)Serial.println("ERRO: codigo invalido");
    uint32_t id = cliente.nucleo().adicionarContato(pub);
    Serial.printf("CONTATO %08lX %s (mensagens para ele saem cifradas%s)\n", (unsigned long)id, quem.c_str(),
                  cliente.nucleo().temIdentidade() ? "" : " depois do comando: chave");
  } else if (nome == "gprivado" && arg1.length() && arg2.length()) {
    Serial.println("Calculando a chave do grupo (alguns segundos)...");
    uint32_t g = cliente.nucleo().entrarEmGrupoPrivado(std::string(arg1.c_str()), std::string(arg2.c_str()));
    if (g) Serial.printf("GRUPO PRIVADO %08lX (use: gmsg %lX <texto>)\n", (unsigned long)g, (unsigned long)g);
    else Serial.println("ERRO grupo privado");
  } else if (nome == "status") {
    Serial.printf("ID %08lX, %s %s\n", (unsigned long)cliente.id(), cliente.conectado() ? "conectado a" : "desconectado",
                  cliente.nomeNo().c_str());
  } else {
    imprimirAjuda();
  }
}

void setup() {
  Serial.begin(115200);
  prefs.begin("redelora");
  uint32_t id = prefs.getUInt("id", (uint32_t)ESP.getEfuseMac());  // padrão: derivado do MAC
  cliente.iniciar(id);
  cliente.aoRegistrar([](uint8_t n) { Serial.printf("REGISTRADO (%u pendentes)\n", n); });
  cliente.aoAceitar([](uint32_t id) { Serial.printf("ACEITA %08lX\n", (unsigned long)id); });
  cliente.aoEntregar([](uint32_t id) { Serial.printf("ENTREGUE %08lX\n", (unsigned long)id); });
  cliente.aoErro([](uint8_t c, uint32_t id) { Serial.printf("ERRO do nó %u (%08lX)\n", c, (unsigned long)id); });
  cliente.aoReceberMensagem([](const ClienteRedeLoRa::Mensagem& m) {
    Serial.printf("RECEBIDA %08lX de %08lX%s%s (%u bytes): ", (unsigned long)m.msgId, (unsigned long)m.remetente,
                  m.grupo ? " [grupo]" : "", m.ilegivel ? " [CIFRADA, SEM A CHAVE]" : m.cifrada ? " [cifrada]" : "",
                  (unsigned)m.dados.size());
    String t = m.texto();
    Serial.println(t.length() > 120 ? t.substring(0, 120) + "..." : t);
  });
  ligarCriptografia(false);  // se já existe chave guardada, a criptografia continua ligada
  Serial.printf("\nRedeLoRa usuário, ID %08lX\n", (unsigned long)cliente.id());
  imprimirAjuda();
}

void loop() {
  cliente.loop();
  while (Serial.available()) {
    char c = Serial.read();
    if (c == '\n' || c == '\r') {
      executar(linha);
      linha = "";
    } else {
      linha += c;
    }
  }
}
