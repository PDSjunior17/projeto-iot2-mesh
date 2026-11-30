// Criptografia nível 1: o C++ (Monocypher) tem que dar exatamente os mesmos
// bytes dos vetores gerados com a libsodium (tools/gerar_vetores_cripto.py),
// os mesmos usados pelo teste do Dart.
#include <unity.h>

#include <stdlib.h>
#include <string.h>

#include <string>

#include "arquivo.h"
#include "cripto.h"
#include "plataforma.h"
#include "protocolo.h"
#include "vetores_cripto.h"

using namespace redelora;
using namespace redelora::cripto;
using Bytes = std::vector<uint8_t>;

// Relógio e sorteio do PC para este teste.
namespace redelora {
uint32_t agoraMs() { return 0; }
uint32_t aleatorio32() { return ((uint32_t)rand() << 16) ^ (uint32_t)rand(); }
}  // namespace redelora

static Bytes deHex(const char* h) {
  Bytes b;
  for (size_t i = 0; h[i] && h[i + 1]; i += 2) {
    char t[3] = {h[i], h[i + 1], 0};
    b.push_back(strtoul(t, nullptr, 16));
  }
  return b;
}

static ParDeChaves par(int i) {
  ParDeChaves p;
  parDaPrivada(deHex(USUARIOS_CRIPTO[i].privada).data(), p);
  return p;
}

void setUp() {}
void tearDown() {}

void test_chaves_e_ids() {
  for (int i = 0; i < 2; i++) {
    ParDeChaves p = par(i);
    Bytes pub = deHex(USUARIOS_CRIPTO[i].publica);
    TEST_ASSERT_EQUAL_MEMORY(pub.data(), p.publica, 32);
    TEST_ASSERT_EQUAL_HEX32(USUARIOS_CRIPTO[i].id, idDaChave(p.publica));
  }
  // Chaves geradas: sempre diferentes, ID nunca 0.
  ParDeChaves x, y;
  gerarPar(x);
  gerarPar(y);
  TEST_ASSERT_NOT_EQUAL(0, idDaChave(x.publica));
  TEST_ASSERT_TRUE(memcmp(x.privada, y.privada, 32) != 0);
}

void test_individual_igual_aos_vetores() {
  ParDeChaves a = par(0), b = par(1);
  for (const auto& v : VETORES_INDIVIDUAIS) {
    Bytes claro = deHex(v.claro), esperado = deHex(v.cifrado), efemera = deHex(v.efemera), saida, volta;
    TEST_ASSERT_TRUE(cifrar(a, b.publica, v.remetente, v.destino, v.flags, claro.data(), claro.size(), saida, efemera.data()));
    TEST_ASSERT_EQUAL_MESSAGE(esperado.size(), saida.size(), v.nome);
    TEST_ASSERT_EQUAL_MEMORY_MESSAGE(esperado.data(), saida.data(), saida.size(), v.nome);
    TEST_ASSERT_EQUAL(claro.size() + SOBRA_INDIVIDUAL, saida.size());
    TEST_ASSERT_TRUE_MESSAGE(decifrar(b, a.publica, v.remetente, v.destino, v.flags, esperado.data(), esperado.size(), volta), v.nome);
    TEST_ASSERT_EQUAL(claro.size(), volta.size());
    if (!claro.empty()) TEST_ASSERT_EQUAL_MEMORY(claro.data(), volta.data(), claro.size());
  }
}

