#include "carga_config.h"

OrigemConfig carregarConfig(IArquivos* cartao, IArquivos* interna, Config& c, std::vector<std::string>& avisos) {
  std::vector<uint8_t> dados;
  if (cartao && cartao->ler(ARQUIVO_CONFIG, dados)) {
    lerConfig(std::string(dados.begin(), dados.end()), c, avisos);
    return OrigemConfig::Cartao;
  }
  OrigemConfig origem = OrigemConfig::Padrao;
  if (interna && interna->ler(ARQUIVO_CONFIG, dados)) {
    lerConfig(std::string(dados.begin(), dados.end()), c, avisos);
    origem = OrigemConfig::Interna;
  }
  if (cartao) {
    // Cartão novo: deixa um modelo com o que está valendo agora.
    std::string modelo = gerarConfig(c);
    cartao->escrever(ARQUIVO_CONFIG, (const uint8_t*)modelo.data(), modelo.size());
  }
  return origem;
}
