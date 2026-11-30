# Mapa do repositório e versões

## Pastas

| Pasta | Conteúdo |
|---|---|
| `firmware_no/` | firmware do nó (PlatformIO): `src/` (hardware), `lib/nucleo/` (lógica da rede), `lib/simulador/`, `test/`, `include/pinos.h`, `data/` (memória interna) |
| `arduino/RedeLoRa/` | biblioteca C++: protocolo, fragmentação, compressão, criptografia (Monocypher), cliente BLE, arquivos; `examples/` (`ola_rede`, `chat_serial`, `estacao_sensor`) |
| `firmware_usuario/` | projeto PlatformIO que grava os exemplos num ESP32 de usuário |
| `flutter/rede_lora/` | pacote Dart/Flutter da rede (`lib/src/`), testes e `tool/` |
| `flutter/rede_lora/example/` | o aplicativo de mensagens (`lib/`, `test/`, `android/`) |
| `servidor/mqtt/` | Mosquitto em Docker com TLS, usuários e ACL |
| `servidor/ipfs/` | kubo e a API de arquivos, em Docker |
| `servidor/receptor/` | receptor das estações (Dart, Docker) e ferramentas |
| `site/` | site das estações (Firebase Hosting), regras do Firestore |
| `cartao_sd/` | `config.ini` modelo e instruções do cartão |
| `test_vectors/` | vetores de teste compartilhados (gerados) |
| `tools/` | geradores de vetores (Python) e teste de bancada |
| `docs/` | documentação; `docs/livro/` gera este guia em PDF |

## Documentos

| Documento | Assunto |
|---|---|
| `docs/documentacao_projeto.md` | objetivos, requisitos, decisões (D-xx), lições (L-xx), status |
| `docs/especificacao_protocolo.md` | o contrato do protocolo |
| `docs/criptografia.md` | nível 1 |
| `docs/firmware_no.md`, `docs/configuracao.md`, `docs/hardware.md` | nó, `config.ini`, placas e ligações |
| `docs/no_internet.md`, `docs/arquivos_ipfs.md` | MQTT e IPFS |
| `docs/estacao_monitoramento.md` | receptor, Firestore e site |
| `docs/guia_implantacao.md` | refazer tudo do zero |
| `docs/bibliotecas.md`, `docs/aplicativo.md` | bibliotecas e aplicativo |
| `docs/regulamentacao.md` | Anatel |
| `docs/testes.md`, `docs/plano.md`, `docs/proximos_passos.md` | testes, fases, o que falta |

## Versões usadas

| Componente | Versão |
|---|---|
| Plataforma ESP32 (PlatformIO) | `espressif32@7.0.1` |
| Biblioteca Heltec V3 | `ropg/Heltec_ESP32_LoRa_v3@0.9.2` |
| NimBLE-Arduino | `1.4.3` |
| PubSubClient | `2.8` |
| Monocypher | `4.0.2` (incluído) |
| Flutter / Dart | Flutter 3.47.5; Dart 3.13 |
| `flutter_blue_plus` | `^2.3.14` (licença `nonprofit`) |
| Pacote `cryptography` (Dart) | `^2.9.0` |
| Outros pacotes do aplicativo | `qr_flutter`, `mobile_scanner`, `file_picker`, `path_provider`, `video_player` |
| Receptor | `mqtt_client`, `googleapis_auth`, `http` |
| kubo (IPFS) | `v0.32.1` |
| Eclipse Mosquitto | `2.x` (imagem `eclipse-mosquitto:2`) |
| SDK web do Firebase | `11.10.0` (CDN) |
| `firebase-tools` | `15.36.0` (via `npx`) |
| Node.js | 22 |

As versões mudam: antes de atualizar uma dependência, crie um ramo, rode todos os testes e só então faça o merge.
