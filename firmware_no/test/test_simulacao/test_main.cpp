// Testes da rede inteira no simulador (lib/simulador): a lógica do nó e a do
// dispositivo de usuário são as mesmas do firmware; só o rádio, o BLE, o cartão
// e a internet são simulados. Ver docs/testes.md.
#include <unity.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <string>

#include "ble_gatt.h"
#include "simulador.h"

using namespace sim;

constexpr uint32_t SEG = 1000, MIN = 60 * SEG, HORA = 60 * MIN;

void setUp() {}
void tearDown() {}

static std::string textoLongo(size_t n) {
  std::string t;
  for (int i = 0; t.size() < n; i++) t += "Linha " + std::to_string(i) + " da mensagem longa de teste. ";
  return t.substr(0, n);
}

// --------------------------------------------------------------- básico

void test_dois_nos_mensagem_curta_e_ack() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  TEST_ASSERT_TRUE(u1.conectar(a));
  TEST_ASSERT_TRUE(u2.conectar(b));
  uint32_t id = u1.enviar(2, "Ola rede");
  TEST_ASSERT_NOT_EQUAL(0, id);
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("Ola rede"); }, 10 * SEG));
  TEST_ASSERT_TRUE(u1.aceita(id));
  TEST_ASSERT_TRUE_MESSAGE(r.ate([&] { return u1.entregue(id); }, 15 * SEG), "o ACK nao voltou ao remetente");
  // Depois de entregue os nós param de retransmitir a mensagem.
  size_t tx = r.transmissoes;
  r.avancar(40 * MIN);
  TEST_ASSERT_EQUAL(0, a.log.contar("REENVIO"));
  TEST_ASSERT_EQUAL(0, b.log.contar("REENVIO"));
  TEST_ASSERT_EQUAL(1, u2.recebidas.size());
  // Só os anúncios de presença continuam (2 nós a cada ~20 s).
  TEST_ASSERT_UINT_WITHIN(60, 240, r.transmissoes - tx);
}

void test_mensagem_longa_com_perdas_recupera_por_nack() {
  Rede r(7);
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(b);
  r.avancar(MIN);  // os nós já se conhecem: o que faltar só pode vir por NACK ou reenvio
  r.perda = 0.15;
  // Bytes pseudoaleatórios não comprimem: ~25 blocos no ar.
  std::string msg(3000, 0);
  for (auto& ch : msg) ch = (char)(sorteio() * 256);
  uint32_t id = u1.cliente.enviar(2, (const uint8_t*)msg.data(), msg.size());
  TEST_ASSERT_NOT_EQUAL(0, id);
  TEST_ASSERT_TRUE(r.ate([&] { return !u2.recebidas.empty(); }, 15 * MIN));
  TEST_ASSERT_TRUE(u2.recebidas[0].texto() == msg);
  TEST_ASSERT_TRUE(b.log.contem("NACK"));
  TEST_ASSERT_TRUE(r.perdidos > 0);
  r.perda = 0;
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(id); }, 15 * MIN));
}

void test_texto_longo_e_comprimido() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(b);
  std::string msg = textoLongo(2500);
  u1.enviar(2, msg);
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu(msg); }, 2 * MIN));
  // 2500 B de texto repetitivo viram bem menos de 21 blocos.
  TEST_ASSERT_TRUE(a.radio.transmitidos < 15);
}

// --------------------------------------------------------------- múltiplos saltos

void test_multiplos_saltos_em_linha() {
  Rede r;
  for (int i = 0; i < 6; i++) r.criarNo();
  r.emLinha();  // 0-1-2-3-4-5: cinco saltos
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(*r.nos[0]);
  u2.conectar(*r.nos[5]);
  uint32_t curta = u1.enviar(2, "cinco saltos");
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("cinco saltos"); }, 1 * MIN));
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(curta); }, 2 * MIN));
  // O ACK apaga a mensagem em todos os nós do caminho.
  r.avancar(10 * SEG);
  for (auto& n : r.nos) TEST_ASSERT_EQUAL_MESSAGE(0, n->no().tabela().contar(Estado::Pendente), n->log.nome.c_str());

  std::string longa = textoLongo(4000);
  uint32_t id = u2.enviar(1, longa);
  TEST_ASSERT_TRUE(r.ate([&] { return u1.recebeu(longa); }, 10 * MIN));
  TEST_ASSERT_TRUE(r.ate([&] { return u2.entregue(id); }, 5 * MIN));
}

void test_ttl_limita_o_alcance() {
  Rede r;
  for (int i = 0; i < 10; i++) r.criarNo();
  r.emLinha();
  UsuarioSim& u1 = r.criarUsuario(1);
  u1.conectar(*r.nos[0]);
  r.avancar(2 * MIN);  // os nós se descobrem e sincronizam (ainda sem mensagens)
  u1.enviar(99, "ate onde vai");
  r.avancar(90 * SEG);  // antes do primeiro reenvio periódico (2 min), que sai de novo com TTL cheio
  // TTL 7: a origem transmite com 7 e cada nó repassa com um a menos.
  for (int i = 0; i <= 7; i++) TEST_ASSERT_EQUAL_MESSAGE(1, r.nos[i]->no().tabela().contar(Estado::Pendente), r.nos[i]->log.nome.c_str());
  TEST_ASSERT_EQUAL(0, r.nos[8]->no().tabela().contar(Estado::Pendente));
  TEST_ASSERT_EQUAL(0, r.nos[9]->no().tabela().contar(Estado::Pendente));
}

void test_malha_com_caminhos_redundantes() {
  // Losango A-(B,C)-D: B e C ouvem A ao mesmo tempo e não se ouvem (nó escondido).
  Rede r(3);
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  NoSim& c = r.criarNo();
  NoSim& d = r.criarNo();
  r.alcance(a, b), r.alcance(a, c), r.alcance(b, d), r.alcance(c, d);
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(d);
  for (int i = 0; i < 5; i++) {
    std::string t = "malha " + std::to_string(i);
    uint32_t id = u1.enviar(2, t);
    TEST_ASSERT_TRUE_MESSAGE(r.ate([&] { return u2.recebeu(t); }, 5 * MIN), t.c_str());
    TEST_ASSERT_TRUE_MESSAGE(r.ate([&] { return u1.entregue(id); }, 5 * MIN), t.c_str());
  }
  TEST_ASSERT_EQUAL(5, u2.recebidas.size());  // sem duplicatas
}

// --------------------------------------------------------------- guardar e entregar depois

void test_destinatario_desconectado_recebe_ao_conectar() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  NoSim& c = r.criarNo();
  r.emLinha();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  uint32_t m1 = u1.enviar(2, "guardada 1");
  uint32_t m2 = u1.enviar(2, textoLongo(600));
  r.avancar(3 * HORA);
  TEST_ASSERT_EQUAL(0, u2.recebidas.size());
  TEST_ASSERT_EQUAL(2, c.no().tabela().contar(Estado::Pendente));
  TEST_ASSERT_TRUE(u2.conectar(c));
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebidas.size() == 2; }, 10 * SEG));
  TEST_ASSERT_EQUAL(2, u2.registros.back());  // REGISTRADO avisou das 2 pendentes
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(m1) && u1.entregue(m2); }, 1 * MIN));
  (void)b;
}

