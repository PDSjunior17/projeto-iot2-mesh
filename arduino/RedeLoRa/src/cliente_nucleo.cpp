#include "cliente_nucleo.h"

#include <algorithm>

#include "ble_gatt.h"
#include "compressao.h"
#include "plataforma.h"

namespace redelora {

namespace {
void escreverU32(std::vector<uint8_t>& b, uint32_t v) {
  for (int i = 0; i < 4; i++) b.push_back(v >> (8 * i));
}
uint32_t lerU32(const uint8_t* p) { return p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24); }
}  // namespace

void NucleoCliente::definirId(uint32_t id) {
  id_ = id;
  if (t_.ligado()) registrar();
}

bool NucleoCliente::adicionarGrupo(uint32_t grupo) {
  if (grupo == 0) return false;
  if (std::find(grupos_.begin(), grupos_.end(), grupo) == grupos_.end()) {
    if (grupos_.size() >= gatt::MAX_GRUPOS) return false;
    grupos_.push_back(grupo);
  }
  if (t_.ligado()) registrar();
  return true;
}

void NucleoCliente::definirIdentidade(const cripto::ParDeChaves& par) {
  par_ = par;
  temIdentidade_ = true;
  definirId(cripto::idDaChave(par.publica));
}

uint32_t NucleoCliente::adicionarContato(const uint8_t publica[cripto::TAM_CHAVE]) {
  uint32_t id = cripto::idDaChave(publica);
  Chave k;
  std::copy(publica, publica + cripto::TAM_CHAVE, k.begin());
  contatos_[id] = k;
  return id;
}

uint32_t NucleoCliente::entrarEmGrupoPrivado(const uint8_t chave[cripto::TAM_CHAVE]) {
  uint32_t id = cripto::idDoGrupo(chave);
  if (!adicionarGrupo(id)) return 0;
  Chave k;
  std::copy(chave, chave + cripto::TAM_CHAVE, k.begin());
  gruposPrivados_[id] = k;
  return id;
}

uint32_t NucleoCliente::entrarEmGrupoPrivado(const std::string& nome, const std::string& senha) {
  uint8_t chave[cripto::TAM_CHAVE];
  if (!cripto::chaveDeGrupo(nome, senha, chave)) return 0;
  return entrarEmGrupoPrivado(chave);
}

bool NucleoCliente::registrar() {
  if (!t_.ligado() || id_ == 0) return false;
  std::vector<uint8_t> cmd{gatt::CMD_REGISTRAR};
  escreverU32(cmd, id_);
  cmd.push_back(grupos_.size());
  for (uint32_t g : grupos_) escreverU32(cmd, g);
  return t_.escreverControle(cmd.data(), cmd.size());
}

uint32_t NucleoCliente::despachar(const Envelope& base, Idi idi, const uint8_t* dados, size_t tam) {
  Envelope env = base;
  do env.msgId = aleatorio32();
  while (env.msgId == 0);
  std::vector<Bytes> pacotes;
  if (idi == Idi::Ipfs) {
    Pacote p;
    p.idi = Idi::Ipfs;
    p.flags = env.flags;
    p.msgId = env.msgId;
    p.destino = env.destino;
    p.remetente = env.remetente;
    p.dados = dados;
    p.tamDados = tam;
    uint8_t buf[MAX_PACOTE];
    size_t n = codificar(p, buf, sizeof buf);
    if (!n) return 0;
    pacotes.emplace_back(buf, buf + n);
  } else if (!fragmentar(env, dados, tam, pacotes)) {
    return 0;
  }
  for (auto& p : pacotes)
    if (!t_.escreverPacote(p.data(), p.size())) return 0;
  return env.msgId;
}

uint32_t NucleoCliente::enviar(uint32_t destino, const uint8_t* dados, size_t tam, bool grupo) {
  if (!t_.ligado() || destino == 0 || id_ == 0) return 0;
  uint8_t flags = grupo ? flag::Grupo : 0;
  std::vector<uint8_t> comp;
  comprimir(dados, tam, comp);
  if (comp.size() < tam) {  // texto curto pode crescer ao comprimir: nesse caso vai cru
    flags |= flag::Comprimido;
    dados = comp.data();
    tam = comp.size();
  }
  // Nível 1: cifra depois de comprimir (texto cifrado não comprime).
  std::vector<uint8_t> cif;
  if (!proteger(destino, grupo, flags, dados, tam, cif)) return 0;
  return despachar(Envelope(0, destino, id_, flags, TTL_PADRAO), Idi::Mensagem, dados, tam);
}

