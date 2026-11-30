// Envio e download de arquivos no servidor IPFS da rede, para ESP32 com Wi-Fi
// já conectado. O arquivo é cifrado antes de sair do aparelho.
//
//   redelora::ReferenciaArquivo ref;
//   if (redelora::enviarArquivoHttp("http://servidor:8090", "token", "foto.jpg", dados, tam, ref))
//     rede.enviarArquivo(destino, ref);
//
//   // ao receber uma mensagem com m.ipfs == true:
//   redelora::ReferenciaArquivo ref;
//   std::vector<uint8_t> conteudo;
//   if (redelora::ReferenciaArquivo::ler(m.dados.data(), m.dados.size(), ref))
//     redelora::baixarArquivoHttp("http://servidor:8090", ref, conteudo);
#pragma once

#ifdef ARDUINO

#include <Arduino.h>

#include "arquivo.h"

namespace redelora {

// `servidor` sem barra no fim (ex.: "http://192.168.0.10:8090"). Cuidado com a
// memória: o arquivo inteiro e a cópia cifrada ficam na RAM ao mesmo tempo.
bool enviarArquivoHttp(const String& servidor, const String& token, const String& nome, const uint8_t* dados,
                       size_t tam, ReferenciaArquivo& ref);
// `maxBytes` protege a memória do ESP32 de um arquivo grande demais.
bool baixarArquivoHttp(const String& servidor, const ReferenciaArquivo& ref, std::vector<uint8_t>& saida,
                       size_t maxBytes = 64 * 1024);

}  // namespace redelora

#endif  // ARDUINO