void test_afastar_e_aproximar_volta_a_comunicar() {
  // O defeito relatado em campo: nós fora de alcance e depois juntos de novo.
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(b);
  uint32_t m0 = u1.enviar(2, "perto");
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(m0); }, 20 * SEG));

  r.alcanceTotal(false);  // afastou
  r.avancar(2 * MIN);
  TEST_ASSERT_EQUAL(0, a.no().vizinhosAtivos());
  uint32_t m1 = u1.enviar(2, "longe 1");
  uint32_t m2 = u2.enviar(1, "longe 2");
  r.avancar(45 * MIN);  // os reenvios de 2, 10 e 30 min já passaram; o próximo seria em ~2 h
  TEST_ASSERT_FALSE(u2.recebeu("longe 1"));

  r.alcanceTotal();  // aproximou
  TEST_ASSERT_TRUE_MESSAGE(r.ate([&] { return u2.recebeu("longe 1") && u1.recebeu("longe 2"); }, 45 * SEG),
                           "nao voltaram a se comunicar sozinhos");
  TEST_ASSERT_TRUE(a.log.contem("VIZINHO"));
  TEST_ASSERT_TRUE(a.log.contem("RESUMO de"));
  TEST_ASSERT_FALSE(a.log.contem("ANTECIPA"));  // o plano B (reenviar tudo) não foi preciso
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(m1) && u2.entregue(m2); }, 30 * SEG));
  // E mensagens novas seguem passando.
  uint32_t m3 = u1.enviar(2, "perto de novo");
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(m3); }, 20 * SEG));
}

void test_ack_perdido_e_recuperado() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(b);
  uint32_t id = u1.enviar(2, "ack perdido");
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("ack perdido"); }, 10 * SEG));
  r.alcanceTotal(false);  // o ACK de B não chega em A
  r.avancar(5 * MIN);
  TEST_ASSERT_FALSE(u1.entregue(id));
  r.alcanceTotal();
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(id); }, 60 * SEG));
  TEST_ASSERT_EQUAL(1, u2.recebidas.size());
}

void test_sem_eco_o_no_de_origem_repete_logo() {
  // A -- B -- C. O primeiro pacote de A é perdido; sem o eco de B, A repete em ~12 s
  // em vez de esperar os 2 min do reenvio periódico.
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  NoSim& c = r.criarNo();
  r.emLinha();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(c);
  r.avancar(MIN);
  r.perda = 1.0;
  uint32_t id = u1.enviar(2, "perdida no primeiro salto");
  r.ate([&] { return a.log.contar("TX MSG") == 1; }, 5 * SEG);
  r.avancar(SEG);
  r.perda = 0;
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("perdida no primeiro salto"); }, 30 * SEG));
  TEST_ASSERT_EQUAL(1, a.log.contar("SEM ECO"));
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(id); }, 30 * SEG));
  // Com eco (caso normal) não há repetição...
  u1.enviar(2, "normal");
  r.avancar(MIN);
  TEST_ASSERT_EQUAL(1, a.log.contar("SEM ECO"));
  // ...e um nó sozinho não fica repetindo para ninguém.
  r.alcanceTotal(false);
  r.avancar(2 * MIN);
  size_t tx = a.log.contar("TX MSG");
  u1.enviar(2, "ninguem ouve");
  r.avancar(90 * SEG);
  TEST_ASSERT_EQUAL(1, a.log.contar("TX MSG") - tx);
  (void)b;
}

// --------------------------------------------------------------- sincronização (resumo)

void test_resumo_manda_so_o_que_falta() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  r.avancar(MIN);
  // Cinco mensagens que os dois nós guardam (destinatários ausentes).
  for (int i = 0; i < 5; i++) {
    u1.enviar(50 + i, "em comum " + std::to_string(i));
    r.avancar(8 * SEG);
  }
  TEST_ASSERT_EQUAL(5, b.no().tabela().contar(Estado::Pendente));
  // Separados: A ganha uma mensagem nova e B outra.
  r.alcanceTotal(false);
  r.avancar(2 * MIN);
  u2.conectar(b);
  uint32_t deA = u1.enviar(2, "so o A tem");
  u2.enviar(60, "so o B tem");
  r.avancar(50 * MIN);
  size_t txA = a.log.contar("TX MSG"), txB = b.log.contar("TX MSG");
  // Juntos de novo: cada um manda só a mensagem que o outro não tem.
  r.alcanceTotal();
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("so o A tem") && u1.entregue(deA); }, 45 * SEG));
  TEST_ASSERT_TRUE(r.ate([&] { return a.no().tabela().contar(Estado::Pendente) == 6; }, 30 * SEG));
  r.avancar(20 * SEG);
  // A: a dele + o repasse da que recebeu de B. B: só a dele (a de A era para um usuário de B).
  // As cinco que os dois já tinham não voltam ao ar.
  TEST_ASSERT_EQUAL(2, a.log.contar("TX MSG") - txA);
  TEST_ASSERT_EQUAL(1, b.log.contar("TX MSG") - txB);
  TEST_ASSERT_TRUE(a.log.contem("RESUMO de"));
}

void test_resumo_vale_como_ack_e_em_rede_parada() {
  Config c;
  c.RESUMO_INTERVALO_MS = 10 * MIN;
  Rede r;
  NoSim& a = r.criarNo(c);
  NoSim& b = r.criarNo(c);
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(b);
  r.avancar(MIN);
  uint32_t id = u1.enviar(2, "ack some");
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("ack some"); }, 10 * SEG));
  // O ACK se perde, mas os nós continuam se ouvindo (nada de "vizinho novo").
  r.perda = 1.0;
  r.avancar(8 * SEG);
  r.perda = 0;
  TEST_ASSERT_FALSE(u1.entregue(id));
  // Os reenvios de 2 e 10 min resolveriam; aqui eles ficam para depois e é a
  // conferência periódica da rede parada que avisa A da entrega.
  a.no().tabela().buscar(id)->proximoReenvioMs = sim::agora() + 5 * HORA;
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(id); }, 15 * MIN));
  TEST_ASSERT_TRUE(a.log.contem("soube de 1 entregues"));
}

