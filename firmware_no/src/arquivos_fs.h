// IArquivos sobre um sistema de arquivos do Arduino (cartão SD ou LittleFS).
#pragma once

#include <FS.h>

#include "persistencia.h"

class ArquivosFS : public IArquivos {
 public:
  explicit ArquivosFS(fs::FS& fs) : fs_(fs) {}
  bool ler(const std::string& caminho, std::vector<uint8_t>& dados) override;
  bool escrever(const std::string& caminho, const uint8_t* dados, size_t tam) override;
  bool remover(const std::string& caminho) override;
  bool renomear(const std::string& de, const std::string& para) override;
  bool criarDiretorio(const std::string& caminho) override;
  void listar(const std::string& diretorio, std::vector<std::string>& nomes) override;

 private:
  fs::FS& fs_;
};
