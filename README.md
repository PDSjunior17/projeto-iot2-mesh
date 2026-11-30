# Rede LoRa — mensagens assíncronas

Rede sem fio descentralizada para troca de mensagens assíncronas usando LoRa.
O usuário conecta seu dispositivo (ESP32, celular ou computador) a um **nó**
por BLE; os nós espalham a mensagem pela rede (flooding com TTL), guardam até
o destinatário aparecer, entregam por BLE e propagam a confirmação (ACK).

```
[usuário] --BLE--> [nó A] ~~LoRa~~> [nó B] ~~LoRa~~> [nó C] --BLE--> [usuário]
                    guarda          guarda e          entrega
                    e espalha       retransmite       e confirma (ACK)
```



## Estrutura

| Pasta | Conteúdo |
|---|---|
| `firmware_no/` | firmware do nó (Heltec WiFi LoRa 32 V3, PlatformIO), simulador e testes no PC |
| `cartao_sd/` | `config.ini` modelo para copiar para o cartão do nó |
| `arduino/RedeLoRa/` | biblioteca C++ Arduino: protocolo (compartilhado com o nó) e cliente BLE para ESP32 |
| `firmware_usuario/` | projeto PlatformIO que grava o exemplo `chat_serial` num ESP32 |
| `flutter/rede_lora/` | biblioteca Dart/Flutter (Android, Linux) + aplicativo de mensagens em `example/` |
| `servidor/` | servidores em Docker: MQTT (nó de internet), IPFS (arquivos) e o **receptor** das estações (grava no Firestore) |
| `site/` | site das estações (Firebase Hosting): login, estações e gráficos em tempo real |
| `test_vectors/` | pacotes de referência usados pelos testes C++ e Dart |
| `tools/` | gerador dos vetores e teste de bancada automatizado |
| `docs/` | documentação |

## Começo rápido

```bash
# nós (repita para cada placa)
cd firmware_no && pio run -e no_lora -t upload --upload-port /dev/ttyUSB0

# dispositivo de usuário ESP32
cd firmware_usuario && pio run -t upload --upload-port /dev/ttyUSB2
pio device monitor -p /dev/ttyUSB2      # digite: id 1 / conectar / msg 2 Olá

# aplicativo de mensagens (Linux; precisa de BlueZ para BLE)
cd flutter/rede_lora/example && flutter run -d linux

# servidores (opcionais: nó de internet e arquivos)
cd servidor/mqtt && docker compose up -d && ./testar.sh
cd servidor/ipfs && docker compose up -d --build && ./testar.sh

# estação de monitoramento: receptor (Docker) e site (Firebase)
cd servidor/receptor && cp exemplo.env .env && ./iniciar.sh

# testes (sem hardware)
cd firmware_no && pio test -e native     # inclui o simulador da rede
cd flutter/rede_lora && flutter test
python3 tools/teste_bancada.py           # 2 nós + 1 usuário ligados no USB
```

Resultados e o que ainda não foi testado: [docs/testes.md](docs/testes.md).

## Documentação

- **[Guia de reprodução](docs/guia_implantacao.md)** — do zero até onde o projeto chegou, passo a passo
- **Guia completo em PDF** (`docs/guia_completo_rede_lora.pdf`) — as tecnologias, como configurar e como desenvolver mais
- [Estação de monitoramento](docs/estacao_monitoramento.md) — receptor, Firestore e site
- **[Documentação do projeto](docs/documentacao_projeto.md)** — objetivos, requisitos, decisões, status, lições aprendidas, aplicações e referências
- [Especificação do protocolo](docs/especificacao_protocolo.md) — pacotes, regras do nó, BLE
- [Configuração do nó](docs/configuracao.md) — `config.ini`: nome, rádio, Wi-Fi, modo internet
- [Criptografia](docs/criptografia.md) — nível 1: ponta a ponta, identidade por chave, grupos privados
- [Arquivos grandes](docs/arquivos_ipfs.md) — servidor IPFS e envio de arquivos cifrados
- [Nó de internet](docs/no_internet.md) — ligar redes de regiões diferentes por MQTT com TLS
- [Firmware do nó](docs/firmware_no.md) — módulos, display, logs, persistência
- [Aplicativo](docs/aplicativo.md) — mensageiro para Android e Linux
- [Bibliotecas](docs/bibliotecas.md) — C++ Arduino e Dart/Flutter, exemplos para ESP32
- [Hardware](docs/hardware.md) — placas, rádio, ligação do cartão SD
- [Regulamentação](docs/regulamentacao.md) — Anatel: por que 500 kHz dispensa o salto de frequência
- [Testes](docs/testes.md) — como rodar e resultados
- [Plano de ação](docs/plano.md) — fases e status