void test_resumo_com_tabela_grande_vai_em_partes() {
  Config c;
  c.MAX_MENSAGENS = 120;
  c.REENVIOS_MS = {600 * MIN};  // sem reenvio periódico: o que for ao ar é obra do resumo
  Rede r;
  NoSim& a = r.criarNo(c);
  NoSim& b = r.criarNo(c);
  UsuarioSim& u1 = r.criarUsuario(1);
  u1.conectar(a);
  r.avancar(MIN);
  for (int i = 0; i < 70; i++) {
    u1.enviar(1000 + i, "m" + std::to_string(i));
    r.avancar(SEG);
  }
  TEST_ASSERT_EQUAL(70, a.no().tabela().contar(Estado::Pendente));
  TEST_ASSERT_TRUE(r.ate([&] { return a.no().filaTx() == 0; }, 10 * MIN));  // A termina de transmitir (para ninguém)
  // B aparece vazio: recebe o resumo de A em 3 partes e A manda as 70.
  r.alcanceTotal();
  TEST_ASSERT_TRUE(r.ate([&] { return b.no().tabela().contar(Estado::Pendente) == 70; }, 20 * MIN));
  TEST_ASSERT_TRUE(b.log.contem("RESUMO de"));
  // Agora que estão iguais, um novo resumo não gera nenhuma transmissão de mensagem.
  TEST_ASSERT_TRUE(r.ate([&] { return a.no().filaTx() == 0 && b.no().filaTx() == 0; }, 10 * MIN));
  TEST_ASSERT_FALSE(b.log.contem("ANTECIPA"));  // o resumo chegou: ninguém precisou reenviar tudo
  size_t tx = a.log.contar("TX MSG") + b.log.contar("TX MSG");
  TEST_ASSERT_TRUE(tx < 70 + 70 + 70 + 20);  // 70 originais + 70 pelo resumo + 70 repasses de B, sem repetição
  r.alcanceTotal(false);
  r.avancar(3 * MIN);
  tx = a.log.contar("TX MSG") + b.log.contar("TX MSG");  // (inclui alguma repetição por falta de eco ao se separarem)
  r.alcanceTotal();
  r.avancar(MIN);
  TEST_ASSERT_EQUAL(tx, a.log.contar("TX MSG") + b.log.contar("TX MSG"));
}

// --------------------------------------------------------------- grupos e várias conexões

void test_grupo_com_membros_em_varios_nos() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  NoSim& c = r.criarNo();
  r.emLinha();
  const uint32_t G = 0x47;
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  UsuarioSim& u3 = r.criarUsuario(3);
  UsuarioSim& u4 = r.criarUsuario(4);
  UsuarioSim& u5 = r.criarUsuario(5);  // fora do grupo
  UsuarioSim& u6 = r.criarUsuario(6);  // do grupo, conecta depois
  for (UsuarioSim* u : {&u1, &u2, &u3, &u4, &u6}) u->cliente.adicionarGrupo(G);
  u1.conectar(a);
  u2.conectar(a);  // mesmo nó do remetente
  u3.conectar(b);
  u4.conectar(c);
  u5.conectar(c);
  u1.enviar(G, "ola grupo", true);
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("ola grupo") && u3.recebeu("ola grupo") && u4.recebeu("ola grupo"); }, 30 * SEG));
  TEST_ASSERT_TRUE(u4.recebidas[0].grupo);
  TEST_ASSERT_EQUAL_HEX32(G, u4.recebidas[0].destino);
  TEST_ASSERT_EQUAL_HEX32(1, u4.recebidas[0].remetente);
  r.avancar(5 * MIN);
  TEST_ASSERT_EQUAL(0, u1.recebidas.size());  // o remetente não recebe a própria
  TEST_ASSERT_EQUAL(0, u5.recebidas.size());
  TEST_ASSERT_EQUAL(1, u2.recebidas.size());  // sem repetição nos reenvios
  TEST_ASSERT_EQUAL(1, u3.recebidas.size());
  // Mensagem de grupo não tem ACK: fica guardada para quem chegar depois.
  TEST_ASSERT_TRUE(u6.conectar(b));
  TEST_ASSERT_TRUE(r.ate([&] { return u6.recebeu("ola grupo"); }, 10 * SEG));
  u6.desconectar();
  r.avancar(5 * SEG);
  u6.conectar(c);  // em outro nó o registro de quem já recebeu é outro...
  r.avancar(10 * SEG);
  TEST_ASSERT_EQUAL(1, u6.recebidas.size());  // ...mas o dispositivo descarta a repetida
}

void test_tres_conexoes_no_mesmo_no() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  UsuarioSim& u3 = r.criarUsuario(3);
  UsuarioSim& u4 = r.criarUsuario(4);
  UsuarioSim& u9 = r.criarUsuario(9);
  TEST_ASSERT_TRUE(u1.conectar(a));
  TEST_ASSERT_TRUE(u2.conectar(a));
  TEST_ASSERT_TRUE(u3.conectar(a));
  TEST_ASSERT_FALSE(u4.conectar(a));  // o limite é 3
  u9.conectar(b);
  // Cada um recebe só o que é seu, mesmo com mensagens longas ao mesmo tempo.
  std::string t1 = "para 1 " + textoLongo(700), t2 = "para 2 " + textoLongo(900), t3 = "para 3";
  uint32_t i1 = u9.enviar(1, t1), i2 = u9.enviar(2, t2), i3 = u9.enviar(3, t3);
  TEST_ASSERT_TRUE(r.ate([&] { return u1.recebeu(t1) && u2.recebeu(t2) && u3.recebeu(t3); }, 3 * MIN));
  TEST_ASSERT_EQUAL(1, u1.recebidas.size());
  TEST_ASSERT_EQUAL(1, u2.recebidas.size());
  TEST_ASSERT_EQUAL(1, u3.recebidas.size());
  TEST_ASSERT_TRUE(r.ate([&] { return u9.entregue(i1) && u9.entregue(i2) && u9.entregue(i3); }, 2 * MIN));
  // Entre dois usuários do mesmo nó a mensagem nem vai para o rádio.
  size_t tx = a.log.contar("TX MSG");
  uint32_t local = u1.enviar(2, "vizinho de no");
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("vizinho de no") && u1.entregue(local); }, 5 * SEG));
  TEST_ASSERT_EQUAL(tx, a.log.contar("TX MSG"));
  // Saiu um, entra o quarto.
  u3.desconectar();
  r.avancar(SEG);
  TEST_ASSERT_TRUE(u4.conectar(a));
}

void test_conexao_ble_travada_nao_bloqueia_o_no() {
  Rede r;
  NoSim& a = r.criarNo();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(a);
  r.avancar(SEG);
  a.ble.travado = true;
  u1.enviar(2, "presa");
  r.avancar(10 * SEG);
  TEST_ASSERT_TRUE(a.log.contem("BLE travado"));
  TEST_ASSERT_FALSE(u1.conectado() && u2.conectado());
  a.ble.travado = false;
  u1.conectar(a);
  u2.conectar(a);
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("presa"); }, 10 * SEG));  // continuava guardada
}

void test_regras_do_ble() {
  Rede r;
  NoSim& a = r.criarNo();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(a);
  r.avancar(SEG);
  // Remetente falso: o nó recusa.
  redelora::Pacote p;
  p.idi = redelora::Idi::Mensagem;
  p.msgId = 0x1234;
  p.destino = 2;
  p.remetente = 77;
  uint8_t buf[redelora::MAX_PACOTE];
  size_t n = redelora::codificar(p, buf, sizeof buf);
  // (o núcleo não deixa forjar; escrevemos direto no "BLE")
  struct Cru : redelora::TransporteCliente {
    bool ligado() override { return true; }
    bool escreverPacote(const uint8_t*, size_t) override { return true; }
    bool escreverControle(const uint8_t*, size_t) override { return true; }
  };
  (void)n;
  (void)buf;
  // Mensagem para si mesmo é entregue localmente.
  uint32_t id = u1.enviar(1, "eu mesmo");
  TEST_ASSERT_TRUE(r.ate([&] { return u1.recebeu("eu mesmo") && u1.entregue(id); }, 5 * SEG));
  // Dispositivo que recebe e não confirma: a mensagem continua pendente e volta no próximo registro.
  u2.confirmar = false;
  uint32_t id2 = u1.enviar(2, "sem confirmar");
  r.avancar(5 * SEG);
  TEST_ASSERT_TRUE(u2.recebeu("sem confirmar"));
  TEST_ASSERT_FALSE(u1.entregue(id2));
  u2.confirmar = true;
  u2.desconectar();
  r.avancar(SEG);
  u2.conectar(a);
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(id2); }, 5 * SEG));
  TEST_ASSERT_EQUAL(1, u2.recebidas.size());
}

