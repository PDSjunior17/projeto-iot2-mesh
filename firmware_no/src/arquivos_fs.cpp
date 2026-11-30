#include "arquivos_fs.h"

bool ArquivosFS::ler(const std::string& caminho, std::vector<uint8_t>& dados) {
  if (!fs_.exists(caminho.c_str())) return false;
  File f = fs_.open(caminho.c_str(), FILE_READ);
  if (!f || f.isDirectory()) return false;
  size_t tam = f.size();
  if (tam > 64 * 1024) {  // nenhum arquivo do nó chega perto disso
    f.close();
    return false;
  }
  dados.resize(tam);
  size_t lido = tam ? f.read(dados.data(), tam) : 0;
  f.close();
  return lido == tam;
}

bool ArquivosFS::escrever(const std::string& caminho, const uint8_t* dados, size_t tam) {
  File f = fs_.open(caminho.c_str(), FILE_WRITE);
  if (!f) return false;
  size_t escrito = tam ? f.write(dados, tam) : 0;
  f.close();
  return escrito == tam;
}

bool ArquivosFS::remover(const std::string& caminho) { return fs_.remove(caminho.c_str()); }

bool ArquivosFS::renomear(const std::string& de, const std::string& para) { return fs_.rename(de.c_str(), para.c_str()); }

bool ArquivosFS::criarDiretorio(const std::string& caminho) {
  return fs_.exists(caminho.c_str()) || fs_.mkdir(caminho.c_str());
}

void ArquivosFS::listar(const std::string& diretorio, std::vector<std::string>& nomes) {
  File dir = fs_.open(diretorio.c_str());
  if (!dir || !dir.isDirectory()) return;
  for (File f = dir.openNextFile(); f; f = dir.openNextFile()) {
    if (!f.isDirectory()) {
      // Conforme a versão do core, name() vem com ou sem o caminho.
      std::string n = f.name();
      size_t barra = n.rfind('/');
      nomes.push_back(barra == std::string::npos ? n : n.substr(barra + 1));
    }
    f.close();
  }
  dir.close();
}
