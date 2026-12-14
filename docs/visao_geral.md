# Visão geral do sistema

## O que é

A **Rede LoRa** é uma rede sem fio descentralizada de **mensagens assíncronas**. Pessoas e dispositivos conectam o celular ou o ESP32 a um **nó** por Bluetooth (BLE). Os nós espalham a mensagem pelo rádio **LoRa** (917 MHz), de nó em nó, **guardam** até o destinatário aparecer, entregam por BLE e devolvem a confirmação (ACK). Não precisa de internet, operadora nem servidor para funcionar.

Sobre essa rede o grupo construiu uma aplicação de IoT completa: uma **estação de monitoramento** (ESP32 com botão, sensor de luz e display) que manda leituras pela malha até a **nuvem**, onde ficam guardadas e aparecem num **site** e num **aplicativo**, que também mandam **comandos** de volta à estação. A rede também leva **conversas, grupos e um feed público** com fotos e vídeos entre celulares.

Trabalho de Internet das Coisas II, PUC Minas, Unidade Lourdes, dezembro de 2026. Grupo: Paulo Dimas (líder), Charles Santos de Souza Meira e Rafael Vilaça. Professor: Júlio C. D. Conway.

## Arquitetura

![Arquitetura do sistema: dispositivo, nuvem, back end, banco, front end e aplicativo](../entrega/fontes/fluxogramas/arquitetura.png){w=10cm}

| Camada | Componentes | Comunicação |
|---|---|---|
| **Dispositivo (borda)** | estação ESP32 (botão, LDR, display); nós LoRa Heltec V3 e ESP32 + SX1276; celulares com os aplicativos | BLE até o nó; LoRa entre os nós |
| **Ligação com a internet** | nó de internet (Heltec com Wi-Fi) | MQTT com TLS até o broker |
| **Nuvem** | broker EMQX Cloud; receptor, servidor de arquivos (IPFS) e anunciador na AWS EC2 | MQTT/TLS; HTTPS |
| **Banco** | Cloud Firestore (Firebase) | HTTPS (REST) |
| **Usuário** | site no Firebase Hosting; app da estação; app de mensagens | HTTPS; BLE |

## Fluxos principais

**Mensagem entre duas pessoas.** O celular A manda a mensagem por BLE ao nó mais próximo. O nó transmite pelo rádio; cada nó que ouve guarda uma cópia e retransmite uma vez, até o limite de 7 saltos. O nó onde o destinatário B está conectado entrega por BLE; B confirma, e o ACK volta pelo mesmo caminho. Se B estiver longe, os nós guardam a mensagem por até 72 h e a entregam quando B se conectar. No nível 1, o conteúdo vai cifrado de ponta a ponta: nenhum nó consegue ler.

**Leitura da estação até o site.** A estação lê o botão e a luz e manda `cont=11;luz=72;disp=7` por BLE ao nó. A mensagem atravessa a malha até um nó de internet, que a publica no MQTT. O receptor, na AWS, recebe, grava em `estacoes/<id>/leituras` no Firestore e só então confirma. O site e o app leem o Firestore.

**Comando do site até a estação.** O site ou o app grava um documento em `comandos` (ex.: `display 7`). O receptor lê a fila a cada 15 s, manda o comando pela rede até a estação e registra o andamento: pendente, enviado, entregue e respondido (`ok display 7`).

**Foto ou vídeo no feed.** O aplicativo comprime (foto 1280 px; vídeo 540p, até 30 s), **cifra** e envia o arquivo ao servidor de arquivos pela internet. Pelo rádio vai só a referência (~60 bytes). Quem recebe a referência baixa o arquivo e o decifra. O endereço do servidor de arquivos chega aos aplicativos pelo anunciador, via MQTT.

## Componentes e documentos detalhados

Cada componente tem um PDF próprio, com todos os detalhes, na pasta `docs/pdf/` do repositório (arquivos `01_...pdf` a `09_...pdf`, na ordem da tabela).