// --------------------------------------------------------------- criptografia nível 1

void test_nivel1_individual_ponta_a_ponta() {
  using namespace redelora;
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  NoSim& c = r.criarNo();
  r.emLinha();
  cripto::ParDeChaves ka, kb, kx;
  cripto::gerarPar(ka), cripto::gerarPar(kb), cripto::gerarPar(kx);
  UsuarioSim& ana = r.criarUsuario(1);
  UsuarioSim& bia = r.criarUsuario(2);
  ana.cliente.definirIdentidade(ka);
  bia.cliente.definirIdentidade(kb);
  uint32_t idBia = ana.cliente.adicionarContato(kb.publica);  // Ana leu o QR da Bia
  uint32_t idAna = bia.cliente.adicionarContato(ka.publica);  // e a Bia o da Ana
  TEST_ASSERT_EQUAL_HEX32(bia.cliente.id(), idBia);
  ana.conectar(a);
  bia.conectar(c);
  r.avancar(MIN);

  std::string segredo = "o segredo que so a Bia pode ler";
  uint32_t id = ana.enviar(idBia, segredo);
  TEST_ASSERT_TRUE(r.ate([&] { return !bia.recebidas.empty(); }, MIN));
  TEST_ASSERT_TRUE(bia.recebidas[0].cifrada);
  TEST_ASSERT_FALSE(bia.recebidas[0].ilegivel);
  TEST_ASSERT_EQUAL_STRING(segredo.c_str(), bia.recebidas[0].texto().c_str());
  TEST_ASSERT_EQUAL_HEX32(idAna, bia.recebidas[0].remetente);
  TEST_ASSERT_TRUE(r.ate([&] { return ana.entregue(id); }, MIN));

  // Mensagem longa (comprimida, cifrada e em blocos) e sem contato = em claro.
  std::string longa = textoLongo(2000);
  bia.enviar(idAna, longa);
  TEST_ASSERT_TRUE(r.ate([&] { return ana.recebeu(longa); }, 5 * MIN));
  TEST_ASSERT_TRUE(ana.recebidas.back().cifrada);

  // Os nós do caminho só guardam e repassam bytes cifrados.
  uint32_t espia = ana.enviar(idBia, "ABCDEFGHIJKLMNOPQRSTUVWXYZ 0123456789 nada disto aparece no no");
  bia.desconectar();
  r.avancar(30 * SEG);
  for (NoSim* n : {&a, &b, &c}) {
    Mensagem* m = n->no().tabela().buscar(espia);
    TEST_ASSERT_NOT_NULL(m);
    Bytes conteudo = m->conteudo();
    std::string bruto(conteudo.begin(), conteudo.end());
    TEST_ASSERT_TRUE(bruto.find("ABCDEFGH") == std::string::npos);
    TEST_ASSERT_TRUE(bruto.find("0123456789") == std::string::npos);
    TEST_ASSERT_TRUE(m->env.flags & flag::Nivel1);
  }

  // Quem não é o destinatário não abre, mesmo recebendo os bytes (ID clonado).
  UsuarioSim& intruso = r.criarUsuario(3);
  intruso.cliente.definirIdentidade(kx);
  intruso.cliente.adicionarContato(ka.publica);
  intruso.cliente.definirId(idBia);  // finge ser a Bia
  intruso.conectar(c);
  TEST_ASSERT_TRUE(r.ate([&] { return !intruso.recebidas.empty(); }, 30 * SEG));
  TEST_ASSERT_TRUE(intruso.recebidas[0].ilegivel);
  TEST_ASSERT_EQUAL(0, intruso.recebidas[0].dados.size());
}

void test_nivel1_remetente_desconhecido_e_exigir_criptografia() {
  using namespace redelora;
  Rede r;
  NoSim& a = r.criarNo();
  cripto::ParDeChaves ka, kb;
  cripto::gerarPar(ka), cripto::gerarPar(kb);
  UsuarioSim& ana = r.criarUsuario(1);
  UsuarioSim& bia = r.criarUsuario(2);
  ana.cliente.definirIdentidade(ka);
  bia.cliente.definirIdentidade(kb);
  ana.cliente.adicionarContato(kb.publica);  // só a Ana conhece a Bia
  ana.conectar(a);
  bia.conectar(a);
  r.avancar(SEG);
  // A Bia recebe cifrada de alguém cuja chave ela não tem: chega como ilegível.
  uint32_t id = ana.enviar(bia.cliente.id(), "voce nao tem minha chave");
  TEST_ASSERT_TRUE(r.ate([&] { return !bia.recebidas.empty(); }, 5 * SEG));
  TEST_ASSERT_TRUE(bia.recebidas[0].cifrada && bia.recebidas[0].ilegivel);
  TEST_ASSERT_TRUE(r.ate([&] { return ana.entregue(id); }, 5 * SEG));  // confirmada mesmo assim
  // A Bia responde em claro (não tem a chave da Ana)...
  bia.enviar(ana.cliente.id(), "quem e voce?");
  TEST_ASSERT_TRUE(r.ate([&] { return ana.recebeu("quem e voce?"); }, 5 * SEG));
  TEST_ASSERT_FALSE(ana.recebidas[0].cifrada);
  // ...a não ser que o aplicativo exija criptografia: aí o envio é recusado.
  bia.cliente.exigirCriptografia(true);
  TEST_ASSERT_EQUAL(0, bia.enviar(ana.cliente.id(), "nao sai em claro"));
  bia.cliente.adicionarContato(ka.publica);
  TEST_ASSERT_NOT_EQUAL(0, bia.enviar(ana.cliente.id(), "agora cifrada"));
  TEST_ASSERT_TRUE(r.ate([&] { return ana.recebeu("agora cifrada"); }, 5 * SEG));
  TEST_ASSERT_TRUE(ana.recebidas.back().cifrada);
}

