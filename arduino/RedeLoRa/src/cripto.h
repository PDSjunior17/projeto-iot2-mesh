// Criptografia ponta a ponta (segurança nível 1). Ver docs/criptografia.md.
//
// Mensagem individual: X25519 (chave efêmera + chaves fixas dos dois lados) e
// XChaCha20-Poly1305. Só o destinatário lê, e ele sabe que foi o remetente
// quem escreveu. Grupo privado: chave derivada do nome e da senha com Argon2id.
// Primitivas: Monocypher (monocypher.c, domínio público).
#pragma once

#include <stddef.h>
#include <stdint.h>

#include <string>
#include <vector>

namespace redelora {
namespace cripto {

constexpr size_t TAM_CHAVE = 32;
constexpr size_t SOBRA_INDIVIDUAL = 32 + 16;  // chave efêmera + autenticador
constexpr size_t SOBRA_GRUPO = 24 + 16;       // nonce + autenticador

struct ParDeChaves {
  uint8_t privada[TAM_CHAVE];
  uint8_t publica[TAM_CHAVE];
};

// Sorteia um par de chaves cujo ID (abaixo) não é 0.
void gerarPar(ParDeChaves& par);
// Reconstrói o par a partir da chave privada guardada.
void parDaPrivada(const uint8_t privada[TAM_CHAVE], ParDeChaves& par);

// ID do usuário na rede = 4 primeiros bytes do BLAKE2b-256 da chave pública.
uint32_t idDaChave(const uint8_t publica[TAM_CHAVE]);

// Cifra `dados` para o dono de `pubDestino`. `saida` = efêmera(32) cifrado mac(16).
// `efemera` (32 B aleatórios) só é passada nos testes; em uso normal é sorteada.
bool cifrar(const ParDeChaves& meu, const uint8_t pubDestino[TAM_CHAVE], uint32_t remetente, uint32_t destino,
            uint8_t flags, const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida,
            const uint8_t* efemera = nullptr);
// false = não é para mim, foi adulterada, ou não veio de `pubRemetente`.
bool decifrar(const ParDeChaves& meu, const uint8_t pubRemetente[TAM_CHAVE], uint32_t remetente, uint32_t destino,
              uint8_t flags, const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida);

// Grupo privado: quem sabe o nome e a senha chega à mesma chave e ao mesmo ID.
// Lento de propósito (Argon2id, 32 kB, 4 passadas): calcule uma vez e guarde.
bool chaveDeGrupo(const std::string& nome, const std::string& senha, uint8_t chave[TAM_CHAVE]);
uint32_t idDoGrupo(const uint8_t chave[TAM_CHAVE]);
// `saida` = nonce(24) cifrado mac(16). `nonce` só é passado nos testes.
bool cifrarGrupo(const uint8_t chave[TAM_CHAVE], uint32_t remetente, uint32_t grupo, uint8_t flags,
                 const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida, const uint8_t* nonce = nullptr);
bool decifrarGrupo(const uint8_t chave[TAM_CHAVE], uint32_t remetente, uint32_t grupo, uint8_t flags,
                   const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida);

// Código de contato para QR code ou copiar e colar: "RL1:" + chave pública em
// hexadecimal (64 caracteres) + opcionalmente ":" + nome.
std::string codigoDeContato(const uint8_t publica[TAM_CHAVE], const std::string& nome = "");
bool lerCodigoDeContato(const std::string& codigo, uint8_t publica[TAM_CHAVE], std::string& nome);

}  // namespace cripto
}  // namespace redelora