| Componente | O que é | Código | PDF |
|---|---|---|---|
| Protocolo e criptografia | formato dos pacotes, fragmentação, ACK/NACK, presença, criptografia ponta a ponta, regras do rádio no Brasil | `firmware_no/lib/nucleo`, `arduino/RedeLoRa`, `flutter/rede_lora` | PDF 01 |
| Hardware | placas, pinagem, bateria, energia e custo, caixa 3D, datasheets | `hardware/`, `docs/datasheets/` | PDF 02 |
| Nó Heltec | firmware do nó (Heltec WiFi LoRa 32 V3), display, cartão SD, `config.ini`, nó de internet | `firmware_no/` | PDF 03 |
| Nó ESP32 + SX1276 | o mesmo nó numa placa ESP32 comum | `firmware_no_esp32/` | PDF 04 |
| Estação de monitoramento | ESP32 com botão, LDR e display; biblioteca Arduino; receptor, banco e site do ponto de vista da estação | `estacao_display/`, `arduino/RedeLoRa/` | PDF 05 |
| Aplicativo de mensagens | conversas, grupos, feed com fotos e vídeos, moderação; biblioteca Dart | `flutter/rede_lora_v2/`, `flutter/rede_lora/` | PDF 06 |
| App da estação | leituras, análise e comandos no celular | `flutter/estacao_app/` | PDF 07 |
| Servidores e nuvem | broker MQTT, receptor, servidor de arquivos (IPFS), anunciador, site e Firebase | `servidor/`, `site/` | PDF 08 |
| Implantação e testes | preparar o ambiente, gravar as placas, Firebase, AWS, testes e reprodução | `configurar.py`, `servidor/aws/` | PDF 09 |

## Tecnologias

| Área | Tecnologia |
|---|---|
| Rádio | LoRa 917 MHz (Semtech SX1262 e SX1276), biblioteca RadioLib 7.x |
| Microcontroladores | ESP32-S3 (Heltec) e ESP32 (DevKit), Arduino com PlatformIO |
| Bluetooth | BLE GATT, NimBLE-Arduino 1.4.3 no ESP32, flutter_blue_plus no celular |
| Criptografia | X25519, XChaCha20-Poly1305 e BLAKE2b (Monocypher no ESP32; `cryptography` no Dart); Ed25519 na moderação |
| Aplicativos | Flutter / Dart (Android e Linux) |
| Mensageria | MQTT 3.1.1 com TLS (EMQX Cloud; Mosquitto opcional) |
| Back end | Dart (receptor e anunciador) e Python (API de arquivos) em Docker |
| Arquivos | IPFS (kubo) e Caddy com HTTPS automático |
| Nuvem | AWS EC2 (us-east-1) e Google Firebase (Firestore, Authentication, Hosting) |
| Site | JavaScript sem *build* (módulos ES), Firebase Web SDK |
| Testes | Unity (C++), `dart test` / `flutter test`, `node --test`, simulador da rede no PC |

## Parâmetros do rádio

| Parâmetro | Em uso | Padrão do firmware |
|---|---|---|
| Frequência | 917 MHz | 917 MHz |
| Largura de banda | 125 kHz | 500 kHz (dispensa salto de frequência pela Anatel) |
| Spreading factor | 10 | 10 |
| Potência | 22 dBm (Heltec), 20 dBm (SX1276) | 2 dBm (bancada) |
| Palavra de sincronia | 0x12 (rede privada) | 0x12 |

Com 125 kHz e SF10, um pacote cheio (128 bytes) leva ~1,2 s no ar, e a sensibilidade é de −132 dBm. O SF12 foi testado e descartado: ~3 s por mensagem congestionaram o canal. A configuração de 125 kHz sem salto não é certificável; para uso real, volta-se aos 500 kHz (detalhes no PDF 01).

## Segurança

- **Mensagens:** nível 0 em claro (estação, feed público) ou nível 1 cifrado de ponta a ponta (conversas e grupos privados). As chaves ficam só nos aparelhos.
- **MQTT:** TLS, com usuário e senha por nó e por serviço; os nós só usam o tópico da sua rede.
- **Banco:** as regras do Firestore só deixam ler quem fez login **e** está em `/admins`. O site e os apps só gravam na fila de comandos; quem grava leituras é o receptor, com a chave de serviço.
- **Arquivos:** enviados já cifrados; envio só com token; a chave de cada arquivo viaja pela rede LoRa.
- **Feed:** comandos do moderador assinados com Ed25519 e conferidos por todos os aparelhos.
- **Segredos** (`.env`, chave do Firebase, `.pem` da AWS, senhas) nunca entram no git.