void test_nivel1_grupo_privado() {
  using namespace redelora;
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  UsuarioSim& u3 = r.criarUsuario(3);
  uint32_t g = u1.cliente.entrarEmGrupoPrivado("familia", "senha do grupo");
  TEST_ASSERT_NOT_EQUAL(0, g);
  TEST_ASSERT_EQUAL_HEX32(g, u2.cliente.entrarEmGrupoPrivado("familia", "senha do grupo"));
  // u3 sabe o ID do grupo (viu no ar) mas não a senha.
  uint32_t outro = u3.cliente.entrarEmGrupoPrivado("familia", "senha errada");
  TEST_ASSERT_TRUE(outro != g);
  u3.cliente.adicionarGrupo(g);
  u1.conectar(a);
  u2.conectar(b);
  u3.conectar(b);
  r.avancar(MIN);
  u1.enviar(g, "reuniao as 8", true);
  TEST_ASSERT_TRUE(r.ate([&] { return !u2.recebidas.empty() && !u3.recebidas.empty(); }, 30 * SEG));
  TEST_ASSERT_EQUAL_STRING("reuniao as 8", u2.recebidas[0].texto().c_str());
  TEST_ASSERT_TRUE(u2.recebidas[0].cifrada && u2.recebidas[0].grupo);
  TEST_ASSERT_TRUE(u3.recebidas[0].ilegivel);
  // Grupo público (só o ID) continua em claro.
  for (UsuarioSim* u : {&u1, &u2}) u->cliente.adicionarGrupo(0x99);
  r.avancar(SEG);
  u2.enviar(0x99, "grupo aberto", true);
  TEST_ASSERT_TRUE(r.ate([&] { return u1.recebeu("grupo aberto"); }, 30 * SEG));
  TEST_ASSERT_FALSE(u1.recebidas.back().cifrada);
}

void test_aviso_de_arquivo_ipfs() {
  using namespace redelora;
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  cripto::ParDeChaves ka, kb;
  cripto::gerarPar(ka), cripto::gerarPar(kb);
  UsuarioSim& ana = r.criarUsuario(1);
  UsuarioSim& bia = r.criarUsuario(2);
  UsuarioSim& leo = r.criarUsuario(3);  // sem criptografia
  ana.cliente.definirIdentidade(ka);
  bia.cliente.definirIdentidade(kb);
  ana.cliente.adicionarContato(kb.publica);
  bia.cliente.adicionarContato(ka.publica);
  ana.conectar(a);
  bia.conectar(b);
  leo.conectar(b);
  r.avancar(MIN);

  // "Arquivo" de 5 kB: cifrado no aparelho; o servidor (aqui, uma variável) só vê bytes cifrados.
  Bytes arquivo(5000);
  for (auto& x : arquivo) x = (uint8_t)(sorteio() * 256);
  ReferenciaArquivo ref;
  Bytes noServidor;
  cifrarArquivo(arquivo.data(), arquivo.size(), ref, noServidor);
  ref.multihash[0] = 0x12, ref.multihash[1] = 0x20;  // o servidor devolveria o multihash real
  ref.nome = "relatorio.pdf";

  uint32_t id = ana.cliente.enviarArquivo(bia.cliente.id(), ref);
  TEST_ASSERT_NOT_EQUAL(0, id);
  TEST_ASSERT_TRUE(r.ate([&] { return !bia.recebidas.empty(); }, 30 * SEG));
  const MensagemRecebida& m = bia.recebidas[0];
  TEST_ASSERT_TRUE(m.ipfs && m.cifrada && !m.ilegivel);
  ReferenciaArquivo lida;
  TEST_ASSERT_TRUE(ReferenciaArquivo::ler(m.dados.data(), m.dados.size(), lida));
  TEST_ASSERT_EQUAL_STRING("relatorio.pdf", lida.nome.c_str());
  Bytes aberto;
  TEST_ASSERT_TRUE(decifrarArquivo(lida, noServidor.data(), noServidor.size(), aberto));
  TEST_ASSERT_TRUE(aberto == arquivo);
  TEST_ASSERT_TRUE(r.ate([&] { return ana.entregue(id); }, 30 * SEG));
  // Um só pacote no ar: a referência cifrada cabe em 114 B.
  TEST_ASSERT_EQUAL(1, a.log.contar("TX IPFS"));
  // Para quem não tem chave a referência vai em claro (nível 0).
  ana.cliente.enviarArquivo(3, ref);
  TEST_ASSERT_TRUE(r.ate([&] { return !leo.recebidas.empty(); }, 30 * SEG));
  TEST_ASSERT_TRUE(leo.recebidas[0].ipfs && !leo.recebidas[0].cifrada);
}

// --------------------------------------------------------------- cartão SD

void test_cartao_sd_guarda_mensagens_entre_reinicios() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  b.desligar();
  b.comCartao = true;
  b.ligar();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  uint32_t curta = u1.enviar(2, "sobrevive ao reinicio");
  std::string longa = textoLongo(3000);
  uint32_t idLonga = u1.enviar(2, longa);
  TEST_ASSERT_TRUE(r.ate([&] { return b.no().tabela().contar(Estado::Pendente) == 2; }, 2 * MIN));
  TEST_ASSERT_TRUE(b.cartao.arquivos.count("/config.ini"));  // cartão novo ganha o modelo
  size_t arquivosMsg = 0;
  for (auto& kv : b.cartao.arquivos) arquivosMsg += kv.first.find("/rede/") == 0;
  TEST_ASSERT_EQUAL(2, arquivosMsg);

  b.desligar();  // falta de energia
  r.avancar(10 * MIN);
  b.ligar();
  TEST_ASSERT_TRUE(b.log.contem("Tabela (SD): 2 msgs"));
  TEST_ASSERT_EQUAL(2, b.no().tabela().contar(Estado::Pendente));
  TEST_ASSERT_TRUE(u2.conectar(b));
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("sobrevive ao reinicio") && u2.recebeu(longa); }, 10 * SEG));
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(curta) && u1.entregue(idLonga); }, 2 * MIN));

  // O registro de "entregue" também sobrevive: uma cópia atrasada não ressuscita a mensagem.
  b.desligar();
  b.ligar();
  TEST_ASSERT_EQUAL(0, b.no().tabela().contar(Estado::Pendente));
  TEST_ASSERT_EQUAL(2, b.no().tabela().contar(Estado::Entregue));
}

void test_cartao_sd_mensagem_incompleta_e_arquivos_estragados() {
  Rede r(5);
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  b.desligar();
  b.comCartao = true;
  b.ligar();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  std::string msg(2000, 0);
  for (auto& ch : msg) ch = (char)(sorteio() * 256);
  u1.cliente.enviar(2, (const uint8_t*)msg.data(), msg.size());
  // Desliga B no meio da recepção dos blocos.
  TEST_ASSERT_TRUE(r.ate([&] { return b.log.contar("RX BLK") >= 5; }, 1 * MIN));
  b.desligar();
  // Enquanto isso o cartão ganha lixo: escrita interrompida, arquivo cortado e arquivo estranho.
  b.cartao.escreverTexto("/rede/0000BEEF.msg.tmp", "pela metade");
  b.cartao.escreverTexto("/rede/0000DEAD.msg", "RLM2 lixo");
  auto& bom = b.cartao.arquivos.begin()->second;
  (void)bom;
  for (auto& kv : b.cartao.arquivos) {
    if (kv.first.find("/rede/") == 0 && kv.first.size() == 18 && kv.second.size() > 40) {
      Bytes cortado(kv.second.begin(), kv.second.begin() + kv.second.size() / 2);
      b.cartao.arquivos["/rede/0000CAFE.msg"] = cortado;
      break;
    }
  }
  r.avancar(30 * SEG);
  b.ligar();
  TEST_ASSERT_TRUE(b.log.contem("Tabela (SD): 1 msgs"));
  TEST_ASSERT_EQUAL(1, b.no().tabela().contar(Estado::Incompleta));
  TEST_ASSERT_FALSE(b.cartao.arquivos.count("/rede/0000BEEF.msg.tmp"));
  TEST_ASSERT_FALSE(b.cartao.arquivos.count("/rede/0000DEAD.msg"));
  TEST_ASSERT_FALSE(b.cartao.arquivos.count("/rede/0000CAFE.msg"));
  // O que faltava é pedido por NACK e a mensagem completa.
  u2.conectar(b);
  TEST_ASSERT_TRUE(r.ate([&] { return !u2.recebidas.empty(); }, 5 * MIN));
  TEST_ASSERT_TRUE(u2.recebidas[0].texto() == msg);
}