bool NucleoCliente::proteger(uint32_t destino, bool grupo, uint8_t& flags, const uint8_t*& dados, size_t& tam,
                             std::vector<uint8_t>& cif) {
  bool ok = true, cifrou = false;
  if (grupo) {
    auto g = gruposPrivados_.find(destino);
    if (g != gruposPrivados_.end()) {
      flags |= flag::Nivel1;
      ok = cripto::cifrarGrupo(g->second.data(), id_, destino, flags, dados, tam, cif);
      cifrou = true;
    }
  } else {
    auto c = contatos_.find(destino);
    if (temIdentidade_ && c != contatos_.end()) {
      flags |= flag::Nivel1;
      ok = cripto::cifrar(par_, c->second.data(), id_, destino, flags, dados, tam, cif);
      cifrou = true;
    } else if (exigirCripto_) {
      return false;  // sem a chave do destinatário: não manda em claro
    }
  }
  if (!ok) return false;
  if (cifrou) dados = cif.data(), tam = cif.size();
  return true;
}

uint32_t NucleoCliente::enviarTexto(uint32_t destino, const std::string& texto, bool grupo) {
  return enviar(destino, (const uint8_t*)texto.data(), texto.size(), grupo);
}

uint32_t NucleoCliente::enviarArquivo(uint32_t destino, const ReferenciaArquivo& ref, bool grupo) {
  if (!t_.ligado() || destino == 0 || id_ == 0) return 0;
  std::vector<uint8_t> corpo = ref.codificar(), cif;
  const uint8_t* dados = corpo.data();
  size_t tam = corpo.size();
  uint8_t flags = grupo ? flag::Grupo : 0;
  if (!proteger(destino, grupo, flags, dados, tam, cif) || tam > MAX_DADOS_MSG) return 0;
  return despachar(Envelope(0, destino, id_, flags, TTL_PADRAO), Idi::Ipfs, dados, tam);
}

void NucleoCliente::manter() {
  uint32_t agora = agoraMs();
  if (agora - ultimaLimpeza_ < 10000) return;
  ultimaLimpeza_ = agora;
  remontador_.limpar(agora, 60000);
}

void NucleoCliente::notificacaoControle(const uint8_t* d, size_t tam) {
  if (tam < 2) return;
  switch (d[0]) {
    case gatt::EVT_REGISTRADO:
      if (cbRegistrado_) cbRegistrado_(d[1]);
      break;
    case gatt::EVT_ACEITA:
      if (tam >= 5 && cbAceita_) cbAceita_(lerU32(d + 1));
      break;
    case gatt::EVT_ENTREGUE:
      if (tam >= 5 && cbEntregue_) cbEntregue_(lerU32(d + 1));
      break;
    case gatt::EVT_ERRO:
      if (tam >= 6 && cbErro_) cbErro_(d[1], lerU32(d + 2));
      break;
  }
}

void NucleoCliente::notificacaoPacote(const uint8_t* d, size_t tam) {
  Pacote p;
  if (!decodificar(d, tam, p)) return;
  MensagemCompleta mc;
  if (!remontador_.alimentar(p, agoraMs(), mc)) return;

  uint32_t id = mc.env.msgId;
  bool repetida = std::find(recebidas_.begin(), recebidas_.end(), id) != recebidas_.end();
  if (!repetida) {
    MensagemRecebida m;
    m.msgId = id;
    m.remetente = mc.env.remetente;
    m.destino = mc.env.destino;
    m.grupo = mc.env.flags & flag::Grupo;
    m.ipfs = mc.idi == Idi::Ipfs;
    bool ok = true;
    if (mc.env.flags & flag::Nivel1) {
      // Abre com a chave do grupo ou com a do remetente. Sem a chave certa a
      // mensagem é entregue como ilegível (e confirmada: tentar de novo não adianta).
      m.cifrada = true;
      std::vector<uint8_t> claro;
      bool abriu = false;
      if (m.grupo) {
        auto g = gruposPrivados_.find(m.destino);
        abriu = g != gruposPrivados_.end() && cripto::decifrarGrupo(g->second.data(), m.remetente, m.destino, mc.env.flags,
                                                                   mc.dados.data(), mc.dados.size(), claro);
      } else {
        auto c = contatos_.find(m.remetente);
        abriu = temIdentidade_ && c != contatos_.end() &&
                cripto::decifrar(par_, c->second.data(), m.remetente, m.destino, mc.env.flags, mc.dados.data(),
                                 mc.dados.size(), claro);
      }
      if (abriu) mc.dados = std::move(claro);
      else m.ilegivel = true;
    }
    // Aplicação que exige criptografia não vê mensagens em claro (remetente não comprovado).
    bool descartar = exigirCripto_ && !m.cifrada;
    if (m.ilegivel || descartar) m.dados.clear();
    else if (mc.env.flags & flag::Comprimido) ok = descomprimir(mc.dados.data(), mc.dados.size(), m.dados);
    else m.dados = std::move(mc.dados);
    if (!ok) return;  // não confirma: o nó tenta entregar de novo depois
    recebidas_.push_back(id);
    if (recebidas_.size() > 32) recebidas_.pop_front();
    if (cbMensagem_ && !descartar) cbMensagem_(m);
  }
  // Confirma (também as repetidas, caso a confirmação anterior tenha se perdido).
  std::vector<uint8_t> cmd{gatt::CMD_CONFIRMAR};
  escreverU32(cmd, id);
  if (t_.ligado()) t_.escreverControle(cmd.data(), cmd.size());
}

}  // namespace redelora