## Organização do repositório

| Pasta | Conteúdo |
|---|---|
| `firmware_no/` | firmware do nó Heltec, núcleo da rede (`lib/nucleo`), simulador e testes no PC |
| `firmware_no_esp32/` | o mesmo nó para ESP32 + SX1276 (reaproveita o núcleo) |
| `estacao_display/` | projeto PlatformIO da estação de monitoramento |
| `arduino/RedeLoRa/` | biblioteca C++ Arduino: protocolo e cliente BLE para ESP32, com exemplos |
| `firmware_usuario/` | grava o exemplo `chat_serial` num ESP32 |
| `cartao_sd/` | `config.ini` modelo do cartão do nó |
| `flutter/rede_lora/` | biblioteca Dart/Flutter e os aplicativos originais (`example/`, `feed/`) |
| `flutter/rede_lora_v2/` | aplicativo final de mensagens (conversas e feed) e o do moderador |
| `flutter/estacao_app/` | aplicativo da estação |
| `site/` | site de monitoramento (Firebase Hosting) e regras do Firestore |
| `servidor/` | receptor, servidor de arquivos, anunciador, Mosquitto e implantação na AWS |
| `hardware/caixa_3d/` | caixa do nó para impressão 3D |
| `test_vectors/`, `tools/` | pacotes de referência dos testes e ferramentas |
| `docs/` | documentação (fontes em Markdown e estes PDFs em `docs/pdf/`) |
| `entrega/` | documentos da entrega acadêmica (relatório, Scrum, membros, roteiro) |

## Como reproduzir

1. `git clone` do repositório e `python3 configurar.py --testar` (ou `configurar.sh` / `configurar.bat`). O script instala o PlatformIO e o Flutter se faltarem, baixa as dependências, cria os `.env` e roda todos os testes sem hardware.
2. Firebase: `docs/roteiro_firebase.md`. AWS: `docs/roteiro_aws.md`.
3. Gravar as placas e configurar o `config.ini`: guia de implantação (PDF 09).
4. Instalar os APKs da release **Entrega final** do GitHub.

Em 14/12/2026, o repositório foi clonado do GitHub numa pasta vazia e o `configurar.py --testar --compilar` terminou com **30 itens ok e 0 erros**: os 4 firmwares compilaram e passaram todos os testes, incluindo os 50 do protocolo, 48 da biblioteca Dart, 76 do aplicativo, 25 do receptor e 7 do site. Detalhes no PDF 09.

## Custos

| Item | Valor |
|---|---|
| Hardware comprado (2 Heltec V3, 2 baterias, 4 cartões e 4 módulos SD) | R$ 496,38 |
| Material reaproveitado (2 ESP32 + SX1276, ESP32 DevKit, display, botão, LDR, resistores) | já do grupo |
| AWS nos dias de demonstração | ~R$ 12 (US$ 0,03/h; ~US$ 17/mês se ficar ligada) |
| EMQX Cloud e Firebase | plano gratuito |
| Energia dos 5 dispositivos ligados o mês todo | ~R$ 2,51/mês (estimado) |

## Limitações conhecidas

- O alcance em campo não foi medido com distância registrada; o ganho do SF10 vem do orçamento de enlace.
- Redes com muitos saltos e a duração de dias só foram testadas no simulador.
- O cartão SD do nó ESP32 + SX1276 não respondeu; esse nó usa a memória interna.
- Os nós ficam sempre escutando: na bateria de 1000 mAh, um nó Heltec dura ~9 h (estimado).
- O canal é único: muitos usuários ao mesmo tempo congestionam a rede (a comparação com o LoRaWAN está no documento `Comparacao_LoRaWAN.pdf` da entrega).