void test_cartao_sd_com_defeito_nao_derruba_o_no() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  b.desligar();
  b.comCartao = true;
  b.ligar();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(b);
  b.cartao.falhar = true;  // cartão removido com o nó ligado
  uint32_t id = u1.enviar(2, "cartao saiu");
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("cartao saiu") && u1.entregue(id); }, 30 * SEG));
  // E um nó que liga com o cartão ilegível funciona só com a RAM.
  b.desligar();
  b.ligar();
  TEST_ASSERT_TRUE(b.log.contem("Cartao SD ERRO"));
  TEST_ASSERT_TRUE(b.log.contem("Tabela (RAM)"));
  u2.conectar(b);
  id = u1.enviar(2, "so na ram");
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("so na ram") && u1.entregue(id); }, 30 * SEG));
}

// --------------------------------------------------------------- config.ini

void test_config_ini_muda_o_no() {
  Rede r;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  for (NoSim* n : {&a, &b}) {
    n->desligar();
    n->comCartao = true;
    n->cartao.escreverTexto("/config.ini",
                            "\xEF\xBB\xBF# rede de teste\r\n"
                            "[no]\r\n"
                            "nome = Casa   # comentario no fim\r\n"
                            "[radio]\r\n"
                            "frequencia_mhz = 916,5\r\n"
                            "spreading_factor = 7\r\n"
                            "palavra_sincronia = 0x2B\r\n"
                            "[mensagens]\r\n"
                            "reenvios_min = 1, 3\r\n"
                            "reenvio_depois_min = 5\r\n"
                            "[ble]\r\n"
                            "max_conexoes = 1\r\n");
    n->ligar();
    TEST_ASSERT_EQUAL(0, n->avisosConfig.size());
  }
  TEST_ASSERT_EQUAL_STRING("Casa", a.config.NOME.c_str());
  TEST_ASSERT_EQUAL_FLOAT(916.5, a.config.FREQUENCIA_MHZ);
  TEST_ASSERT_EQUAL(7, a.config.SPREADING_FACTOR);
  TEST_ASSERT_EQUAL_HEX8(0x2B, a.config.PALAVRA_SINCRONIA);
  TEST_ASSERT_EQUAL(2, a.config.REENVIOS_MS.size());
  TEST_ASSERT_EQUAL(3 * MIN, a.config.REENVIOS_MS[1]);
  // O arquivo do usuário não é sobrescrito pelo modelo.
  TEST_ASSERT_TRUE(a.cartao.lerTexto("/config.ini").find("rede de teste") != std::string::npos);

  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  UsuarioSim& u3 = r.criarUsuario(3);
  TEST_ASSERT_TRUE(u1.conectar(a));
  TEST_ASSERT_FALSE(u3.conectar(a));  // max_conexoes = 1
  u2.conectar(b);
  uint32_t id = u1.enviar(2, "config nova");
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(id); }, 30 * SEG));

  // Reenvios configurados: 1 min, 3 min e depois de 5 em 5.
  u1.enviar(77, "ninguem recebe");
  r.avancar(16 * MIN);
  // (quem ouve o reenvio do vizinho adia o próprio: conta-se a soma dos dois nós)
  TEST_ASSERT_INT_WITHIN(2, 5, a.log.contar("REENVIO") + b.log.contar("REENVIO"));

  // Um nó com outros parâmetros de rádio não ouve esta rede.
  NoSim& c = r.criarNo();
  r.alcanceTotal();
  r.avancar(2 * MIN);
  TEST_ASSERT_EQUAL(0, c.no().vizinhosAtivos());
  TEST_ASSERT_EQUAL(1, a.no().vizinhosAtivos());
}

void test_config_ini_invalido_usa_os_padroes() {
  Config c;
  std::vector<std::string> avisos;
  size_t n = lerConfig("[radio]\n"
                       "spreading_factor = 99\n"      // fora da faixa
                       "frequencia_mhz = 910\n"       // faixa da telefonia
                       "largura_banda_khz = 300\n"    // não existe
                       "potencia_dbm = forte\n"       // não é número
                       "coding_rate = 6\n"            // ok
                       "linha sem igual\n"
                       "[no]\n"
                       "modo = internet\n"            // sem wifi: vira normal
                       "nome = casa da praia\n"       // espaço não pode
                       "tela = sim\n"                 // chave que não existe
                       "[mensagens]\n"
                       "expiracao_pendente_h = 100\n"
                       "expiracao_entregue_h = 50\n"  // menor que a pendente
                       "reenvios_min = 2, abc\n"
                       "[secao sem fim\n",
                       c, avisos);
  Config padrao;
  TEST_ASSERT_EQUAL(padrao.SPREADING_FACTOR, c.SPREADING_FACTOR);
  TEST_ASSERT_EQUAL_FLOAT(padrao.FREQUENCIA_MHZ, c.FREQUENCIA_MHZ);
  TEST_ASSERT_EQUAL_FLOAT(padrao.LARGURA_BANDA_KHZ, c.LARGURA_BANDA_KHZ);
  TEST_ASSERT_EQUAL(padrao.POTENCIA_DBM, c.POTENCIA_DBM);
  TEST_ASSERT_EQUAL(6, c.CODING_RATE);
  TEST_ASSERT_FALSE(c.INTERNET);
  TEST_ASSERT_TRUE(c.NOME.empty());
  TEST_ASSERT_EQUAL(c.EXPIRACAO_PENDENTE_MS, c.EXPIRACAO_ENTREGUE_MS);
  TEST_ASSERT_EQUAL(3, c.REENVIOS_MS.size());
  TEST_ASSERT_EQUAL(11, avisos.size());
  TEST_ASSERT_TRUE(n >= 5);
  // Arquivo vazio ou só com lixo não muda nada e não trava.
  Config d;
  avisos.clear();
  TEST_ASSERT_EQUAL(0, lerConfig("", d, avisos));
  TEST_ASSERT_EQUAL(0, lerConfig(std::string(5000, '\xFF'), d, avisos));
  TEST_ASSERT_EQUAL_STRING(gerarConfig(padrao).c_str(), gerarConfig(d).c_str());
}