void test_individual_recusa_o_que_nao_confere() {
  ParDeChaves a = par(0), b = par(1), c;
  gerarPar(c);
  const auto& v = VETORES_INDIVIDUAIS[0];
  Bytes cif = deHex(v.cifrado), saida;
  // Outro destinatário não lê.
  TEST_ASSERT_FALSE(decifrar(c, a.publica, v.remetente, v.destino, v.flags, cif.data(), cif.size(), saida));
  // Quem diz ser o remetente tem que ser o dono da chave.
  TEST_ASSERT_FALSE(decifrar(b, c.publica, v.remetente, v.destino, v.flags, cif.data(), cif.size(), saida));
  // Remetente, destino ou flags trocados no cabeçalho.
  TEST_ASSERT_FALSE(decifrar(b, a.publica, v.remetente + 1, v.destino, v.flags, cif.data(), cif.size(), saida));
  TEST_ASSERT_FALSE(decifrar(b, a.publica, v.remetente, v.destino + 1, v.flags, cif.data(), cif.size(), saida));
  TEST_ASSERT_FALSE(decifrar(b, a.publica, v.remetente, v.destino, v.flags | flag::Comprimido, cif.data(), cif.size(), saida));
  // Qualquer bit alterado, em qualquer posição.
  for (size_t i = 0; i < cif.size(); i += 5) {
    Bytes ruim = cif;
    ruim[i] ^= 0x01;
    TEST_ASSERT_FALSE(decifrar(b, a.publica, v.remetente, v.destino, v.flags, ruim.data(), ruim.size(), saida));
  }
  // Cortada ou curta demais.
  TEST_ASSERT_FALSE(decifrar(b, a.publica, v.remetente, v.destino, v.flags, cif.data(), cif.size() - 1, saida));
  TEST_ASSERT_FALSE(decifrar(b, a.publica, v.remetente, v.destino, v.flags, cif.data(), 47, saida));
  TEST_ASSERT_FALSE(decifrar(b, a.publica, v.remetente, v.destino, v.flags, cif.data(), 0, saida));
  // Chave pública inválida (ponto de ordem baixa) é recusada.
  uint8_t zero[32] = {};
  TEST_ASSERT_FALSE(cifrar(a, zero, 1, 2, flag::Nivel1, cif.data(), 4, saida));
  // Duas cifragens da mesma mensagem nunca saem iguais.
  Bytes s1, s2;
  cifrar(a, b.publica, 1, 2, flag::Nivel1, cif.data(), 10, s1);
  cifrar(a, b.publica, 1, 2, flag::Nivel1, cif.data(), 10, s2);
  TEST_ASSERT_TRUE(s1 != s2);
  TEST_ASSERT_TRUE(decifrar(b, a.publica, 1, 2, flag::Nivel1, s2.data(), s2.size(), saida));
}

void test_grupo_igual_aos_vetores() {
  for (const auto& v : VETORES_GRUPO) {
    uint8_t chave[32];
    TEST_ASSERT_TRUE(chaveDeGrupo(v.nome, v.senha, chave));
    Bytes esperada = deHex(v.chave);
    TEST_ASSERT_EQUAL_MEMORY_MESSAGE(esperada.data(), chave, 32, v.nome);
    TEST_ASSERT_EQUAL_HEX32(v.id, idDoGrupo(chave));
    Bytes claro = deHex(v.claro), cif = deHex(v.cifrado), nonce = deHex(v.nonce), saida, volta;
    TEST_ASSERT_TRUE(cifrarGrupo(chave, v.remetente, v.id, v.flags, claro.data(), claro.size(), saida, nonce.data()));
    TEST_ASSERT_EQUAL(cif.size(), saida.size());
    TEST_ASSERT_EQUAL_MEMORY(cif.data(), saida.data(), cif.size());
    TEST_ASSERT_TRUE(decifrarGrupo(chave, v.remetente, v.id, v.flags, cif.data(), cif.size(), volta));
    TEST_ASSERT_TRUE(volta == claro);
    // Senha errada, nome errado ou remetente trocado: não abre.
    uint8_t outra[32];
    chaveDeGrupo(v.nome, std::string(v.senha) + "x", outra);
    TEST_ASSERT_FALSE(decifrarGrupo(outra, v.remetente, v.id, v.flags, cif.data(), cif.size(), volta));
    chaveDeGrupo(std::string(v.nome) + "x", v.senha, outra);
    TEST_ASSERT_TRUE(memcmp(outra, chave, 32) != 0);
    TEST_ASSERT_FALSE(decifrarGrupo(chave, v.remetente + 1, v.id, v.flags, cif.data(), cif.size(), volta));
    TEST_ASSERT_FALSE(decifrarGrupo(chave, v.remetente, v.id, v.flags, cif.data(), 39, volta));
  }
}

void test_codigo_de_contato() {
  for (const auto& u : USUARIOS_CRIPTO) {
    Bytes pub = deHex(u.publica);
    uint8_t lida[32];
    std::string nome;
    TEST_ASSERT_TRUE(lerCodigoDeContato(u.codigo, lida, nome));
    TEST_ASSERT_EQUAL_MEMORY(pub.data(), lida, 32);
    TEST_ASSERT_EQUAL_STRING(u.codigo, codigoDeContato(lida, nome).c_str());
  }
  uint8_t k[32];
  std::string n;
  TEST_ASSERT_FALSE(lerCodigoDeContato("", k, n));
  TEST_ASSERT_FALSE(lerCodigoDeContato("RL1:abcd", k, n));
  TEST_ASSERT_FALSE(lerCodigoDeContato("RL2:" + std::string(64, 'a'), k, n));
  TEST_ASSERT_FALSE(lerCodigoDeContato("RL1:" + std::string(63, 'a') + "g", k, n));
  TEST_ASSERT_FALSE(lerCodigoDeContato("RL1:" + std::string(64, 'a') + "xNome", k, n));
  TEST_ASSERT_TRUE(lerCodigoDeContato("RL1:" + std::string(64, 'A') + ":João da Silva: o primo", k, n));
  TEST_ASSERT_EQUAL_STRING("João da Silva: o primo", n.c_str());
}

