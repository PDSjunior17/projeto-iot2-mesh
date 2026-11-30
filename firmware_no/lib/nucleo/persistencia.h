// Persistência da tabela de mensagens.
//
// Sem cartão SD a tabela vive só na RAM (PersistenciaRAM) e se perde ao
// reiniciar. Com cartão, PersistenciaArquivos guarda um arquivo por mensagem
// em /rede/<msgId>.msg (formato em docs/firmware_no.md). A classe só conhece a
// interface IArquivos, então a mesma lógica roda no cartão SD e nos testes do PC.
#pragma once

#include <string>
#include <vector>

#include "configuracao.h"
#include "tabela.h"

class Persistencia {
 public:
  virtual ~Persistencia() = default;
  virtual bool iniciar() = 0;
  virtual void salvar(const Mensagem& m) = 0;
  virtual void remover(uint32_t msgId) = 0;
  virtual size_t carregar(Tabela& t, const Config& c, uint32_t agoraMs) = 0;  // retorna quantas carregou
  virtual const char* nome() const = 0;
};

// Sem persistência: a tabela já está na RAM.
class PersistenciaRAM : public Persistencia {
 public:
  bool iniciar() override { return true; }
  void salvar(const Mensagem&) override {}
  void remover(uint32_t) override {}
  size_t carregar(Tabela&, const Config&, uint32_t) override { return 0; }
  const char* nome() const override { return "RAM"; }
};

// Sistema de arquivos mínimo (cartão SD, memória interna ou pasta do PC).
class IArquivos {
 public:
  virtual ~IArquivos() = default;
  virtual bool ler(const std::string& caminho, std::vector<uint8_t>& dados) = 0;
  virtual bool escrever(const std::string& caminho, const uint8_t* dados, size_t tam) = 0;
  virtual bool remover(const std::string& caminho) = 0;
  virtual bool renomear(const std::string& de, const std::string& para) = 0;
  virtual bool criarDiretorio(const std::string& caminho) = 0;
  // Nomes (sem o diretório) dos arquivos de `diretorio`.
  virtual void listar(const std::string& diretorio, std::vector<std::string>& nomes) = 0;
};

// Mensagem <-> bytes do arquivo. `agoraMs` entra para guardar a idade da
// mensagem: a placa não tem relógio, então ao carregar a idade continua de
// onde estava na última gravação.
std::vector<uint8_t> serializarMensagem(const Mensagem& m, uint32_t agoraMs);
bool desserializarMensagem(const uint8_t* d, size_t tam, Mensagem& m, uint32_t agoraMs);

class PersistenciaArquivos : public Persistencia {
 public:
  explicit PersistenciaArquivos(IArquivos& arquivos, const char* nome = "SD") : fs_(arquivos), nome_(nome) {}
  bool iniciar() override;
  void salvar(const Mensagem& m) override;
  void remover(uint32_t msgId) override;
  size_t carregar(Tabela& t, const Config& c, uint32_t agoraMs) override;
  const char* nome() const override { return nome_; }

  size_t falhasDeEscrita() const { return falhas_; }

 private:
  IArquivos& fs_;
  const char* nome_;
  bool ok_ = false;
  size_t falhas_ = 0;
};
