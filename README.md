# Rede LoRa — mensagens assíncronas

> **Vídeo de apresentação e aplicativos (APK):** [release Entrega final](https://github.com/PDSjunior17/projeto-iot2-mesh/releases/tag/entrega-final) — `Video_Rede_LoRa.mp4` (3:55), `App_Mensagens_Rede_LoRa.apk` e `App_Estacao_LoRa.apk`.

Rede sem fio descentralizada para troca de mensagens assíncronas usando LoRa.
O usuário conecta seu dispositivo (ESP32, celular ou computador) a um **nó**
por BLE; os nós espalham a mensagem pela rede (flooding com TTL), guardam até
o destinatário aparecer, entregam por BLE e propagam a confirmação (ACK).

```
[usuário] --BLE--> [nó A] ~~LoRa~~> [nó B] ~~LoRa~~> [nó C] --BLE--> [usuário]
                    guarda          guarda e          entrega
                    e espalha       retransmite       e confirma (ACK)
```



Trabalho final de **Internet das Coisas II** (PUC Minas – Unidade Lourdes, Engenharia de Computação,
Prof. Júlio C. D. Conway). Grupo: **Paulo Dimas** (líder; nós LoRa e servidores), **Charles Santos de
Souza Meira** (estação de monitoramento) e **Rafael Vilaça** (site e aplicativo).

Sobre a rede, uma **estação IoT** (ESP32 com sensor de luz, botão e display de 7 segmentos) manda as
leituras por BLE a qualquer nó; elas atravessam o rádio até um **nó de internet**, que publica por
**MQTT com TLS** (EMQX Cloud). O **receptor** (Dart, Docker, AWS EC2) grava no **Firestore**; o
**site** (https://rede-lora.web.app) e o **aplicativo da estação** mostram os dados, fazem a análise
estatística e mandam comandos de volta (`display N`, `zerar`, `ler`, `led on/off`, `status`).

**Documentos da entrega** (relatório, Scrum, membros, roteiro do vídeo, diagramas elétricos,
fluxogramas e listagem dos programas, em PDF e Word): [`entrega/Rede LoRa/`](entrega/Rede%20LoRa/).

## Estrutura

| Pasta | Conteúdo |
|---|---|
| `firmware_no/` | firmware do nó (Heltec WiFi LoRa 32 V3, PlatformIO), simulador e testes no PC |
| `firmware_no_esp32/` | o mesmo nó para ESP32 comum + rádio SX1276 (reaproveita o núcleo de `firmware_no/`) |
| `estacao_display/` | projeto PlatformIO da estação de monitoramento (`arduino/RedeLoRa/examples/estacao_botao_display`) |
| `cartao_sd/` | `config.ini` modelo para copiar para o cartão do nó |
| `arduino/RedeLoRa/` | biblioteca C++ Arduino: protocolo (compartilhado com o nó) e cliente BLE para ESP32 |
| `firmware_usuario/` | projeto PlatformIO que grava o exemplo `chat_serial` num ESP32 |
| `flutter/rede_lora/` | biblioteca Dart/Flutter (Android, Linux) + aplicativo de mensagens em `example/` |
| `flutter/rede_lora_v2/` | aplicativo de mensagens, versão 2 |
| `flutter/estacao_app/` | aplicativo mobile da estação: login, leituras, análise do período e comandos |
| `site/` | site de monitoramento (Firebase Hosting): painel, gráficos, alertas, análise de dados, CSV e comandos |
| `servidor/` | servidores em Docker: receptor (MQTT → Firestore), IPFS (arquivos), anunciador e implantação na AWS (`servidor/aws/`) |
| `hardware/caixa_3d/` | caixa do nó para impressão 3D |
| `apks/` | instruções de instalação dos aplicativos; os APKs ficam na [release](https://github.com/PDSjunior17/projeto-iot2-mesh/releases/tag/entrega-final) |
| `entrega/` | fontes dos documentos da entrega (`fontes/`), script que os gera (`montar_entrega.sh`) e os PDFs/Word (`Rede LoRa/`) |
| `test_vectors/` | pacotes de referência usados pelos testes C++ e Dart |
| `tools/` | gerador dos vetores e teste de bancada automatizado |
| `docs/` | documentação |

## Começo rápido

Depois do `git clone`, rode o configurador (instala PlatformIO e Flutter se faltarem, baixa as
dependências, cria os `.env` dos servidores; pode rodar de novo sem problema):

```bash
./configurar.sh            # Linux/macOS      (opções: --verificar, --testar, --compilar, --mqtt-servidor END)
configurar.bat             # Windows
```

Ele não instala Docker nem o Android SDK (só avisa) e não preenche suas contas e senhas.
Os comandos manuais, passo a passo:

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

# testes (sem hardware)
cd firmware_no && pio test -e native     # inclui o simulador da rede
cd flutter/rede_lora && flutter test
python3 tools/teste_bancada.py           # 2 nós + 1 usuário ligados no USB
```

Resultados e o que ainda não foi testado: [docs/testes.md](docs/testes.md).

## Estação, nuvem e rádio em uso

```bash
# estação de monitoramento (ESP32 DevKit)
cd estacao_display && pio run -t upload --upload-port /dev/ttyUSB0

# nó ESP32 + SX1276
cd firmware_no_esp32 && pio run -t upload --upload-port /dev/ttyACM0

# receptor (precisa de .env: modelo em servidor/receptor/exemplo.env) e site
cd servidor/receptor && docker compose up -d --build
cd site && npx firebase-tools deploy --only hosting,firestore --project rede-lora

# aplicativo da estação
cd flutter/estacao_app && flutter build apk --release
```

Detalhes: [docs/estacao_monitoramento.md](docs/estacao_monitoramento.md) e
[docs/aws/integracao_aws.md](docs/aws/integracao_aws.md).

**Rádio em uso na entrega:** 917 MHz, **125 kHz, SF10**, 22 dBm nas Heltec e 20 dBm nas SX1276,
ajustados por `config+` na serial (sem mudar o firmware). O padrão do firmware continua 500 kHz/SF10,
o ajuste que dispensa o salto de frequência pela Anatel; os 125 kHz dão cerca de 26 dB a mais de
alcance, mas exigiriam salto para certificação (ver [docs/regulamentacao.md](docs/regulamentacao.md)
e a seção 5.3 do relatório).

## Documentação

**Documentação em PDF** (pasta [`docs/pdf/`](docs/pdf/), gerada por `python3 docs/pdf/montar_pdfs.py`):

| PDF | Conteúdo |
|---|---|
| [00 – Documentação Geral](docs/pdf/00_Documentacao_Geral.pdf) | visão do sistema inteiro: arquitetura, fluxos, componentes, segurança, reprodução, custos |
| [01 – Protocolo e Criptografia](docs/pdf/01_Protocolo_e_Criptografia.pdf) | pacotes, entrega na malha, criptografia, regulamentação |
| [02 – Hardware](docs/pdf/02_Hardware.pdf) | placas, pinagem, bateria, energia, caixa 3D, datasheets |
| [03 – Nó Heltec](docs/pdf/03_No_Heltec.pdf) | firmware do nó, `config.ini`, nó de internet |
| [04 – Nó ESP32 + SX1276](docs/pdf/04_No_ESP32_SX1276.pdf) | o nó numa placa ESP32 comum |
| [05 – Estação de Monitoramento](docs/pdf/05_Estacao_de_Monitoramento.pdf) | estação, biblioteca Arduino |
| [06 – App de Mensagens](docs/pdf/06_App_de_Mensagens.pdf) | conversas, grupos, feed, moderação, biblioteca Dart |
| [07 – App da Estação](docs/pdf/07_App_da_Estacao.pdf) | leituras, análise e comandos no celular |
| [08 – Servidores e Nuvem](docs/pdf/08_Servidores_e_Nuvem.pdf) | MQTT, receptor, IPFS, anunciador, site |
| [09 – Implantação e Testes](docs/pdf/09_Implantacao_e_Testes.pdf) | guia de implantação, roteiros Firebase e AWS, testes e reprodução |

Documentos em Markdown:

- **[Guia de reprodução](docs/guia_implantacao.md)** — do zero até onde o projeto chegou, passo a passo
- **Guia completo em PDF** (`docs/guia_completo_rede_lora.pdf`) — as tecnologias, como configurar e como desenvolver mais
- [Estação de monitoramento](docs/estacao_monitoramento.md) — receptor, Firestore e site
- [Visão geral](docs/visao_geral.md) — arquitetura, componentes, fluxos e segurança
- **[Roteiro do Firebase](docs/roteiro_firebase.md)** e **[roteiro da AWS](docs/roteiro_aws.md)** — configurar a nuvem passo a passo
- [Testes de reprodução](docs/testes_reproducao.md) — clone novo, Ubuntu limpo e nuvem de ponta a ponta (14/12/2026)
- [Servidores](docs/servidores.md) · [Nó ESP32 + SX1276](docs/no_esp32_sx1276.md) · [Caixa 3D](docs/caixa_3d.md) · [App da estação](flutter/estacao_app/README.md)
- [Documentação do projeto (v1.1, 13/11/2026)](docs/documentacao_projeto.md) — objetivos, requisitos e decisões do início do projeto
- [Especificação do protocolo](docs/especificacao_protocolo.md) — pacotes, regras do nó, BLE
- [Configuração do nó](docs/configuracao.md) — `config.ini`: nome, rádio, Wi-Fi, modo internet
- [Criptografia](docs/criptografia.md) — nível 1: ponta a ponta, identidade por chave, grupos privados
- [Arquivos grandes](docs/arquivos_ipfs.md) — servidor IPFS e envio de arquivos cifrados
- [Nó de internet](docs/no_internet.md) — ligar redes de regiões diferentes por MQTT com TLS
- [Firmware do nó](docs/firmware_no.md) — módulos, display, logs, persistência
- [Aplicativo](docs/aplicativo.md) — mensageiro para Android e Linux
- [Bibliotecas](docs/bibliotecas.md) — C++ Arduino e Dart/Flutter, exemplos para ESP32
- **[Datasheets](docs/datasheets/LEIA-ME.md)** — documentos dos fabricantes de cada componente
- **[Energia](docs/energia.md)** — bateria no display da Heltec, autonomia, consumo e custo de energia de cada nó
- **[Pinagem e hardware](docs/pinagem.md)** — pinos de cada placa (Heltec, ESP32 + SX1276, estação), diagramas e explicação de cada peça
- [Hardware](docs/hardware.md) — placas, rádio, ligação do cartão SD
- [Regulamentação](docs/regulamentacao.md) — Anatel: por que 500 kHz dispensa o salto de frequência
- [Testes](docs/testes.md) — como rodar e resultados
- [Plano de ação](docs/plano.md) — fases e status
