#include "configuracao.h"

#include <ctype.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

namespace {

enum Tipo { U32, U16, U8, I8, TAM, F32, BOOL, TEXTO, MODO, LISTA };

struct Chave {
  const char* secao;
  const char* nome;
  Tipo tipo;
  size_t deslocamento;  // posição do campo dentro de Config
  double min, max;
  double escala;        // valor do arquivo x escala = valor guardado
  const char* ajuda;
};

#define CAMPO(c) offsetof(Config, c)

// A ordem aqui é a ordem do arquivo gerado.
const Chave CHAVES[] = {
    {"no", "nome", TEXTO, CAMPO(NOME), 0, 20, 1,
     "Nome do no (aparece no Bluetooth como RL-<nome> e no display). Vazio = final do MAC."},
    {"no", "modo", MODO, CAMPO(INTERNET), 0, 0, 1,
     "normal = so LoRa e Bluetooth | internet = tambem liga esta rede a outras pela internet (precisa de [wifi] e [internet])."},
    {"no", "display", BOOL, CAMPO(TELA_LIGADA), 0, 1, 1, "Liga (sim) ou desliga (nao) o display OLED."},
    {"no", "log_serial", BOOL, CAMPO(LOG_SERIAL), 0, 1, 1, "Envia os logs pela porta serial (USB)."},
    {"no", "bateria_mah", U16, CAMPO(BATERIA_MAH), 0, 20000, 1,
     "Capacidade da bateria em mAh, para o display mostrar o tempo restante. 0 = sem bateria."},
    {"no", "consumo_ma", U16, CAMPO(CONSUMO_MA), 0, 2000, 1,
     "Consumo medio do no em mA. 0 = estimado (100 mA; 150 com internet; -10 sem display)."},

    {"radio", "frequencia_mhz", F32, CAMPO(FREQUENCIA_MHZ), 902.0, 928.0, 1,
     "Frequencia central. O canal inteiro deve caber em 902-907.5 ou 915-928 MHz. Igual em todos os nos da rede."},
    {"radio", "largura_banda_khz", F32, CAMPO(LARGURA_BANDA_KHZ), 125, 500, 1, "125, 250 ou 500. Use 500: abaixo disso a Anatel exige salto de frequencia."},
    {"radio", "spreading_factor", U8, CAMPO(SPREADING_FACTOR), 7, 12, 1,
     "7 (rapido, menor alcance) a 12 (lento, maior alcance)."},
    {"radio", "coding_rate", U8, CAMPO(CODING_RATE), 5, 8, 1, "5 a 8 (4/5 a 4/8)."},
    {"radio", "potencia_dbm", I8, CAMPO(POTENCIA_DBM), -9, 22, 1,
     "Potencia de transmissao, -9 a 22. Acima de 10 use sempre antena."},
    {"radio", "palavra_sincronia", U8, CAMPO(PALAVRA_SINCRONIA), 0, 255, 1,
     "Separa redes diferentes na mesma frequencia (0x12 = rede privada; 0x34 e do LoRaWAN)."},
    {"radio", "preambulo", U16, CAMPO(PREAMBULO), 6, 64, 1, "Simbolos de preambulo."},

    {"acesso", "atraso_tx_min_ms", U32, CAMPO(ATRASO_TX_MIN_MS), 0, 60000, 1,
     "Atraso aleatorio antes de transmitir (minimo e maximo)."},
    {"acesso", "atraso_tx_max_ms", U32, CAMPO(ATRASO_TX_MAX_MS), 1, 60000, 1, nullptr},
    {"acesso", "intervalo_entre_tx_ms", U32, CAMPO(INTERVALO_ENTRE_TX_MS), 0, 10000, 1,
     "Folga entre pacotes da mesma mensagem."},
    {"acesso", "pausa_entre_msgs_min_ms", U32, CAMPO(PAUSA_ENTRE_MSGS_MIN_MS), 0, 60000, 1,
     "Pausa entre mensagens diferentes (minimo e maximo)."},
    {"acesso", "pausa_entre_msgs_max_ms", U32, CAMPO(PAUSA_ENTRE_MSGS_MAX_MS), 1, 60000, 1, nullptr},
    {"acesso", "silencio_apos_rx_ms", U32, CAMPO(SILENCIO_APOS_RX_MS), 0, 10000, 1,
     "Nao transmite por este tempo depois de ouvir um pacote."},
    {"acesso", "max_tentativas_canal", U8, CAMPO(MAX_TENTATIVAS_CAD), 1, 50, 1,
     "Canal ocupado: quantas vezes espera antes de transmitir assim mesmo."},
    {"acesso", "limiar_canal_ocupado_dbm", F32, CAMPO(LIMIAR_CANAL_OCUPADO_DBM), -130, -30, 1,
     "Sinal acima deste valor = canal ocupado."},
    {"acesso", "rearme_radio_s", U32, CAMPO(RADIO_REARME_MS), 10, 3600, 1000,
     "Sem nenhum evento do radio por este tempo: rearma a recepcao."},

    {"mensagens", "expiracao_pendente_h", U32, CAMPO(EXPIRACAO_PENDENTE_MS), 1, 720, 3600000.0,
     "Mensagem nao entregue e apagada depois de tantas horas."},
    {"mensagens", "expiracao_entregue_h", U32, CAMPO(EXPIRACAO_ENTREGUE_MS), 1, 1000, 3600000.0,
     "Registro de entregue e apagado depois de tantas horas (deve ser maior que a anterior)."},
    {"mensagens", "reenvios_min", LISTA, CAMPO(REENVIOS_MS), 0.1, 1440, 60000.0,
     "Minutos ate cada reenvio das pendentes, separados por virgula."},
    {"mensagens", "reenvio_depois_min", U32, CAMPO(REENVIO_DEPOIS_MS), 1, 1440, 60000.0,
     "Depois da lista acima, reenvia a cada tantos minutos."},
    {"mensagens", "variacao_reenvio_pct", U8, CAMPO(VARIACAO_REENVIO_PCT), 0, 50, 1,
     "Variacao aleatoria dos reenvios, em %."},
    {"mensagens", "nack_espera_ms", U32, CAMPO(NACK_ESPERA_MS), 500, 600000, 1,
     "Mensagem incompleta sem blocos novos por este tempo: pede os que faltam."},
    {"mensagens", "nack_max", U8, CAMPO(NACK_MAX), 0, 20, 1, "Quantos pedidos de blocos por mensagem."},
    {"mensagens", "resposta_nack_max_ms", U32, CAMPO(RESPOSTA_NACK_MAX_MS), 100, 60000, 1,
     "Atraso aleatorio maximo ao responder um pedido de blocos."},
    {"mensagens", "ack_repetido_s", U32, CAMPO(ACK_REPETIDO_MIN_MS), 1, 3600, 1000,
     "Intervalo minimo entre confirmacoes repetidas da mesma mensagem."},
    {"mensagens", "eco_espera_s", U32, CAMPO(ECO_ESPERA_MS), 3, 600, 1000,
     "O no de origem repete a mensagem se em tantos segundos nao ouvir um vizinho repassa-la."},
    {"mensagens", "eco_max", U8, CAMPO(ECO_MAX), 0, 5, 1, "Quantas repeticoes por falta de eco (0 = desligado)."},

    {"vizinhos", "presenca_s", U32, CAMPO(PRESENCA_INTERVALO_MS), 5, 3600, 1000,
     "Intervalo do anuncio de presenca."},
    {"vizinhos", "perdido_s", U32, CAMPO(VIZINHO_PERDIDO_MS), 10, 36000, 1000,
     "Vizinho sem ser ouvido por este tempo saiu do alcance (use ~3x presenca_s)."},
    {"vizinhos", "max_vizinhos", TAM, CAMPO(MAX_VIZINHOS), 1, 64, 1, nullptr},
    {"vizinhos", "antecipacao_min_s", U32, CAMPO(ANTECIPACAO_MIN_MS), 1, 3600, 1000,
     "Intervalo minimo entre dois reenvios antecipados por vizinho novo."},
    {"vizinhos", "resumo_min", U32, CAMPO(RESUMO_INTERVALO_MS), 0, 1440, 60000.0,
     "Com a rede parada, troca o resumo das mensagens com os vizinhos a cada tantos minutos (0 = desligado)."},

    {"memoria", "max_mensagens", TAM, CAMPO(MAX_MENSAGENS), 8, 400, 1,
     "Mensagens guardadas ao mesmo tempo (inclui os registros de entregues)."},
    {"memoria", "max_kb", TAM, CAMPO(MAX_BYTES_DADOS), 8, 200, 1024,
     "Memoria para o conteudo das mensagens, em kB."},
    {"memoria", "gravar_no_cartao", BOOL, CAMPO(GRAVAR_NO_CARTAO), 0, 1, 1,
     "Guarda as mensagens no cartao SD para sobreviver a reinicios."},

    {"ble", "max_conexoes", U8, CAMPO(MAX_CONEXOES_BLE), 1, 3, 1, "Dispositivos Bluetooth ao mesmo tempo (1 a 3)."},
    {"ble", "potencia_dbm", I8, CAMPO(POTENCIA_BLE_DBM), -12, 9, 1, "Potencia do Bluetooth, -12 a 9."},

    {"wifi", "nome", TEXTO, CAMPO(WIFI_SSID), 0, 32, 1, "Nome (SSID) da rede Wi-Fi. So usado no modo internet."},
    {"wifi", "senha", TEXTO, CAMPO(WIFI_SENHA), 0, 64, 1, "Senha do Wi-Fi (vazio = rede aberta)."},

    {"internet", "servidor", TEXTO, CAMPO(SERVIDOR), 0, 100, 1, "Endereco do servidor MQTT (ex.: mqtt.exemplo.com)."},
    {"internet", "porta", U16, CAMPO(PORTA), 1, 65535, 1, "8883 com TLS, 1883 sem."},
    {"internet", "tls", BOOL, CAMPO(TLS), 0, 1, 1, "Conexao cifrada. Deixe 'sim' fora de redes de teste."},
    {"internet", "usuario", TEXTO, CAMPO(USUARIO), 0, 64, 1, "Usuario e senha do servidor MQTT."},
    {"internet", "senha", TEXTO, CAMPO(SENHA), 0, 64, 1, nullptr},
    {"internet", "rede", TEXTO, CAMPO(REDE), 1, 32, 1,
     "Nome da rede: so nos de internet com o mesmo nome trocam pacotes."},
    {"internet", "certificado", TEXTO, CAMPO(CERTIFICADO), 0, 40, 1,
     "Arquivo .pem (no cartao) com o certificado da autoridade do servidor. Vazio = nao confere o servidor."},
};

template <typename T>
T& campo(Config& c, const Chave& k) {
  return *reinterpret_cast<T*>(reinterpret_cast<char*>(&c) + k.deslocamento);
}
template <typename T>
const T& campo(const Config& c, const Chave& k) {
  return *reinterpret_cast<const T*>(reinterpret_cast<const char*>(&c) + k.deslocamento);
}

std::string aparar(const std::string& s) {
  size_t a = 0, b = s.size();
  while (a < b && isspace((unsigned char)s[a])) a++;
  while (b > a && isspace((unsigned char)s[b - 1])) b--;
  return s.substr(a, b - a);
}

std::string minusculas(std::string s) {
  for (auto& ch : s) ch = tolower((unsigned char)ch);
  return s;
}

bool lerNumero(const std::string& s, double& v) {
  if (s.empty()) return false;
  char* fim = nullptr;
  // Aceita hexadecimal (0x12) nos inteiros e vírgula decimal (915,5).
  if (s.size() > 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) {
    v = (double)strtoul(s.c_str(), &fim, 16);
  } else {
    std::string t = s;
    for (auto& ch : t)
      if (ch == ',') ch = '.';
    v = strtod(t.c_str(), &fim);
    return fim && *fim == 0 && fim != t.c_str() && isfinite(v);
  }
  return fim && *fim == 0;
}

bool lerBool(const std::string& s, bool& v) {
  std::string t = minusculas(s);
  if (t == "sim" || t == "1" || t == "true" || t == "s" || t == "ligado") return v = true, true;
  if (t == "nao" || t == "n\xC3\xA3o" || t == "0" || t == "false" || t == "n" || t == "desligado") return v = false, true;
  return false;
}

// Aplica um valor. Retorna "" ou o motivo da recusa.
std::string aplicar(Config& c, const Chave& k, const std::string& valor) {
  char msg[96];
  auto foraDaFaixa = [&](double v) -> bool {
    if (v >= k.min && v <= k.max) return false;
    snprintf(msg, sizeof msg, "fora da faixa %g a %g", k.min, k.max);
    return true;
  };
  switch (k.tipo) {
    case TEXTO:
      if (valor.size() < (size_t)k.min || valor.size() > (size_t)k.max) {
        snprintf(msg, sizeof msg, "precisa ter de %d a %d caracteres", (int)k.min, (int)k.max);
        return msg;
      }
      campo<std::string>(c, k) = valor;
      return "";
    case BOOL: {
      bool b;
      if (!lerBool(valor, b)) return "use sim ou nao";
      campo<bool>(c, k) = b;
      return "";
    }
    case MODO: {
      std::string t = minusculas(valor);
      if (t != "normal" && t != "internet") return "use normal ou internet";
      campo<bool>(c, k) = t == "internet";
      return "";
    }
    case LISTA: {
      std::vector<uint32_t> lista;
      size_t i = 0;
      while (i <= valor.size()) {
        size_t j = valor.find_first_of(";,", i);
        // A vírgula separa os itens; decimais aqui usam ponto.
        if (j == std::string::npos) j = valor.size();
        std::string item = aparar(valor.substr(i, j - i));
        char* fim = nullptr;
        double v = strtod(item.c_str(), &fim);
        if (item.empty() || !fim || *fim) return "lista de numeros separados por virgula";
        if (foraDaFaixa(v)) return msg;
        lista.push_back((uint32_t)llround(v * k.escala));
        i = j + 1;
      }
      if (lista.empty() || lista.size() > 10) return "de 1 a 10 valores";
      campo<std::vector<uint32_t>>(c, k) = lista;
      return "";
    }
    default: break;
  }
  double v;
  if (!lerNumero(valor, v)) return "numero invalido";
  if (foraDaFaixa(v)) return msg;
  if (k.tipo != F32 && v != floor(v) && k.escala == 1) return "precisa ser inteiro";
  double g = v * k.escala;
  switch (k.tipo) {
    case U32: campo<uint32_t>(c, k) = (uint32_t)llround(g); break;
    case U16: campo<uint16_t>(c, k) = (uint16_t)llround(g); break;
    case U8: campo<uint8_t>(c, k) = (uint8_t)llround(g); break;
    case I8: campo<int8_t>(c, k) = (int8_t)llround(g); break;
    case TAM: campo<size_t>(c, k) = (size_t)llround(g); break;
    case F32: campo<float>(c, k) = (float)g; break;
    default: break;
  }
  return "";
}

std::string numero(double v) {
  char b[32];
  if (v == floor(v)) snprintf(b, sizeof b, "%.0f", v);
  else snprintf(b, sizeof b, "%g", v);
  return b;
}

std::string valorDe(const Config& c, const Chave& k) {
  switch (k.tipo) {
    case TEXTO: return campo<std::string>(c, k);
    case BOOL: return campo<bool>(c, k) ? "sim" : "nao";
    case MODO: return campo<bool>(c, k) ? "internet" : "normal";
    case LISTA: {
      std::string s;
      for (uint32_t v : campo<std::vector<uint32_t>>(c, k)) s += (s.empty() ? "" : ", ") + numero(v / k.escala);
      return s;
    }
    case U32: return numero(campo<uint32_t>(c, k) / k.escala);
    case U16: return numero(campo<uint16_t>(c, k) / k.escala);
    case U8:
      if (!strcmp(k.nome, "palavra_sincronia")) {
        char b[8];
        snprintf(b, sizeof b, "0x%02X", campo<uint8_t>(c, k));
        return b;
      }
      return numero(campo<uint8_t>(c, k) / k.escala);
    case I8: return numero(campo<int8_t>(c, k) / k.escala);
    case TAM: return numero(campo<size_t>(c, k) / k.escala);
    case F32: return numero(campo<float>(c, k) / k.escala);
  }
  return "";
}

// Regras que envolvem mais de uma chave.
void conferir(Config& c, std::vector<std::string>& avisos) {
  const Config padrao;
  if (c.LARGURA_BANDA_KHZ != 125 && c.LARGURA_BANDA_KHZ != 250 && c.LARGURA_BANDA_KHZ != 500) {
    avisos.push_back("radio.largura_banda_khz: use 125, 250 ou 500; mantido o padrao");
    c.LARGURA_BANDA_KHZ = padrao.LARGURA_BANDA_KHZ;
  }
  // A faixa de 907,5 a 915 MHz é da telefonia celular no Brasil.
  // O canal inteiro (frequência ± metade da banda) tem que caber na faixa.
  float meia = c.LARGURA_BANDA_KHZ / 2000.0f, f = c.FREQUENCIA_MHZ;
  bool faixaBaixa = f - meia >= 902.0f && f + meia <= 907.5f;
  bool faixaAlta = f - meia >= 915.0f && f + meia <= 928.0f;
  if (!faixaBaixa && !faixaAlta) {
    avisos.push_back("radio.frequencia_mhz: o canal sai das faixas 902-907.5 e 915-928 MHz; mantido o padrao");
    c.FREQUENCIA_MHZ = padrao.FREQUENCIA_MHZ;
    if (c.FREQUENCIA_MHZ + meia > 928.0f || c.FREQUENCIA_MHZ - meia < 915.0f) c.LARGURA_BANDA_KHZ = padrao.LARGURA_BANDA_KHZ;
  }
  if (c.LARGURA_BANDA_KHZ < 500)
    avisos.push_back("radio.largura_banda_khz abaixo de 500: pela Anatel exigiria salto de frequencia (docs/regulamentacao.md)");
  if (c.ATRASO_TX_MAX_MS < c.ATRASO_TX_MIN_MS) {
    avisos.push_back("acesso.atraso_tx_max_ms menor que o minimo; igualado ao minimo");
    c.ATRASO_TX_MAX_MS = c.ATRASO_TX_MIN_MS;
  }
  if (c.PAUSA_ENTRE_MSGS_MAX_MS < c.PAUSA_ENTRE_MSGS_MIN_MS) {
    avisos.push_back("acesso.pausa_entre_msgs_max_ms menor que o minimo; igualado ao minimo");
    c.PAUSA_ENTRE_MSGS_MAX_MS = c.PAUSA_ENTRE_MSGS_MIN_MS;
  }
  if (c.EXPIRACAO_ENTREGUE_MS < c.EXPIRACAO_PENDENTE_MS) {
    avisos.push_back("mensagens.expiracao_entregue_h menor que a pendente; igualada");
    c.EXPIRACAO_ENTREGUE_MS = c.EXPIRACAO_PENDENTE_MS;
  }
  if (c.VIZINHO_PERDIDO_MS < 2 * c.PRESENCA_INTERVALO_MS) {
    avisos.push_back("vizinhos.perdido_s menor que 2x presenca_s; ajustado para 3x");
    c.VIZINHO_PERDIDO_MS = 3 * c.PRESENCA_INTERVALO_MS;
  }
  if (c.INTERNET && (c.WIFI_SSID.empty() || c.SERVIDOR.empty())) {
    avisos.push_back("no.modo = internet precisa de wifi.nome e internet.servidor; funcionando como no normal");
    c.INTERNET = false;
  }
  for (char ch : c.NOME) {
    if (!isalnum((unsigned char)ch) && ch != '-' && ch != '_') {
      avisos.push_back("no.nome: use so letras, numeros, - e _; mantido o padrao");
      c.NOME.clear();
      break;
    }
  }
}

}  // namespace

