#ifdef ARDUINO

#include "ClienteRedeLoRa.h"

#include "ble_gatt.h"

using namespace redelora;

bool ClienteRedeLoRa::iniciar(uint32_t meuId, const char* nomeBle) {
  fila_ = xQueueCreate(32, sizeof(Notificacao));
  NimBLEDevice::init(nomeBle);
  NimBLEDevice::setMTU(gatt::MTU);
  nucleo_.definirId(meuId);
  return fila_ != nullptr;
}

bool ClienteRedeLoRa::conectar(const char* filtroNome, uint32_t tempoBuscaS) {
  desconectar();
  querConexao_ = true;
  temFiltro_ = filtroNome != nullptr;
  if (filtroNome && filtroNome != filtro_.c_str()) filtro_ = filtroNome;
  ultimaTentativaMs_ = millis();
  NimBLEScan* scan = NimBLEDevice::getScan();
  scan->setActiveScan(true);  // o nome do nó vem na resposta ao scan
  scan->setInterval(100);
  scan->setWindow(99);
  scan->setDuplicateFilter(false);  // senão a resposta ao scan (com o nome) pode ser descartada
  NimBLEUUID servico(gatt::UUID_SERVICO);
  NimBLEAdvertisedDevice* melhor = nullptr;
  int nos = 0;
  // A resposta ao scan (com o nome) às vezes não chega na primeira busca.
  for (int busca = 0; busca < 2 && !melhor; busca++) {
    scan->clearResults();
    NimBLEScanResults res = scan->start(tempoBuscaS, false);
    nos = 0;
    for (auto it = res.begin(); it != res.end(); ++it) {
      NimBLEAdvertisedDevice* d = *it;
      if (!d->isAdvertisingService(servico)) continue;
      nos++;
      if (filtroNome && d->getName().find(filtroNome) == std::string::npos) continue;
      if (!melhor || d->getRSSI() > melhor->getRSSI()) melhor = d;
    }
  }
  if (!melhor) {
    ultimoErro_ = nos ? "nenhum nó com esse nome (" + String(nos) + " nós vistos)" : "nenhum nó encontrado";
    return false;
  }

  cliente_ = NimBLEDevice::createClient();
  cliente_->setConnectTimeout(8);
  // A primeira tentativa de conexão BLE às vezes falha (ex.: erro 0x3E); tenta de novo.
  bool ok = false;
  for (int tentativa = 0; tentativa < 3 && !ok; tentativa++) {
    ok = cliente_->connect(melhor);
    if (!ok) delay(300);
  }
  if (!ok) {
    NimBLEDevice::deleteClient(cliente_);
    cliente_ = nullptr;
    ultimoErro_ = "falha ao conectar em " + String(melhor->getName().c_str());
    return false;
  }
  nomeNo_ = melhor->getName().c_str();
  scan->clearResults();

  NimBLERemoteService* svc = cliente_->getService(servico);
  if (svc) {
    entrada_ = svc->getCharacteristic(gatt::UUID_PACOTE_ENTRADA);
    saida_ = svc->getCharacteristic(gatt::UUID_PACOTE_SAIDA);
    controle_ = svc->getCharacteristic(gatt::UUID_CONTROLE);
  }
  if (!entrada_ || !saida_ || !controle_ || cliente_->getMTU() < MAX_PACOTE + 3) {
    ultimoErro_ = !entrada_ || !saida_ || !controle_ ? "serviço do nó incompleto"
                                                     : "MTU pequeno: " + String(cliente_->getMTU());
    desconectar();
    querConexao_ = true;
    return false;
  }
  saida_->subscribe(true, [this](NimBLERemoteCharacteristic*, uint8_t* d, size_t t, bool) { enfileirar(false, d, t); });
  controle_->subscribe(true, [this](NimBLERemoteCharacteristic*, uint8_t* d, size_t t, bool) { enfileirar(true, d, t); });
  if (!nucleo_.registrar()) {
    ultimoErro_ = "falha ao registrar";
    desconectar();
    querConexao_ = true;
    return false;
  }
  ultimoErro_ = "";
  return true;
}

void ClienteRedeLoRa::desconectar() {
  querConexao_ = false;  // pedido da aplicação: não reconecta sozinho
  if (cliente_) {
    if (cliente_->isConnected()) cliente_->disconnect();
    NimBLEDevice::deleteClient(cliente_);
  }
  cliente_ = nullptr;
  entrada_ = saida_ = controle_ = nullptr;
}

bool ClienteRedeLoRa::conectado() { return cliente_ && cliente_->isConnected() && controle_; }

bool ClienteRedeLoRa::escreverPacote(const uint8_t* dados, size_t tam) {
  return conectado() && entrada_->writeValue(dados, tam, true);
}

bool ClienteRedeLoRa::escreverControle(const uint8_t* dados, size_t tam) {
  return conectado() && controle_->writeValue(dados, tam, true);
}

void ClienteRedeLoRa::enfileirar(bool controle, const uint8_t* d, size_t tam) {
  Notificacao n;
  n.controle = controle;
  n.tam = tam > sizeof n.dados ? sizeof n.dados : tam;
  memcpy(n.dados, d, n.tam);
  xQueueSend(fila_, &n, 0);
}

void ClienteRedeLoRa::loop() {
  Notificacao n;
  while (fila_ && xQueueReceive(fila_, &n, 0) == pdTRUE) {
    if (n.controle) nucleo_.notificacaoControle(n.dados, n.tam);
    else nucleo_.notificacaoPacote(n.dados, n.tam);
  }
  nucleo_.manter();

  bool agora = conectado();
  if (agora != estavaConectado_) {
    estavaConectado_ = agora;
    if (cbConexao_) cbConexao_(agora);
  }
  // A conexão caiu sem a aplicação pedir: tenta de novo de tempos em tempos.
  if (!agora && querConexao_ && intervaloReconexaoMs_ && millis() - ultimaTentativaMs_ >= intervaloReconexaoMs_) {
    conectar(temFiltro_ ? filtro_.c_str() : nullptr, 3);
    ultimaTentativaMs_ = millis();
  }
}

#endif  // ARDUINO
