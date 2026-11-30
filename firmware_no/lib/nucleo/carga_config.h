// De onde vem a configuração do nó ao ligar.
#pragma once

#include <string>
#include <vector>

#include "configuracao.h"
#include "persistencia.h"

constexpr const char* ARQUIVO_CONFIG = "/config.ini";

enum class OrigemConfig { Padrao, Cartao, Interna };

// Procura /config.ini no cartão SD e, se não houver cartão ou arquivo, na
// memória interna; aplica sobre `c` (que já deve ter os padrões). Um cartão sem
// o arquivo recebe um config.ini comentado com os valores em uso, pronto para
// editar. `cartao` e `interna` podem ser nulos.
OrigemConfig carregarConfig(IArquivos* cartao, IArquivos* interna, Config& c, std::vector<std::string>& avisos);