void test_arquivo_igual_aos_vetores() {
  for (const auto& v : VETORES_ARQUIVO) {
    Bytes claro = deHex(v.claro), cif = deHex(v.cifrado), semente = deHex(v.semente), refBytes = deHex(v.referencia);
    ReferenciaArquivo ref;
    Bytes saida, volta;
    cifrarArquivo(claro.data(), claro.size(), ref, saida, semente.data());
    TEST_ASSERT_TRUE_MESSAGE(saida == cif, v.nome);
    TEST_ASSERT_TRUE(ref.definirMultihashHex(v.multihash));
    ref.nome = v.nome;
    TEST_ASSERT_TRUE_MESSAGE(ref.codificar() == refBytes, v.nome);
    // A referência cabe num pacote mesmo com a criptografia nível 1 por cima.
    TEST_ASSERT_TRUE(refBytes.size() + cripto::SOBRA_INDIVIDUAL <= MAX_DADOS_MSG);
    ReferenciaArquivo lida;
    TEST_ASSERT_TRUE(ReferenciaArquivo::ler(refBytes.data(), refBytes.size(), lida));
    TEST_ASSERT_EQUAL_STRING(v.nome, lida.nome.c_str());
    TEST_ASSERT_EQUAL_STRING(v.multihash, lida.multihashHex().c_str());
    TEST_ASSERT_TRUE(decifrarArquivo(lida, cif.data(), cif.size(), volta));
    TEST_ASSERT_TRUE(volta == claro);
    // Arquivo adulterado no servidor, ou semente errada: não abre.
    Bytes ruim = cif;
    ruim[ruim.size() / 2] ^= 1;
    TEST_ASSERT_FALSE(decifrarArquivo(lida, ruim.data(), ruim.size(), volta));
    lida.semente[0] ^= 1;
    TEST_ASSERT_FALSE(decifrarArquivo(lida, cif.data(), cif.size(), volta));
    TEST_ASSERT_FALSE(decifrarArquivo(lida, cif.data(), 15, volta));
  }
  // Referências malformadas são recusadas.
  Bytes r = deHex(VETORES_ARQUIVO[0].referencia);
  ReferenciaArquivo x;
  TEST_ASSERT_FALSE(ReferenciaArquivo::ler(r.data(), 50, x));  // curta
  Bytes versao = r;
  versao[0] = 2;
  TEST_ASSERT_FALSE(ReferenciaArquivo::ler(versao.data(), versao.size(), x));
  Bytes hash = r;
  hash[1] = 0x11;  // não é SHA-256
  TEST_ASSERT_FALSE(ReferenciaArquivo::ler(hash.data(), hash.size(), x));
  Bytes longa(1 + 34 + 16 + 16, 1);
  longa[1] = 0x12, longa[2] = 0x20;
  TEST_ASSERT_FALSE(ReferenciaArquivo::ler(longa.data(), longa.size(), x));  // nome com 16 bytes
  TEST_ASSERT_FALSE(x.definirMultihashHex("1220abcd"));
  // Duas cifragens do mesmo arquivo usam sementes diferentes.
  ReferenciaArquivo a, b;
  Bytes sa, sb;
  cifrarArquivo(r.data(), r.size(), a, sa);
  cifrarArquivo(r.data(), r.size(), b, sb);
  TEST_ASSERT_TRUE(sa != sb);
}

int main(int, char**) {
  srand(12345);
  UNITY_BEGIN();
  RUN_TEST(test_chaves_e_ids);
  RUN_TEST(test_individual_igual_aos_vetores);
  RUN_TEST(test_individual_recusa_o_que_nao_confere);
  RUN_TEST(test_grupo_igual_aos_vetores);
  RUN_TEST(test_codigo_de_contato);
  RUN_TEST(test_arquivo_igual_aos_vetores);
  return UNITY_END();
}
