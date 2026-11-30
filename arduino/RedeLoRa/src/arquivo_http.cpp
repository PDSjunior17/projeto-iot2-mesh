#ifdef ARDUINO

#include "arquivo_http.h"

#include <HTTPClient.h>

namespace redelora {

bool enviarArquivoHttp(const String& servidor, const String& token, const String& nome, const uint8_t* dados,
                       size_t tam, ReferenciaArquivo& ref) {
  std::vector<uint8_t> cifrado;
  cifrarArquivo(dados, tam, ref, cifrado);
  ref.nome = std::string(nome.c_str(), nome.length()).substr(0, ReferenciaArquivo::MAX_NOME);
  HTTPClient http;
  if (!http.begin(servidor + "/arquivos")) return false;
  http.addHeader("Authorization", "Bearer " + token);
  http.addHeader("Content-Type", "application/octet-stream");
  int codigo = http.POST(cifrado.data(), cifrado.size());
  String resposta = codigo == 201 ? http.getString() : String();
  http.end();
  if (codigo != 201) return false;
  // {"cid": "...", "mh": "<68 hex>", "tamanho": n}
  int i = resposta.indexOf("\"mh\": \"");
  if (i < 0) return false;
  String mh = resposta.substring(i + 7, i + 7 + 68);
  return ref.definirMultihashHex(std::string(mh.c_str(), mh.length()));
}

bool baixarArquivoHttp(const String& servidor, const ReferenciaArquivo& ref, std::vector<uint8_t>& saida, size_t maxBytes) {
  HTTPClient http;
  if (!http.begin(servidor + "/arquivos/" + ref.multihashHex().c_str())) return false;
  int codigo = http.GET();
  int tam = http.getSize();
  if (codigo != 200 || tam < 16 || (size_t)tam > maxBytes + 16) {
    http.end();
    return false;
  }
  std::vector<uint8_t> cifrado(tam);
  WiFiClient* fluxo = http.getStreamPtr();
  size_t lido = 0;
  uint32_t inicio = millis();
  while (lido < (size_t)tam && millis() - inicio < 20000) {
    int n = fluxo->read(cifrado.data() + lido, tam - lido);
    if (n > 0) lido += n;
    else delay(5);
  }
  http.end();
  return lido == (size_t)tam && decifrarArquivo(ref, cifrado.data(), cifrado.size(), saida);
}

}  // namespace redelora

#endif  // ARDUINO
