# Referências e fontes

## Como ler esta lista

Cada fonte tem um **status**:

- `VERIFICADO`: confirmada numa fonte consultada durante a escrita deste guia.
- `NÃO_VERIFICADO`: citada de memória ou a partir da documentação do projeto; **não foi aberta** (não havia acesso à rede neste ambiente para isso). Procure o título no endereço indicado ou numa busca (por exemplo, OpenAlex, Crossref, Google Books) antes de citar em trabalhos.

Nenhum autor, número de documento ou endereço aqui foi inventado; se um dado não estiver certo, a lista diz como achá-lo. Os endereços são os **domínios** onde procurar; os caminhos mudam com o tempo.

## Rádio e LoRa

| Fonte | Para quê | Status | Como achar |
|---|---|---|---|
| Semtech, *SX1261/2 Data Sheet* | parâmetros e sensibilidade do rádio | NÃO_VERIFICADO | semtech.com, buscar "SX1262 datasheet" |
| Semtech, nota de aplicação *LoRa Modem Designer's Guide* (AN1200.13) | fórmula do tempo no ar | NÃO_VERIFICADO | semtech.com, buscar "AN1200.13" |
| Semtech, nota *LoRa Modulation Basics* (AN1200.22) | chirps, SF, BW | NÃO_VERIFICADO | semtech.com, buscar "AN1200.22" |
| Biblioteca RadioLib (jgromes) | controle do SX1262 | NÃO_VERIFICADO | github.com/jgromes/RadioLib |
| Documentação da Heltec WiFi LoRa 32 V3 | pinos, esquemático, revisões | NÃO_VERIFICADO | heltec.org, buscar "WiFi LoRa 32 V3" |

## Regulamentação (Brasil)

| Fonte | Para quê | Status | Como achar |
|---|---|---|---|
| Anatel, Ato nº 14.448/2017 (requisitos de radiação restrita) | faixas 902–907,5 e 915–928 MHz; itens 10.2 a 10.4 | NÃO_VERIFICADO (cópia de 2018; o texto atual não foi conferido) | portal de legislação da Anatel (o endereço está em `docs/regulamentacao.md`) |
| Anatel, Resolução nº 680/2017 | equipamentos de radiação restrita | NÃO_VERIFICADO | portal da Anatel |
| Ato nº 14.158/2025 e resumo de laboratório de certificação (2026-08-20) | revogação de uma dispensa do LoRa estreito | NÃO_VERIFICADO (fonte secundária) | portal da Anatel; confirme antes de certificar |

## Protocolos e criptografia

| Fonte | Para quê | Status |
|---|---|---|
| RFC 1951, *DEFLATE Compressed Data Format* | compressão | NÃO_VERIFICADO (rfc-editor.org) |
| RFC 7748, *Elliptic Curves for Security* | X25519 | NÃO_VERIFICADO (rfc-editor.org) |
| RFC 8439, *ChaCha20 and Poly1305 for IETF Protocols* | AEAD | NÃO_VERIFICADO (rfc-editor.org) |
| Rascunho do IRTF CFRG sobre XChaCha20 (*xchacha*) | nonce de 24 bytes | NÃO_VERIFICADO (datatracker.ietf.org) |
| RFC 7693, *The BLAKE2 Cryptographic Hash and MAC* | hash | NÃO_VERIFICADO (rfc-editor.org) |
| RFC 9106, *Argon2* | derivação de chave por senha | NÃO_VERIFICADO (rfc-editor.org) |
| RFC 5246 e RFC 8446 (TLS 1.2 e 1.3); RFC 5280 (certificados X.509) | TLS | NÃO_VERIFICADO (rfc-editor.org) |
| *MQTT Version 3.1.1*, padrão OASIS | MQTT | NÃO_VERIFICADO (oasis-open.org) |
| *Bluetooth Core Specification*, Vol. 3 Parte G (GATT) | BLE | NÃO_VERIFICADO (bluetooth.com) |
| Monocypher (manual) e libsodium (documentação) | bibliotecas usadas e usadas como referência | NÃO_VERIFICADO (monocypher.org; doc.libsodium.org) |

## Ferramentas e serviços

| Fonte | Para quê | Status |
|---|---|---|
| PlatformIO, documentação | `platformio.ini`, `pio` | NÃO_VERIFICADO (docs.platformio.org) |
| Espressif, documentação do Arduino-ESP32 e do ESP-IDF | deep sleep, FreeRTOS, LittleFS | NÃO_VERIFICADO (docs.espressif.com) |
| Flutter e Dart, documentação | aplicativo, bibliotecas | NÃO_VERIFICADO (docs.flutter.dev; dart.dev) |
| Docker, documentação | contêineres, Compose | NÃO_VERIFICADO (docs.docker.com) |
| IPFS, documentação; especificações de CID e multihash | endereçamento por conteúdo | NÃO_VERIFICADO (docs.ipfs.tech; github.com/multiformats) |
| Firebase, documentação (Firestore, regras, Authentication, Hosting) | banco, login, site | NÃO_VERIFICADO (firebase.google.com/docs) |
| Eclipse Mosquitto; EMQX Cloud, documentação | servidores MQTT | NÃO_VERIFICADO (mosquitto.org; docs.emqx.com) |
| Cloudflare, documentação do Tunnel (`cloudflared`) | túnel HTTPS | NÃO_VERIFICADO (developers.cloudflare.com) |
| HiveMQ, página de fim de vida do Cloud Serverless | confirma a descontinuação do plano gratuito | VERIFICADO por resultado de busca em 2026-11-16 (docs.hivemq.com/hivemq-cloud/serverless-end-of-life.html) |
| Cota gratuita do EMQX Serverless (agregador de planos gratuitos) | ordem de grandeza da cota | VERIFICADO apenas como fonte secundária; **confirme na página de preços do EMQX** |

## Fontes internas do projeto

Os números do projeto vêm do repositório: `docs/especificacao_protocolo.md`, `docs/criptografia.md`, `docs/configuracao.md`, `docs/regulamentacao.md`, `docs/testes.md` e do código e dos testes. Em caso de divergência, vale o código.