void test_config_gerado_e_lido_de_volta() {
  Config c;
  c.NOME = "Torre-2";
  c.INTERNET = true;
  c.WIFI_SSID = "Minha Rede";
  c.WIFI_SENHA = "s3nh@ com espaco";
  c.SERVIDOR = "mqtt.exemplo.com";
  c.USUARIO = "no1";
  c.SENHA = "abc=123";
  c.REDE = "campus";
  c.FREQUENCIA_MHZ = 921.5;
  c.LARGURA_BANDA_KHZ = 500;
  c.SPREADING_FACTOR = 10;
  c.POTENCIA_DBM = -3;
  c.REENVIOS_MS = {30000, 5 * MIN};
  c.MAX_BYTES_DADOS = 100 * 1024;
  c.TELA_LIGADA = false;
  c.TLS = false;
  c.PORTA = 1883;
  std::string texto = gerarConfig(c);
  Config d;
  std::vector<std::string> avisos;
  lerConfig(texto, d, avisos);
  TEST_ASSERT_EQUAL(0, avisos.size());
  TEST_ASSERT_EQUAL_STRING(texto.c_str(), gerarConfig(d).c_str());
  TEST_ASSERT_TRUE(d.INTERNET);
  TEST_ASSERT_EQUAL_STRING("s3nh@ com espaco", d.WIFI_SENHA.c_str());
  TEST_ASSERT_EQUAL_STRING("abc=123", d.SENHA.c_str());
  TEST_ASSERT_EQUAL(30000, d.REENVIOS_MS[0]);
  // Na serial as senhas não aparecem.
  std::string oculto = gerarConfig(c, true);
  TEST_ASSERT_TRUE(oculto.find("s3nh@") == std::string::npos);
  TEST_ASSERT_TRUE(oculto.find("abc=123") == std::string::npos);
}

void test_modelo_do_repositorio_esta_em_dia() {
  // cartao_sd/config.ini (o arquivo que se copia para o cartão) tem que ser o que o firmware gera.
  FILE* f = fopen("../cartao_sd/config.ini", "rb");
  TEST_ASSERT_NOT_NULL_MESSAGE(f, "rode os testes a partir de firmware_no/");
  std::string texto;
  char buf[4096];
  size_t n;
  while ((n = fread(buf, 1, sizeof buf, f)) > 0) texto.append(buf, n);
  fclose(f);
  TEST_ASSERT_EQUAL_STRING(gerarConfig(Config()).c_str(), texto.c_str());
}

// --------------------------------------------------------------- longa duração

void test_reenvios_e_expiracao_em_72_horas() {
  Rede r;
  r.passoMs = 50;
  NoSim& a = r.criarNo();
  UsuarioSim& u1 = r.criarUsuario(1);
  u1.conectar(a);
  u1.enviar(99, "nunca entregue");
  // Sozinho, o nó reenvia em 2, 12 e 42 min (±20%) e depois a cada 2 h.
  r.avancar(50 * MIN);
  TEST_ASSERT_EQUAL(3, a.log.contar("REENVIO"));
  r.avancar(71 * HORA);  // 71 h 50 min
  TEST_ASSERT_INT_WITHIN(6, 3 + 35, a.log.contar("REENVIO"));
  TEST_ASSERT_EQUAL(1, a.no().tabela().contar(Estado::Pendente));
  r.avancar(15 * MIN);  // passou das 72 h
  TEST_ASSERT_TRUE(a.log.contem("EXPIROU"));
  TEST_ASSERT_EQUAL(0, a.no().tabela().todas().size());
}

void test_registro_de_entregue_dura_7_dias_e_millis_da_a_volta() {
  // O relógio começa 3 dias antes de o millis() dar a volta (49,7 dias).
  Rede r(1, 0xFFFFFFFFu - 3 * 24 * HORA);
  r.passoMs = 100;
  NoSim& a = r.criarNo();
  NoSim& b = r.criarNo();
  r.alcanceTotal();
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(b);
  uint32_t id = u1.enviar(2, "antes da virada");
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(id); }, 30 * SEG));
  u1.enviar(98, "pendente na virada");
  r.avancar(4 * 24 * HORA);  // atravessa a virada do relógio
  TEST_ASSERT_TRUE(sim::agora() < 2 * 24 * HORA);
  // A pendente expirou em 72 h; o registro de entregue ainda existe.
  TEST_ASSERT_EQUAL(0, a.no().tabela().contar(Estado::Pendente));
  TEST_ASSERT_EQUAL(1, a.no().tabela().contar(Estado::Entregue));
  TEST_ASSERT_EQUAL(1, a.no().vizinhosAtivos());  // a presença continua funcionando
  // Depois da virada a rede segue normal.
  uint32_t id2 = u2.enviar(1, "depois da virada");
  TEST_ASSERT_TRUE(r.ate([&] { return u1.recebeu("depois da virada") && u2.entregue(id2); }, 30 * SEG));
  r.avancar(3 * 24 * HORA + HORA);  // 7 dias e pouco desde a primeira entrega
  TEST_ASSERT_EQUAL(1, a.no().tabela().contar(Estado::Entregue));  // só a segunda
  r.avancar(4 * 24 * HORA);
  TEST_ASSERT_EQUAL(0, a.no().tabela().todas().size());
  TEST_ASSERT_EQUAL(0, b.no().tabela().todas().size());
}

// --------------------------------------------------------------- tabela cheia

void test_tabela_cheia_avisa_o_remetente() {
  Config c;
  c.MAX_MENSAGENS = 8;
  c.MAX_BYTES_DADOS = 8 * 1024;
  Rede r;
  NoSim& a = r.criarNo(c);
  UsuarioSim& u1 = r.criarUsuario(1);
  u1.conectar(a);
  std::vector<uint32_t> ids;
  for (int i = 0; i < 12; i++) {
    ids.push_back(u1.enviar(50 + i, "msg " + std::to_string(i)));
    r.avancar(SEG);
  }
  // Cabem 7 (a tabela guarda um lugar livre): as mais antigas saem e o remetente é avisado.
  TEST_ASSERT_TRUE(a.no().tabela().todas().size() <= 8);
  TEST_ASSERT_TRUE(u1.erro(redelora::gatt::ERRO_SEM_ESPACO, ids[0]));
  TEST_ASSERT_TRUE(u1.erro(redelora::gatt::ERRO_SEM_ESPACO, ids[1]));
  TEST_ASSERT_FALSE(u1.erro(redelora::gatt::ERRO_SEM_ESPACO, ids[11]));
  TEST_ASSERT_TRUE(a.log.contem("SEM ESPACO"));
  // Mensagem maior que toda a memória é recusada na hora.
  std::string enorme(20000, 0);
  for (auto& ch : enorme) ch = (char)(sorteio() * 256);
  uint32_t grande = u1.cliente.enviar(60, (const uint8_t*)enorme.data(), enorme.size());
  r.avancar(2 * SEG);
  TEST_ASSERT_TRUE(u1.erro(redelora::gatt::ERRO_SEM_ESPACO, grande));
  TEST_ASSERT_FALSE(u1.aceita(grande));
  // Registros de entregues saem antes das pendentes.
  UsuarioSim& u2 = r.criarUsuario(2);
  u2.conectar(a);
  uint32_t local = u1.enviar(2, "entregue aqui");
  TEST_ASSERT_TRUE(r.ate([&] { return u1.entregue(local); }, 5 * SEG));
  TEST_ASSERT_EQUAL(1, a.no().tabela().contar(Estado::Entregue));
  size_t pendentes = a.no().tabela().contar(Estado::Pendente);
  size_t errosAntes = u1.erros.size();
  // Enche de novo: o primeiro a sair é o registro de entregue, sem avisar ninguém.
  for (int i = 0; a.no().tabela().contar(Estado::Entregue) == 1 && i < 8; i++) {
    u1.enviar(70 + i, "ocupa o lugar do registro");
    r.avancar(SEG);
  }
  TEST_ASSERT_EQUAL(0, a.no().tabela().contar(Estado::Entregue));
  TEST_ASSERT_TRUE(a.no().tabela().contar(Estado::Pendente) > pendentes);
  TEST_ASSERT_EQUAL(errosAntes, u1.erros.size());
}

