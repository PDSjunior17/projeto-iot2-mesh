// Arquivos grandes: o conteúdo vai cifrado para um servidor IPFS e só a
// referência (onde está + a semente da chave) viaja pela rede LoRa, num pacote
// IDI 3. Ver docs/arquivos_ipfs.md.
#pragma once

#include <stddef.h>
#include <stdint.h>

#include <string>
#include <vector>

namespace redelora {

struct ReferenciaArquivo {
  static constexpr size_t TAM_MULTIHASH = 34;  // 0x12 0x20 + SHA-256 (o CID v0 em binário)
  static constexpr size_t TAM_SEMENTE = 16;
  static constexpr size_t MAX_NOME = 15;       // cabe num pacote mesmo com a criptografia nível 1

  uint8_t multihash[TAM_MULTIHASH] = {};
  uint8_t semente[TAM_SEMENTE] = {};
  std::string nome;  // nome do arquivo (cortado em 15 bytes)

  // versão(1)=1 multihash(34) semente(16) nome(0..15)
  std::vector<uint8_t> codificar() const;
  static bool ler(const uint8_t* dados, size_t tam, ReferenciaArquivo& ref);
  // Identificador para a URL do servidor: o multihash em hexadecimal.
  std::string multihashHex() const;
  bool definirMultihashHex(const std::string& hex);
};

// Cifra o arquivo com uma chave derivada de uma semente sorteada (guardada em
// `ref`). `saida` = cifrado ‖ mac(16). `semente` só é passada nos testes.
void cifrarArquivo(const uint8_t* dados, size_t tam, ReferenciaArquivo& ref, std::vector<uint8_t>& saida,
                   const uint8_t* semente = nullptr);
// false = arquivo adulterado ou referência errada.
bool decifrarArquivo(const ReferenciaArquivo& ref, const uint8_t* dados, size_t tam, std::vector<uint8_t>& saida);

}  // namespace redelora
