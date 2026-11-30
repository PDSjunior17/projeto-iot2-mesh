// A aplicação de exemplo da biblioteca Arduino (examples/estacao_sensor/Estacao.h)
// rodando no simulador: a mesma classe que vai para o ESP32, ligada a nós
// simulados. É assim que uma aplicação pode ser testada antes de ir para a placa.
#include <unity.h>

#include <string>

#include "../../../arduino/RedeLoRa/examples/estacao_sensor/Estacao.h"
#include "simulador.h"

using namespace sim;

constexpr uint32_t SEG = 1000, MIN = 60 * SEG;
constexpr uint32_t ID_ESTACAO = 0xE5, ID_CENTRAL = 0xC0;

void setUp() {}
void tearDown() {}

// Monta: estação -- nó 0 -- nó 1 -- nó 2 -- central (dois saltos de rádio no meio).
struct Cenario {
  Rede r;
  UsuarioSim* dispositivo;  // o "ESP32" da estação
  UsuarioSim* central;
  Estacao* estacao;
  float temperatura = 23.5f;
  bool led = false;
  uint32_t intervaloSalvo = 0;

  Cenario() {
    for (int i = 0; i < 3; i++) r.criarNo();
    r.emLinha();
    dispositivo = &r.criarUsuario(ID_ESTACAO);
    central = &r.criarUsuario(ID_CENTRAL);
    estacao = new Estacao(dispositivo->cliente, ID_CENTRAL);
    estacao->definirIntervalo(60);
    estacao->aoLer([this] { return Estacao::Leitura{temperatura, 61.0f}; });
    estacao->aoMudarSaida([this](bool l) { led = l; });
    estacao->aoMudarIntervalo([this](uint32_t s) { intervaloSalvo = s; });
  }
  ~Cenario() { delete estacao; }

  // Um "loop()" do ESP32 a cada passo do simulador.
  void avancar(uint32_t ms) {
    for (uint32_t t = 0; t < ms; t += r.passoMs) {
      r.passo();
      estacao->loop(dispositivo->conectado());
    }
  }
  bool ate(const std::function<bool()>& cond, uint32_t limite) {
    for (uint32_t t = 0; t < limite; t += r.passoMs) {
      if (cond()) return true;
      avancar(r.passoMs);
    }
    return cond();
  }
  size_t leituras() const {
    size_t n = 0;
    for (auto& m : central->recebidas) n += m.texto().compare(0, 2, "T=") == 0;
    return n;
  }
  bool centralRecebeu(const std::string& t) const { return central->recebeu(t); }
};

void test_leituras_periodicas_chegam_a_central() {
  Cenario c;
  c.dispositivo->conectar(*c.r.nos[0]);
  c.central->conectar(*c.r.nos[2]);
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("T=23.5;U=61.0"); }, 2 * MIN));
  c.temperatura = 24.0f;
  c.avancar(5 * MIN);
  TEST_ASSERT_TRUE(c.centralRecebeu("T=24.0;U=61.0"));
  TEST_ASSERT_UINT_WITHIN(1, 6, c.leituras());  // uma na partida + uma por minuto
  TEST_ASSERT_UINT_WITHIN(1, c.estacao->enviadas(), c.estacao->entregues());
}

void test_comandos_da_central() {
  Cenario c;
  c.dispositivo->conectar(*c.r.nos[0]);
  c.central->conectar(*c.r.nos[2]);
  c.avancar(20 * SEG);

  c.central->enviar(ID_ESTACAO, "led on");
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("ok led on"); }, 2 * MIN));
  TEST_ASSERT_TRUE(c.led);
  TEST_ASSERT_TRUE(c.estacao->saidaLigada());

  c.central->enviar(ID_ESTACAO, "intervalo 30");
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("ok intervalo 30"); }, 2 * MIN));
  TEST_ASSERT_EQUAL(30, c.estacao->intervalo());
  TEST_ASSERT_EQUAL(30, c.intervaloSalvo);
  size_t antes = c.leituras();
  c.avancar(2 * MIN);
  TEST_ASSERT_UINT_WITHIN(1, 4, c.leituras() - antes);  // agora a cada 30 s

  c.central->enviar(ID_ESTACAO, "led off");
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("ok led off"); }, 2 * MIN));
  TEST_ASSERT_FALSE(c.led);

  c.central->enviar(ID_ESTACAO, "status");
  TEST_ASSERT_TRUE(c.ate([&] {
    for (auto& m : c.central->recebidas)
      if (m.texto().compare(0, 24, "led=off;intervalo=30;env") == 0) return true;
    return false;
  }, 2 * MIN));

  c.temperatura = 31.2f;
  c.central->enviar(ID_ESTACAO, "ler");
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("T=31.2;U=61.0"); }, 2 * MIN));

  c.central->enviar(ID_ESTACAO, "intervalo 5");
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("erro: intervalo de 10 a 86400"); }, 2 * MIN));
  c.central->enviar(ID_ESTACAO, "explodir");
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("erro: comando desconhecido"); }, 2 * MIN));
  TEST_ASSERT_EQUAL(30, c.estacao->intervalo());
}