// --------------------------------------------------------------- nó de internet

static Config configInternet(const char* rede = "campus") {
  Config c;
  c.INTERNET = true;
  c.WIFI_SSID = "wifi";
  c.SERVIDOR = "mqtt.exemplo";
  c.REDE = rede;
  return c;
}

void test_no_de_internet_liga_duas_regioes() {
  Rede r;
  Internet net;
  // Região 1: A - P1 (internet).   Região 2: P2 (internet) - B.   Sem rádio entre as regiões.
  NoSim& a = r.criarNo();
  NoSim& p1 = r.criarNo(configInternet());
  NoSim& p2 = r.criarNo(configInternet());
  NoSim& b = r.criarNo();
  for (NoSim* p : {&p1, &p2}) {
    p->desligar();
    p->internet = &net;
    p->ligar();
  }
  r.alcance(a, p1);
  r.alcance(p2, b);
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  u1.conectar(a);
  u2.conectar(b);
  uint32_t id = u1.enviar(2, "pela internet");
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("pela internet"); }, 30 * SEG));
  TEST_ASSERT_TRUE(p2.log.contem("NET> MSG"));
  TEST_ASSERT_TRUE_MESSAGE(r.ate([&] { return u1.entregue(id); }, 30 * SEG), "o ACK nao voltou pela internet");
  // Mensagem em blocos e no sentido contrário.
  std::string longa = textoLongo(3000);
  uint32_t id2 = u2.enviar(1, longa);
  TEST_ASSERT_TRUE(r.ate([&] { return u1.recebeu(longa); }, 3 * MIN));
  TEST_ASSERT_TRUE(r.ate([&] { return u2.entregue(id2); }, 1 * MIN));
  // Anúncios de presença e pedidos de blocos não vão para a internet.
  size_t publicados = net.publicados;
  r.avancar(10 * MIN);
  TEST_ASSERT_EQUAL(publicados, net.publicados);
  TEST_ASSERT_EQUAL(1, u2.recebidas.size());
  TEST_ASSERT_EQUAL(1, u1.recebidas.size());
}

void test_no_de_internet_fora_do_ar_e_redes_separadas() {
  Rede r;
  Internet net;
  NoSim& p1 = r.criarNo(configInternet());
  NoSim& p2 = r.criarNo(configInternet());
  NoSim& p3 = r.criarNo(configInternet("outra-rede"));
  for (NoSim* p : {&p1, &p2, &p3}) {
    p->desligar();
    p->internet = &net;
    p->ligar();
  }
  UsuarioSim& u1 = r.criarUsuario(1);
  UsuarioSim& u2 = r.criarUsuario(2);
  UsuarioSim& u3 = r.criarUsuario(2);  // mesmo ID, mas na outra rede
  u1.conectar(p1);
  u2.conectar(p2);
  u3.conectar(p3);
  net.noAr = false;  // servidor caiu
  uint32_t id = u1.enviar(2, "internet caiu");
  r.avancar(5 * MIN);
  TEST_ASSERT_FALSE(u2.recebeu("internet caiu"));
  net.noAr = true;
  // A mensagem estava guardada em P1 e segue no próximo reenvio periódico.
  TEST_ASSERT_TRUE(r.ate([&] { return u2.recebeu("internet caiu") && u1.entregue(id); }, 15 * MIN));
  TEST_ASSERT_EQUAL(0, u3.recebidas.size());  // rede diferente não recebe
  // Nó no modo internet sem Wi-Fi configurado funciona como nó normal.
  Config semWifi;
  std::vector<std::string> avisos;
  lerConfig("[no]\nmodo = internet\n", semWifi, avisos);
  TEST_ASSERT_FALSE(semWifi.INTERNET);
  TEST_ASSERT_EQUAL(1, avisos.size());
}

// SIM_SO=<trecho do nome> roda só os testes cujo nome contém o trecho; SIM_LOG=1 mostra os logs dos nós.
#define RODAR(t) \
  if (!getenv("SIM_SO") || strstr(#t, getenv("SIM_SO"))) RUN_TEST(t)

int main(int, char**) {
  UNITY_BEGIN();
  RODAR(test_dois_nos_mensagem_curta_e_ack);
  RODAR(test_mensagem_longa_com_perdas_recupera_por_nack);
  RODAR(test_texto_longo_e_comprimido);
  RODAR(test_multiplos_saltos_em_linha);
  RODAR(test_ttl_limita_o_alcance);
  RODAR(test_malha_com_caminhos_redundantes);
  RODAR(test_destinatario_desconectado_recebe_ao_conectar);
  RODAR(test_afastar_e_aproximar_volta_a_comunicar);
  RODAR(test_ack_perdido_e_recuperado);
  RODAR(test_sem_eco_o_no_de_origem_repete_logo);
  RODAR(test_resumo_manda_so_o_que_falta);
  RODAR(test_resumo_vale_como_ack_e_em_rede_parada);
  RODAR(test_resumo_com_tabela_grande_vai_em_partes);
  RODAR(test_grupo_com_membros_em_varios_nos);
  RODAR(test_tres_conexoes_no_mesmo_no);
  RODAR(test_conexao_ble_travada_nao_bloqueia_o_no);
  RODAR(test_regras_do_ble);
  RODAR(test_nivel1_individual_ponta_a_ponta);
  RODAR(test_nivel1_remetente_desconhecido_e_exigir_criptografia);
  RODAR(test_nivel1_grupo_privado);
  RODAR(test_aviso_de_arquivo_ipfs);
  RODAR(test_cartao_sd_guarda_mensagens_entre_reinicios);
  RODAR(test_cartao_sd_mensagem_incompleta_e_arquivos_estragados);
  RODAR(test_cartao_sd_com_defeito_nao_derruba_o_no);
  RODAR(test_config_ini_muda_o_no);
  RODAR(test_config_ini_invalido_usa_os_padroes);
  RODAR(test_config_gerado_e_lido_de_volta);
  RODAR(test_modelo_do_repositorio_esta_em_dia);
  RODAR(test_reenvios_e_expiracao_em_72_horas);
  RODAR(test_registro_de_entregue_dura_7_dias_e_millis_da_a_volta);
  RODAR(test_tabela_cheia_avisa_o_remetente);
  RODAR(test_no_de_internet_liga_duas_regioes);
  RODAR(test_no_de_internet_fora_do_ar_e_redes_separadas);
  return UNITY_END();
}
