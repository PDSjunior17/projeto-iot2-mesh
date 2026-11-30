// Lógica do dispositivo de usuário, sem depender do Bluetooth: registra,
// comprime, divide em blocos, remonta, confirma e avisa a aplicação.
// ClienteRedeLoRa (ESP32) liga este núcleo ao NimBLE; no PC o simulador liga a
// um nó simulado, e é assim que as aplicações são testadas sem hardware.
#pragma once

#include <deque>
#include <array>
#include <functional>
#include <map>
#include <string>
#include <vector>

#include "arquivo.h"
#include "cripto.h"
#include "fragmentacao.h"

namespace redelora {

// Como os pacotes chegam ao nó (as três características BLE da especificação).
class TransporteCliente {
 public:
  virtual ~TransporteCliente() = default;
  virtual bool ligado() = 0;
  virtual bool escreverPacote(const uint8_t* dados, size_t tam) = 0;    // característica "pacote entrada"
  virtual bool escreverControle(const uint8_t* dados, size_t tam) = 0;  // característica "controle"
};

struct MensagemRecebida {
  uint32_t msgId = 0;
  uint32_t remetente = 0;
  uint32_t destino = 0;  // o meu ID ou o ID do grupo
  bool grupo = false;
  bool ipfs = false;     // dados = referência de um arquivo no servidor IPFS (ReferenciaArquivo)
  bool cifrada = false;  // veio com criptografia ponta a ponta (nível 1)
  bool ilegivel = false; // cifrada e não foi possível abrir (falta a chave do remetente ou do grupo)
  std::vector<uint8_t> dados;
  std::string texto() const { return std::string(dados.begin(), dados.end()); }
};

class NucleoCliente {
 public:
  explicit NucleoCliente(TransporteCliente& transporte) : t_(transporte) {}

  void definirId(uint32_t id);  // 4 bytes, diferente de 0
  uint32_t id() const { return id_; }
  bool adicionarGrupo(uint32_t grupo);  // máximo 8
  void limparGrupos() { grupos_.clear(); }
  const std::vector<uint32_t>& grupos() const { return grupos_; }

  // ---- Criptografia ponta a ponta (nível 1), opcional ----
  // Com identidade, o ID passa a ser derivado da chave pública e as mensagens
  // para contatos conhecidos saem cifradas automaticamente.
  void definirIdentidade(const cripto::ParDeChaves& par);
  bool temIdentidade() const { return temIdentidade_; }
  const cripto::ParDeChaves& identidade() const { return par_; }
  // Chave pública de alguém (do QR code / código de contato). Retorna o ID dele.
  uint32_t adicionarContato(const uint8_t publica[cripto::TAM_CHAVE]);
  bool conheceContato(uint32_t id) const { return contatos_.count(id) > 0; }
  // Entra num grupo privado. Retorna o ID do grupo (0 = sem espaço ou sem memória).
  // A versão com nome e senha é lenta (Argon2id); guarde a chave e use a outra.
  uint32_t entrarEmGrupoPrivado(const std::string& nome, const std::string& senha);
  uint32_t entrarEmGrupoPrivado(const uint8_t chave[cripto::TAM_CHAVE]);
  // true: nada trafega em claro. enviar() falha (retorna 0) se não tiver a chave do
  // destinatário, e mensagens recebidas sem criptografia são descartadas (qualquer
  // um pode forjar o remetente de uma mensagem em claro).
  void exigirCriptografia(bool exigir) { exigirCripto_ = exigir; }

  // Envia ID e grupos ao nó. Chamar depois de conectar.
  bool registrar();

  // Retornam o msgId (0 = erro: desconectado ou mensagem grande demais).
  uint32_t enviar(uint32_t destino, const uint8_t* dados, size_t tam, bool grupo = false);
  uint32_t enviarTexto(uint32_t destino, const std::string& texto, bool grupo = false);
  // Avisa o destinatário de um arquivo guardado no servidor IPFS (ver arquivo.h).
  // Vai cifrada (nível 1) se houver a chave do destinatário ou do grupo.
  uint32_t enviarArquivo(uint32_t destino, const ReferenciaArquivo& ref, bool grupo = false);

  void aoReceberMensagem(std::function<void(const MensagemRecebida&)> cb) { cbMensagem_ = cb; }
  void aoAceitar(std::function<void(uint32_t msgId)> cb) { cbAceita_ = cb; }     // o nó vai transmitir
  void aoEntregar(std::function<void(uint32_t msgId)> cb) { cbEntregue_ = cb; }  // o destinatário confirmou
  void aoRegistrar(std::function<void(uint8_t pendentes)> cb) { cbRegistrado_ = cb; }
  void aoErro(std::function<void(uint8_t codigo, uint32_t msgId)> cb) { cbErro_ = cb; }

  // O transporte entrega aqui o que o nó notificou.
  void notificacaoControle(const uint8_t* d, size_t tam);
  void notificacaoPacote(const uint8_t* d, size_t tam);
  // Chamar de vez em quando: descarta mensagens em blocos que nunca completaram.
  void manter();

 private:
  uint32_t despachar(const Envelope& env, Idi idi, const uint8_t* dados, size_t tam);
  // Cifra se houver chave para o destino. false = não pode enviar.
  bool proteger(uint32_t destino, bool grupo, uint8_t& flags, const uint8_t*& dados, size_t& tam, std::vector<uint8_t>& cif);

  TransporteCliente& t_;
  uint32_t id_ = 0;
  bool temIdentidade_ = false, exigirCripto_ = false;
  cripto::ParDeChaves par_ = {};
  using Chave = std::array<uint8_t, cripto::TAM_CHAVE>;
  std::map<uint32_t, Chave> contatos_, gruposPrivados_;
  std::vector<uint32_t> grupos_;
  Remontador remontador_;
  std::deque<uint32_t> recebidas_;  // ignora cópias repetidas
  uint32_t ultimaLimpeza_ = 0;

  std::function<void(const MensagemRecebida&)> cbMensagem_;
  std::function<void(uint32_t)> cbAceita_, cbEntregue_;
  std::function<void(uint8_t)> cbRegistrado_;
  std::function<void(uint8_t, uint32_t)> cbErro_;
};

}  // namespace redelora