size_t lerConfig(const std::string& texto, Config& c, std::vector<std::string>& avisos) {
  size_t aplicadas = 0;
  std::string secao;
  int numLinha = 0;
  size_t pos = 0;
  if (texto.compare(0, 3, "\xEF\xBB\xBF") == 0) pos = 3;  // BOM do Bloco de Notas do Windows
  while (pos <= texto.size()) {
    size_t fim = texto.find('\n', pos);
    if (fim == std::string::npos) fim = texto.size();
    std::string linha = texto.substr(pos, fim - pos);
    pos = fim + 1;
    numLinha++;
    // Comentário: linha começando com # ou ;, ou " #" depois do valor.
    size_t com = std::string::npos;
    for (size_t i = 0; i < linha.size(); i++) {
      if ((linha[i] == '#' || linha[i] == ';') && (i == 0 || isspace((unsigned char)linha[i - 1]))) {
        com = i;
        break;
      }
    }
    if (com != std::string::npos) linha.erase(com);
    linha = aparar(linha);
    if (linha.empty()) continue;
    char prefixo[24];
    snprintf(prefixo, sizeof prefixo, "linha %d: ", numLinha);
    if (linha.front() == '[') {
      if (linha.back() != ']') {
        avisos.push_back(std::string(prefixo) + "secao sem ]");
        continue;
      }
      secao = minusculas(aparar(linha.substr(1, linha.size() - 2)));
      continue;
    }
    size_t igual = linha.find('=');
    if (igual == std::string::npos) {
      avisos.push_back(std::string(prefixo) + "esperado chave = valor");
      continue;
    }
    std::string nome = minusculas(aparar(linha.substr(0, igual)));
    std::string valor = aparar(linha.substr(igual + 1));
    if (valor.size() >= 2 && valor.front() == '"' && valor.back() == '"') valor = valor.substr(1, valor.size() - 2);
    const Chave* achada = nullptr;
    for (const Chave& k : CHAVES)
      if (secao == k.secao && nome == k.nome) achada = &k;
    if (!achada) {
      avisos.push_back(std::string(prefixo) + "chave desconhecida " + secao + "." + nome);
      continue;
    }
    std::string erro = aplicar(c, *achada, valor);
    if (!erro.empty()) {
      avisos.push_back(std::string(prefixo) + secao + "." + nome + ": " + erro + "; mantido o padrao");
      continue;
    }
    aplicadas++;
  }
  conferir(c, avisos);
  return aplicadas;
}

std::string gerarConfig(const Config& c, bool ocultarSenhas) {
  std::string s =
      "# Configuracao do no da rede LoRa.\n"
      "# Edite os valores, salve como config.ini na raiz do cartao SD e religue o no.\n"
      "# Linhas com # sao comentarios. Chave apagada ou invalida = valor padrao.\n"
      "# Explicacao completa: docs/configuracao.md\n";
  const char* secao = "";
  for (const Chave& k : CHAVES) {
    if (strcmp(secao, k.secao)) {
      secao = k.secao;
      s += "\n[" + std::string(secao) + "]\n";
    }
    if (k.ajuda) s += "# " + std::string(k.ajuda) + "\n";
    std::string valor = valorDe(c, k);
    if (ocultarSenhas && !strcmp(k.nome, "senha") && !valor.empty()) valor = "********";
    s += std::string(k.nome) + " = " + valor + "\n";
  }
  return s;
}