void test_so_a_central_manda() {
  Cenario c;
  UsuarioSim& estranho = c.r.criarUsuario(0x77);
  c.dispositivo->conectar(*c.r.nos[0]);
  c.central->conectar(*c.r.nos[2]);
  estranho.conectar(*c.r.nos[1]);
  c.avancar(20 * SEG);
  estranho.enviar(ID_ESTACAO, "led on");
  c.avancar(MIN);
  TEST_ASSERT_FALSE(c.led);
  TEST_ASSERT_EQUAL(0, estranho.recebidas.size());  // nem resposta ele recebe
}

void test_sem_no_guarda_e_envia_depois() {
  Cenario c;
  c.central->conectar(*c.r.nos[2]);
  // A estação fica 10 minutos sem nenhum nó por perto.
  c.avancar(10 * MIN);
  TEST_ASSERT_EQUAL(0, c.leituras());
  TEST_ASSERT_UINT_WITHIN(1, 11, c.estacao->naFila());
  // Achou um nó: tudo que estava guardado sai e chega.
  c.dispositivo->conectar(*c.r.nos[0]);
  TEST_ASSERT_TRUE(c.ate([&] { return c.leituras() >= 10; }, 5 * MIN));
  TEST_ASSERT_EQUAL(0, c.estacao->naFila());
  // O nó some no meio do caminho e volta: nada se perde nem se repete.
  size_t antes = c.leituras();
  c.dispositivo->desconectar();
  c.avancar(3 * MIN);
  c.dispositivo->conectar(*c.r.nos[0]);
  TEST_ASSERT_TRUE(c.ate([&] { return c.leituras() >= antes + 3; }, 3 * MIN));
  // Fila cheia: ficam só as 20 leituras mais novas.
  c.dispositivo->desconectar();
  c.avancar(40 * MIN);
  TEST_ASSERT_EQUAL(20, c.estacao->naFila());
}

void test_central_desligada_recebe_ao_voltar() {
  Cenario c;
  c.dispositivo->conectar(*c.r.nos[0]);
  // A central só liga depois de 5 minutos: a REDE guarda as leituras para ela.
  c.avancar(5 * MIN);
  TEST_ASSERT_EQUAL(0, c.estacao->naFila());  // a estação já entregou tudo ao nó
  c.central->conectar(*c.r.nos[2]);
  TEST_ASSERT_TRUE(c.ate([&] { return c.leituras() >= 5; }, MIN));
}

void test_estacao_com_criptografia() {
  using namespace redelora;
  Cenario c;
  cripto::ParDeChaves ke, kc;
  cripto::gerarPar(ke), cripto::gerarPar(kc);
  delete c.estacao;
  c.dispositivo->cliente.definirIdentidade(ke);
  c.central->cliente.definirIdentidade(kc);
  uint32_t idCentral = c.dispositivo->cliente.adicionarContato(kc.publica);
  uint32_t idEstacao = c.central->cliente.adicionarContato(ke.publica);
  c.dispositivo->cliente.exigirCriptografia(true);
  c.estacao = new Estacao(c.dispositivo->cliente, idCentral);
  c.estacao->aoLer([] { return Estacao::Leitura{20.0f, 40.0f}; });
  c.estacao->aoMudarSaida([&](bool l) { c.led = l; });
  // A central guarda as mensagens (a Estacao trocou o callback só do dispositivo).
  c.dispositivo->conectar(*c.r.nos[0]);
  c.central->conectar(*c.r.nos[2]);
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("T=20.0;U=40.0"); }, 2 * MIN));
  TEST_ASSERT_TRUE(c.central->recebidas[0].cifrada);
  c.central->enviar(idEstacao, "led on");
  TEST_ASSERT_TRUE(c.ate([&] { return c.centralRecebeu("ok led on"); }, 2 * MIN));
  TEST_ASSERT_TRUE(c.led);
  // Um impostor que usa o ID da central mas não tem a chave dela não consegue comandar.
  UsuarioSim& impostor = c.r.criarUsuario(idCentral);
  impostor.conectar(*c.r.nos[1]);
  c.avancar(5 * SEG);
  impostor.enviar(idEstacao, "led off");  // em claro, com o remetente forjado
  c.avancar(2 * MIN);
  TEST_ASSERT_TRUE(c.led);
}

int main(int, char**) {
  UNITY_BEGIN();
  RUN_TEST(test_leituras_periodicas_chegam_a_central);
  RUN_TEST(test_comandos_da_central);
  RUN_TEST(test_so_a_central_manda);
  RUN_TEST(test_sem_no_guarda_e_envia_depois);
  RUN_TEST(test_central_desligada_recebe_ao_voltar);
  RUN_TEST(test_estacao_com_criptografia);
  return UNITY_END();
}
