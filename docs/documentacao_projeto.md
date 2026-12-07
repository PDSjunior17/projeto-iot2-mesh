# Rede LoRa de Mensagens Assíncronas — Documentação do Projeto

> Projeto IoT 2 · versão do documento: 1.1 · atualizado em 13/11/2026
> Equipe: Paulo, Charles e Rafael
> Repositório: `rede_lora/` · documentos técnicos de apoio em `docs/`

---

## Sumário

1. [Visão geral](#1-visão-geral)
2. [Objetivos](#2-objetivos)
3. [Escopo: o que será implementado](#3-escopo-o-que-será-implementado)
4. [Arquitetura](#4-arquitetura)
5. [Requisitos](#5-requisitos)
6. [Dependências](#6-dependências)
7. [Decisões de projeto](#7-decisões-de-projeto)
8. [O que já foi implementado](#8-o-que-já-foi-implementado)
9. [O que ainda falta implementar](#9-o-que-ainda-falta-implementar)
10. [Estratégias de organização](#10-estratégias-de-organização)
11. [Lições aprendidas](#11-lições-aprendidas)
12. [Aplicações possíveis](#12-aplicações-possíveis)
13. [Melhorias e funcionalidades futuras](#13-melhorias-e-funcionalidades-futuras)
14. [Riscos e pontos de atenção](#14-riscos-e-pontos-de-atenção)
15. [Referências](#15-referências)
16. [Glossário](#16-glossário)

---

## 1. Visão geral

O projeto cria uma **rede sem fio descentralizada de mensagens assíncronas**
baseada em rádio **LoRa**. Ela não depende de internet nem de operadora.

O usuário usa um dispositivo próprio (celular, computador ou microcontrolador
ESP32) e se conecta por **Bluetooth Low Energy (BLE)** ao **nó** mais próximo.
Os nós são placas Heltec WiFi LoRa 32 V3 espalhadas pela região. A partir daí:

- a mensagem é espalhada de nó em nó pelo rádio;
- cada nó **guarda uma cópia** até que o destinatário se conecte a algum nó;
- o nó onde o destinatário está entrega a mensagem;
- a confirmação de entrega (**ACK**) volta pela rede, para que os outros nós
  parem de guardar e retransmitir a mensagem.

```
 Dispositivo           Nó A                Nó B                Nó C           Dispositivo
 do usuário 1                                                                 do usuário 2
     │  BLE              │      LoRa         │       LoRa        │      BLE        │
     │ ───────────────►  │ ~~~~~~~~~~~~~~~►  │ ~~~~~~~~~~~~~~~►  │ ──────────────► │
     │  comprime,        │ guarda e          │ guarda e          │ guarda; entrega │
     │  divide em blocos │ retransmite       │ retransmite       │ quando o usuário│
     │                   │                   │                   │ conectar        │
     │                   │ ◄~~~~~~~ ACK ~~~~~│◄~~~~~~~ ACK ~~~~~~│ ◄── confirma ── │
```

"Assíncrona" quer dizer que remetente e destinatário **não precisam estar
conectados ao mesmo tempo**. A rede guarda a mensagem (store-and-forward) por
até 72 horas.

---

## 2. Objetivos

### 2.1 Objetivo geral
Criar uma rede sem fio **descentralizada, escalável e segura** para troca de
mensagens assíncronas usando LoRa, com bibliotecas abertas para que outros
desenvolvedores criem aplicações em cima dela.

> O objetivo original incluía **anonimato**. Ele foi retirado do escopo: dá
> muito trabalho e traz pouco benefício nesta etapa. Ver [decisão D-02](#7-decisões-de-projeto).

### 2.2 Objetivos específicos
1. Desenvolver o **firmware do nó** (ESP32-S3 + SX1262), que recebe por BLE,
   transmite e retransmite por LoRa, guarda mensagens e entrega por BLE.
2. Definir um **protocolo de pacotes** leve, cabendo nos limites do LoRa e da
   regulamentação brasileira.
3. Garantir a **entrega confiável** com:
   - CRC do rádio;
   - pedido de reenvio de blocos perdidos (NACK);
   - confirmação de entrega (ACK);
   - reenvio periódico.
4. Criar **bibliotecas para o dispositivo do usuário**:
   - **C++ Arduino** para ESP32;
   - **Dart/Flutter** para celulares e computadores.
5. Oferecer **dois níveis de segurança**:
   - nível 0: sem criptografia;
   - nível 1: com criptografia de ponta a ponta.
6. Permitir mensagens **individuais** e para **grupos** (públicos ou privados).
7. Enviar **arquivos grandes** via IPFS: a rede LoRa transporta apenas o hash.
8. Validar tudo com **testes automatizados** em PC e em hardware real.

---

## 3. Escopo: o que será implementado

O trabalho está dividido em quatro partes (documento "Projeto IOT2"):

| Parte | Conteúdo | Situação |
|---|---|---|
| **1. Segurança nível 0** | Rede funcional sem criptografia: nó, protocolo, BLE, bibliotecas, testes | **Concluída no código**; falta ligar o cartão SD e testar no Android |
| **2. Segurança nível 1** | Criptografia ponta a ponta (individual e grupos privados), IDs derivados de chaves, código de contato | **Concluída** (C++ e Dart; leitura do QR pela câmera ainda não testada) |
| ~~3. Segurança nível 2~~ | ~~Anonimato~~ | **Removida do escopo** |
| **4. Aplicações** | Arquivos grandes via IPFS, sincronização entre nós, nó de internet, aplicativo de mensagens, exemplos ESP32 | **Concluída no código**; nó de internet testado com Wi-Fi real; servidor de arquivos ainda sem endereço fixo; falta testar em campo |

**Incluído depois do escopo original:** nó de internet (ligação de regiões
distantes por MQTT com TLS e senha, em `servidor/mqtt`) e configuração por
arquivo (`config.ini`), que antes estavam como "futuro".

**Fora do escopo atual** (fica para projetos futuros):
- LoRaWAN e gateways;
- VLANs e redes privadas;
- anonimato;
- servidor IPFS num endereço fixo e sempre ligado (o servidor existe em Docker e foi publicado por túnel com HTTPS, mas só com o notebook ligado).

### 3.1 Fluxos de dados previstos

**Mensagem pequena (texto)** — já implementado no nível 0
1. O dispositivo comprime o texto (se valer a pena), criptografa (nível 1,
   futuro) e divide em blocos de até 121 B.
2. Envia ao nó por BLE: um pacote IDI 0, ou um cabeçalho IDI 2 seguido dos
   blocos IDI 1.
3. O nó espalha a mensagem pelo LoRa, depois de um atraso aleatório e de
   verificar que o canal está livre.
4. Cada nó que recebe:
   - remonta os blocos;
   - pede os que faltam por NACK;
   - guarda a mensagem;
   - retransmite com TTL − 1.
5. O nó onde o destinatário está conectado (ou se conectar depois) entrega a
   mensagem. O dispositivo confirma, e o nó espalha o ACK.

**Arquivo grande (mídia)** — previsto para a parte 4
1. O dispositivo comprime e criptografa o arquivo e o envia pela internet a um
   servidor com um nó IPFS.
2. O servidor fixa o arquivo (*pin*) e devolve o hash (CID).
3. O dispositivo envia pela rede LoRa um pacote IDI 3 contendo o CID.
4. O destinatário recebe o CID, baixa o arquivo pela internet quando puder,
   descriptografa e exibe.

---

## 4. Arquitetura

### 4.1 Componentes

| Componente | Tipo | Função |
|---|---|---|
| **Nó LoRa** | físico + firmware | Heltec V3. Recebe por BLE, transmite e retransmite por LoRa, guarda, entrega e propaga o ACK. Mostra logs no display |
| **Dispositivo do usuário (ESP32)** | físico + biblioteca C++ | ESP32 com a biblioteca `RedeLoRa`, para aplicações embarcadas (sensores, terminais) |
| **Dispositivo do usuário (celular/PC)** | biblioteca Dart/Flutter | App Android/Linux usando o pacote `rede_lora` |
| **Cartão SD** | físico | Guarda as mensagens do nó entre reinicializações (código pronto, módulo ainda não ligado) |
| **Nó de internet** | físico + servidor | Nó com Wi-Fi que publica e recebe as mensagens da rede por MQTT com TLS; liga redes de regiões distantes |
| **Servidor MQTT** | Docker (Mosquitto) | Intermediário do nó de internet, com usuário e senha, TLS e lista de acesso por rede |
| **Servidor IPFS** | Docker (kubo + API) | Recebe arquivos cifrados, fixa no IPFS e devolve o CID. Hoje roda no notebook, com endereço público por túnel da Cloudflare; falta um endereço fixo |
| **Simulador da rede** | PC (C++) | Roda a lógica do firmware com rádio, BLE e cartão simulados, para testar cenários sem placas |
| **Protocolo** | lógico | Formato dos pacotes LoRa e da interface BLE ([especificação](especificacao_protocolo.md)) |

### 4.2 Camadas do nó

```
┌─────────────────────────────────────────────────────────────┐
│ main.cpp  — inicialização, botão PRG, comandos de teste     │
├──────────────┬──────────────────────────────┬───────────────┤
│ Painel       │ No (lógica da rede)          │ Persistência  │
│ OLED+serial  │ flooding · remontagem · NACK │ RAM           │
│              │ ACK · reenvio · expiração    │ SD (pronto)   │
├──────────────┼───────────────┬──────────────┴───────────────┤
│              │ RadioLoRa     │ ServidorBle (NimBLE)         │
│              │ SX1262, CRC,  │ GATT, fila de eventos,       │
│              │ RSSI + CAD    │ notificação por conexão      │
├──────────────┴───────────────┴──────────────────────────────┤
│ RedeLoRa (biblioteca compartilhada): protocolo,             │
│ fragmentação/remontagem, compressão                         │
└─────────────────────────────────────────────────────────────┘
```

### 4.3 Organização do repositório

| Pasta | Conteúdo |
|---|---|
| `firmware_no/` | Firmware do nó (PlatformIO): `src/` (dispositivo), `lib/nucleo/` (lógica da rede, sem hardware), `lib/simulador/` (simulador no PC), `test/` (testes nativos) |
| `arduino/RedeLoRa/` | Biblioteca C++: protocolo (compartilhado com o nó), criptografia e cliente BLE para ESP32 |
| `firmware_usuario/` | Grava o exemplo `chat_serial` num ESP32 |
| `flutter/rede_lora/` | Pacote Dart/Flutter (`lib/`) e aplicativo de mensagens (`example/`) |
| `servidor/mqtt/` | Servidor MQTT do nó de internet (Docker, com teste de segurança) |
| `servidor/ipfs/` | Servidor de arquivos IPFS (Docker, com API e teste) |
| `servidor/receptor/` | Receptor das estações: MQTT → Firestore (Dart, Docker), com ferramentas de teste e de autorização |
| `site/` | Site das estações (Firebase Hosting): login, estações e gráficos em tempo real |
| `cartao_sd/` | `config.ini` modelo e instruções para o cartão do nó |
| `test_vectors/` | Pacotes de referência: o "contrato" entre C++ e Dart |
| `tools/` | Gerador dos vetores (Python) e teste de bancada automatizado |
| `docs/` | Esta documentação e os documentos técnicos |

---

## 5. Requisitos

### 5.1 Requisitos funcionais

| ID | Requisito | Situação |
|---|---|---|
| RF-01 | O usuário se conecta a um nó por BLE e se registra com um ID de 4 bytes e até 8 grupos | ✅ |
| RF-02 | O usuário envia mensagens a outro usuário ou a um grupo | ✅ (grupo sem teste com vários membros) |
| RF-03 | Mensagens de até ~30 KB (depois de comprimidas) são divididas em blocos e remontadas | ✅ |
| RF-04 | O nó retransmite mensagens com TTL (saltos) e descarta duplicatas | ✅ |
| RF-05 | O nó guarda mensagens não entregues e as entrega quando o destinatário se conecta | ✅ |
| RF-06 | O destinatário confirma o recebimento e a rede propaga o ACK | ✅ |
| RF-07 | Blocos perdidos são pedidos de novo aos vizinhos (NACK) | ✅ |
| RF-08 | Mensagens pendentes são reenviadas periodicamente e expiram após 72 h | 🟡 (testado em tempo virtual, 72 h e 7 dias; sem teste de longa duração real) |
| RF-09 | O remetente é avisado quando a mensagem foi aceita pelo nó e quando foi entregue | ✅ |
| RF-10 | O nó mostra logs e estado no display e na serial | ✅ |
| RF-11 | As mensagens do nó sobrevivem a reinicializações (cartão SD) | 🟡 (lógica testada no simulador; na placa o cartão foi detectado e o `config.ini` lido; falta testar a gravação) |
| RF-12 | Criptografia ponta a ponta (nível 1) para mensagens individuais e grupos privados | ✅ |
| RF-13 | Grupos públicos (só ID) e privados (nome + senha) | ✅ |
| RF-14 | Envio de arquivos grandes via IPFS (IDI 3) | ✅ (servidor local, com endereço público por túnel; falta endereço fixo) |
| RF-15 | Nós sincronizam o estado das mensagens quando a rede está ociosa | ✅ (resumo IDI 7 e presença IDI 6; simulador e 2 placas) |
| RF-16 | Opção sem criptografia para testes e dados rápidos (nível 0) | ✅ |
| RF-17 | Configuração do nó por arquivo `config.ini` (cartão SD ou memória interna) | ✅ (memória interna testada na placa; cartão no simulador) |
| RF-18 | Nó de internet: liga o nó a um servidor MQTT com senha e TLS | ✅ (2 nós com Wi-Fi real e servidor na nuvem, 16 de 16 em 2026-11-16) |
| RF-19 | Aplicativo de mensagens (conversas, contatos, grupos, arquivos, fila sem nó); foto e vídeo abrem na conversa e o botão baixa para `Download/Rede Lora` | 🟡 (Linux com BLE real; Android usado num celular e num tablet em 2026-11-16; a versão com visualizador de arquivos ainda não foi instalada) |
| RF-20 | Receptor das estações: recebe leituras pelo MQTT, confirma a entrega só depois de gravar no Firestore | ✅ (leitura simulada, 2026-11-17; falta a estação real) |
| RF-21 | Site de monitoramento com login: estações, valores atuais e gráficos em tempo real | ✅ (login e leitura conferidos; dados reais ainda não) |

### 5.2 Requisitos não funcionais

| ID | Requisito | Como é atendido |
|---|---|---|
| RNF-01 | Cada transmissão deve durar menos de 400 ms | Pacote máximo de 128 B em SF10/BW500 ≈ 310 ms |
| RNF-02 | Integridade dos pacotes | CRC-16 do LoRa; pacote corrompido é descartado |
| RNF-03 | Compatibilidade entre C++ e Dart | Vetores de teste comuns, little-endian, deflate cru |
| RNF-04 | Funcionar em ESP32 com pouca RAM | Compressor próprio (~33 KB), sem alocações grandes na pilha |
| RNF-05 | Não travar o nó com callbacks do BLE | Os callbacks só enfileiram eventos; o `loop()` os processa |
| RNF-06 | Escalável sem servidor central | Flooding com TTL, deduplicação e reenvios com supressão |
| RNF-07 | Multiplataforma no usuário | Flutter (Android e Linux agora; iOS, Windows e macOS depois) |
| RNF-08 | Testável | Testes de unidade (C++ e Dart) e teste de bancada automatizado |
| RNF-09 | Privacidade (nível 1) | Criptografia ponta a ponta; os nós não leem o conteúdo |

### 5.3 Requisitos físicos (hardware)

| Item | Especificação | Quantidade atual | Observação |
|---|---|---|---|
| Nó | Heltec WiFi LoRa 32 **V3** (ESP32-S3FN8, SX1262, OLED 0,96" 128×64, CP2102) | 2 | A versão V4 tem outra pinagem |
| Antena | 915 MHz, conector da placa | 2 | **Nunca transmitir sem antena** |
| Dispositivo do usuário embarcado | Qualquer ESP32 com BLE (testado: ESP32-D0WD, 4 MB) | 1 | Placas Arduino sem BLE não são suportadas |
| Módulo de cartão microSD (SPI) | 3,3 V, ou 5 V com regulador | 0 | Ligar em GPIO 4/5/6/7 (ver [hardware](hardware.md)) |
| Cartão microSD | FAT32 | 0 | |
| Computador | Com Bluetooth para o app Linux; USB para gravar | 1 | BlueZ instalado |
| Celular Android | Android 6+ com BLE | — | Para testar o app |
| Alimentação em campo | Bateria LiPo 3,7 V (conector da Heltec) ou fonte USB | — | Painel solar para nós fixos (futuro) |
| *Recomendado* | 3ª placa Heltec | — | Para testar múltiplos saltos de verdade |

### 5.4 Requisitos lógicos (software)

| Item | Versão usada | Uso |
|---|---|---|
| PlatformIO Core + plataforma `espressif32` | 7.0.1 (Arduino-ESP32 2.0.17) | Compilar e gravar firmware |
| Python 3 + pyserial | sistema | Teste de bancada, gerador de vetores |
| GCC + zlib (PC) | sistema | Testes nativos do protocolo |
| Flutter / Dart | 3.47.5 / 3.13.4 | Biblioteca e app |
| CMake, Ninja, Clang, GTK3 | sistema | Compilar o app Linux |
| BlueZ | 5.87 (instalado) | BLE no Linux; usado nos testes com BLE real |
| Android SDK | instalado; APK de release gerado | Compilar o app Android (o APK ainda não foi testado num celular) |
| Git | sistema | Versionamento |

---

## 6. Dependências

### 6.1 Firmware do nó

| Biblioteca | Versão | Licença | Para quê |
|---|---|---|---|
| ropg/Heltec_ESP32_LoRa_v3 | 0.9.2 | MIT | Pinos da placa, display, botão, instância do rádio |
| jgromes/RadioLib | 7.8.1 (via Heltec) | MIT | Driver do SX1262 (LoRa, CRC, CAD, RSSI) |
| ThingPulse ESP8266 and ESP32 OLED driver for SSD1306 | 4.6.2 (via Heltec) | MIT | Display OLED |
| HotButton | 0.1.1 (via Heltec) | MIT | Botão PRG |
| h2zero/NimBLE-Arduino | **1.4.3** (fixada) | Apache 2.0 | Servidor BLE (menos RAM que o BLE padrão) |
| SD / FS / SPI (Arduino-ESP32) | do core | LGPL | Cartão SD (aguarda o módulo) |
| Monocypher | 4.0.2 (copiada em `arduino/RedeLoRa/src/`) | BSD-2 ou CC0 | Criptografia nível 1 (X25519, XChaCha20-Poly1305, Argon2id) |
| knolleary/PubSubClient | 2.8 | MIT | Nó de internet: cliente MQTT (`ponte_mqtt`); Wi-Fi e TLS vêm do core ESP32 |
| `RedeLoRa` (própria) | 0.1.0 | — | Protocolo, blocos, compressão, criptografia |

Servidores (Docker): Eclipse Mosquitto 2.1.2 (MQTT) e kubo 0.32.1 (IPFS), com
uma API própria em Python para o envio de arquivos.

### 6.2 Biblioteca do usuário ESP32
- NimBLE-Arduino 1.4.3 (cliente BLE).
- `tinfl` da ROM do ESP32 (descompressão deflate; já está no chip).

### 6.3 Biblioteca Flutter

| Pacote | Versão | Observação |
|---|---|---|
| flutter_blue_plus | ^2.3.14 | **Licença própria:** gratuita para uso pessoal, educacional e sem fins lucrativos (`License.nonprofit`); **paga para uso comercial** |
| dart:io (ZLib) | SDK | Deflate cru. Não funciona na web |
| cryptography | ^2.9.0 | X25519, XChaCha20-Poly1305, Argon2id (nível 1) |

### 6.4 Testes e ferramentas
- Unity (ThrowTheSwitch) 2.6.1, via PlatformIO, para os testes nativos C++.
- flutter_test, para os testes Dart.
- pyserial, para o teste de bancada.

### 6.5 Política de versões
- As versões ficam **fixadas** no `platformio.ini`, porque o NimBLE 2.x tem
  outra API.
- Atualizar uma dependência = criar um ramo, rodar todos os testes
  (nativo, Dart e bancada) e só então fazer o merge.

---

## 7. Decisões de projeto

Cada decisão traz o contexto, a escolha e as alternativas descartadas.

| ID | Decisão | Motivo | Alternativas descartadas |
|---|---|---|---|
| D-01 | **ACK = aviso de recebimento** (IDI 4); integridade pelo **CRC-16 do LoRa** | O CRC já é feito pelo rádio (`setCRC(2)`); não precisa existir no protocolo | Campo de CRC próprio |
| D-02 | **Sem anonimato** | Muita complexidade, pouco benefício agora | Nível 2 com roteamento anônimo |
| D-03 | **Flooding com TTL de saltos (padrão 7)** | Simples, robusto, não exige tabelas de rota; a deduplicação limita o tráfego | Roteamento por tabelas; TTL por tempo |
| D-04 | **Validade local separada do TTL**: 72 h para pendentes, 7 dias para o registro de entregue | TTL controla o alcance; o tempo controla o armazenamento. O registro dura mais para cópias atrasadas não "ressuscitarem" | Usar o TTL para as duas coisas |
| D-05 | **Pacote máximo de 128 B, SF10 / BW 500 kHz / CR 4/5, 917 MHz** | 500 kHz dispensa o salto de frequência da Anatel (ver `regulamentacao.md`); ~310 ms no ar | SF9/250 (padrão inicial: exigiria salto e saía da faixa); 255 B (tempo no ar longo) |
| D-06 | **Tamanhos dos campos**: IDs de 4 B, nº de blocos de 1 B, CID binário de 34 B | 4 B evita colisões até ~77 mil mensagens; 255 × 121 B ≈ 30 KB basta para texto | IDs de 2 B (colisão por volta de 300 mensagens) |
| D-07 | **Byte de controle**: IDI (3 bits) + nível + grupo + comprimido | Cabe tudo em 1 byte, com espaço para IDI 6 e 7 | Bytes separados |
| D-08 | **NACK (IDI 5) com bitmap de 32 B, só para vizinhos (TTL 1)**; bit 255 = "falta o cabeçalho" | O LoRa detecta erro, mas não reenvia; um pedido cobre vários blocos; a supressão evita respostas duplicadas | Depender só do reenvio periódico |
| D-09 | **Grupos sem ACK**; expiram por tempo | Há vários destinatários; um ACK pararia a entrega aos outros | ACK por membro |
| D-10 | **Compressão, criptografia e divisão no dispositivo do usuário**; o nó só junta e divide para guardar e reenviar | O nó não precisa ver o conteúdo (privacidade no nível 1) | Fazer no nó |
| D-11 | **Deflate cru** com flag "comprimido" (só comprime se diminuir) | Padrão em todas as linguagens; textos curtos às vezes crescem | heatshrink, unishox (sem versão em Dart) |
| D-12 | **Compressor deflate próprio no ESP32** (LZ77 + Huffman fixo) | O compressor da ROM precisaria de ~165 KB de RAM | miniz completo, tdefl da ROM |
| D-13 | **Um canal fixo** no básico; salto de frequência na fase de conformidade | Simplicidade; com 2 nós não há congestionamento | Canais por mensagem (ideia original) |
| D-14 | **Sem curta/longa distância** (SF único) | Nós em SFs diferentes não se escutam | Dois perfis de alcance |
| D-15 | **Antes de transmitir: atraso aleatório + RSSI instantâneo + CAD** | O CAD sozinho interrompe uma recepção em andamento (achado nos testes) | Só CAD; ALOHA puro |
| D-16 | **Pausa de 2–3,5 s entre mensagens diferentes** e variação de ±20% nos reenvios | Evita colidir com a retransmissão dos vizinhos e reenvios simultâneos (achado nos testes) | Intervalos fixos |
| D-17 | **Somente ESP32** como usuário embarcado | Placas sem BLE exigiriam um módulo e um driver extras | Suportar o HM-10 |
| D-18 | **Flutter para Android e Linux** primeiro | Prioridade da equipe | Todas as plataformas de uma vez |
| D-19 | **IDs e chaves trocados por QR code**, fora da rede | Evita um sistema de distribuição de chaves pela rede | Diretório de chaves na rede |
| D-20 | **NimBLE-Arduino 1.4.3** no nó e no usuário | Menos RAM; várias conexões | BLE padrão do core (Bluedroid) |
| D-21 | **BLE**: 3 características (entrada, saída, controle) e o mesmo formato de pacote do LoRa | O nó só repassa; um único parser | Formato próprio para o BLE |
| D-22 | **Nome BLE curto `RL-XXXX`** dentro do anúncio | A resposta ao scan se perdia às vezes (achado nos testes) | Nome longo na resposta ao scan |
| D-23 | **Persistência atrás de uma interface** (RAM agora, SD depois via `-DUSAR_CARTAO_SD`) | Desenvolver sem o módulo e trocar sem mexer na lógica | Código comentado |
| D-24 | **SD no barramento HSPI (GPIO 4–7)** | O rádio ocupa o SPI padrão; pinos livres e sem função de boot | Compartilhar o SPI do rádio |
| D-25 | **Vetores de teste gerados por uma 3ª implementação** (Python) | Contrato neutro entre C++ e Dart | Copiar valores à mão |
| D-26 | **Nível 1**: X25519 + XChaCha20-Poly1305 (nonce de 24 B, sorteado); ID = hash da chave pública; grupos privados com chave derivada por Argon2id | Algoritmos modernos, leves e disponíveis em C (Monocypher) e Dart. O XChaCha20 aceita nonce aleatório sem risco de repetição | RSA (chaves grandes demais para LoRa); ChaCha20 de 12 B de nonce (exigiria contador) |
| D-27 | **Nó de internet por MQTT com senha, TLS e lista de acesso por rede** | MQTT é um padrão maduro, com broker pronto; a segurança vem do broker configurado (usuário, senha, certificado, ACL) | WebSocket próprio: exigiria servidor e protocolo novos; MQTT sem TLS (senha em claro) |
| D-28 | **Configuração em `config.ini`** no cartão ou na memória interna (LittleFS) | Muda nome, rádio, Wi-Fi e modo sem recompilar; sem cartão, a memória interna serve | Constantes no código; JSON (mais difícil de editar à mão) |
| D-29 | **Presença (IDI 6) e resumo de IDs (IDI 7)** em vez de reenviar tudo ao reencontrar um vizinho | Sincroniza só o que falta; o defeito "afastar e aproximar" vinha de não reenviar pendentes | Reenviar tudo; filtro de Bloom (fica como melhoria) |
| D-30 | **Lógica da rede separada do hardware** (`lib/nucleo`), com simulador no PC | Testa a mesma lógica do firmware em cenários com dezenas de nós e tempo virtual | Testar só na bancada, com 2 placas |
| D-31 | **Eco**: a origem repete a própria mensagem (até 2 vezes) se não ouvir vizinho repassando, após 12 s | Cobre a perda no primeiro salto, que antes só era corrigida após 2 min. Não se aplica aos nós de repasse, para não multiplicar o tráfego | Confiar só no reenvio periódico |
| D-32 | **Referência de arquivo** (IDI 3) de 51 a 66 B: versão, multihash, semente e nome limitado a 15 B | Cabe num pacote mesmo com os 48 B da criptografia nível 1; o arquivo em si vai pela internet | Enviar o arquivo pelo LoRa (30 KB seriam minutos no ar); nome sem limite |
| D-33 | **Arquivos cifrados no aparelho** antes do envio ao servidor IPFS | O servidor e quem invadir não leem o conteúdo; a chave fica com os usuários | Cifrar no servidor (ele veria o arquivo) |
| D-34 | **MQTT gerenciado (EMQX Cloud Serverless) em vez de servidor próprio na AWS** | A conta da AWS não estava acessível e a AWS não era exigência; o plano gratuito dispensa manter uma máquina. O firmware não muda | AWS; Mosquitto próprio (continua no repositório); HiveMQ (o plano gratuito foi descontinuado) |
| D-35 | **Receptor como destinatário da rede, fora do Firebase** | O MQTT carrega pacotes crus e a rede exige o ACK; as Cloud Functions não mantêm uma conexão aberta e exigem plano pago | Firebase falando MQTT; central física (ESP32 + Wi-Fi) |
| D-36 | **Confirmar a entrega só depois de gravar no banco** | Se a gravação falhar, os nós reenviam (até 72 h) e nenhuma leitura se perde; reenvios regravam o mesmo documento | Confirmar ao receber |
| D-37 | **Controle de acesso do site por lista `/admins`**, não só por login | Quem criar uma conta pelo site não ganha acesso aos dados; a lista fica fora do alcance dos clientes | Regra `request.auth != null` (qualquer conta lê) |
| D-38 | **Site estático em JavaScript puro, gráficos em SVG próprio** | Sem compilação nem dependências; Hosting estático e gratuito; controle total do desenho | Framework (React etc.); biblioteca de gráficos |
| D-39 | **Arquivos por túnel da Cloudflare (endereço temporário)** na demonstração | HTTPS sem abrir porta nem ter domínio; gratuito | Máquina na nuvem; domínio próprio com túnel nomeado |

---

## 8. O que já foi implementado

### 8.1 Firmware do nó (`firmware_no/`) — testado em hardware
- **Rádio**:
  - SX1262 a 917 MHz, SF10/BW500, CRC ligado;
  - recepção por interrupção;
  - RSSI + CAD antes de transmitir;
  - fila de transmissão com atrasos aleatórios e pausas.
- **Protocolo**: IDI 0 a 5 completos. O IDI 3 (IPFS) é tratado como mensagem
  única.
- **Rede**:
  - flooding com TTL e deduplicação;
  - remontagem de blocos fora de ordem, inclusive blocos que chegam antes do
    cabeçalho;
  - NACK com supressão de respostas duplicadas;
  - ACK com registro de entregue;
  - reenvio periódico com variação e adiamento;
  - expiração.
- **BLE**:
  - servidor GATT com até 3 conexões;
  - registro de ID e grupos;
  - entrega das mensagens guardadas;
  - confirmação e eventos (REGISTRADO, ACEITA, ENTREGUE, ERRO).
- **Memória**: tabela na RAM (96 mensagens / 48 KB) com descarte das mais
  antigas.
- **Cartão SD**: implementado e compilando, desativado até o módulo ser ligado.
- **Display**: páginas LOG, STATUS e TABELA (botão PRG). Logs com hora na serial.
- **Teste**: o comando serial `perder <n>` força perda de blocos.
- **Uso de recursos**: 9,4% da RAM estática e 18,2% da flash.

### 8.2 Biblioteca C++ do usuário (`arduino/RedeLoRa/`) — testada em hardware
- Protocolo, fragmentação e remontagem, compressão e descompressão.
- `ClienteRedeLoRa`:
  - busca do nó com novas tentativas e diagnóstico (`ultimoErro()`);
  - conexão, registro e grupos;
  - envio com compressão automática;
  - recepção, remontagem, descompressão e confirmação;
  - callbacks.
- Exemplo `chat_serial`, com o ID salvo na flash.
- Uso de recursos: 11% da RAM e 47% da flash (ESP32 de 4 MB).

### 8.3 Biblioteca Flutter (`flutter/rede_lora/`) — testes de unidade
- Protocolo, fragmentação e remontagem, compressão, criptografia e arquivos:
  **48 testes passando**, com os mesmos vetores do C++.
- `ClienteRedeLoRa` (busca, conexão, registro, envio, recepção, streams de
  eventos), testado com BLE real no Linux (16 de 16, 2 nós).
- Aplicativo de mensagens (`example/`): serviço e telas, 15 de 19 testes
  neste computador (4 comparações de imagem falham por diferença de
  renderização, ver [testes](testes.md)); BLE real no Linux, 18 de 18.
  O Android não foi compilado nem testado num celular.

### 8.4 Qualidade e ferramentas
- **Testes nativos C++**: 50 casos (protocolo, criptografia, rede simulada e
  exemplo ESP32), com fragmentação de 0 a 30 855 B e compressão conferida com
  a zlib.
- **Teste de bancada automatizado**: 6 etapas com 2 nós e 1 ESP32.
  **10 de 10 rodadas sem falha** em 2026-10-19; não repetido desde as
  mudanças de presença, resumo e criptografia.
- **Servidores**: MQTT 7 de 7 e IPFS 12 de 12 (`testar.sh`).
- **Gerador de vetores** em Python.
- **Documentação**: ver [guia de documentação](guia_documentacao.md) para o
  que está pronto e o que falta; resultados em [testes](testes.md).

---

### 8.5 Itens da versão 1.1 (desde 19/10/2026)
- **Presença e resumo** (IDI 6 e 7): vizinho novo dispara a sincronização; a
  cada 30 min, com a rede parada, cada nó manda só o que falta ao outro.
- **Configuração**: `config.ini` no cartão SD ou na memória interna
  (`docs/configuracao.md`); código de erro 3 quando a tabela fica sem espaço.
- **Nó de internet** (`docs/no_internet.md`): Wi-Fi, MQTT com senha e TLS,
  servidor com ACL por rede; testado com Wi-Fi real e servidor na nuvem em
  16/11/2026.
- **Criptografia nível 1** (`docs/criptografia.md`): X25519, XChaCha20-Poly1305,
  Argon2id para grupos privados, código de contato `RL1:...`.
- **Arquivos por IPFS** (`docs/arquivos_ipfs.md`): cifragem no aparelho e
  referência de 51 a 66 B pela rede.
- **Exemplos ESP32**: `ola_rede`, `chat_serial` (com criptografia) e
  `estacao_sensor`.
- **Anatel**: 917 MHz, 500 kHz e SF10, com o que isso dispensa
  (`docs/regulamentacao.md`).
- **Aplicativo de mensagens** (`docs/aplicativo.md`).
- **Simulador da rede** no PC com cenários para múltiplos saltos, perdas, BLE,
  cartão SD e tempo longo.

## 9. O que ainda falta implementar

Prioridade sugerida, de cima para baixo.

Estado em 16/11/2026. Tudo o que está em "Falta" depende de hardware, de
tempo ou de uma decisão da equipe; o código dos itens de software está pronto.

### 9.1 Nível 0 — o que falta testar
| Tarefa | Detalhe | Depende de |
|---|---|---|
| Terminar o teste do cartão SD | Detecção e `config.ini` do cartão já vistos na placa (16/11); falta gravar, reiniciar, recuperar e medir o tempo de escrita | Soldar a barra de pinos do módulo H8-003 |
| Testar o aplicativo no Android | Instalar o APK, ler QR, enviar arquivo (Linux já testado com BLE real) | Celular Android |
| Testar múltiplos saltos com hardware | 3ª placa; no PC, o simulador já cobre 5 saltos | 3ª placa |
| Testar grupos e várias conexões com hardware | 2+ dispositivos no mesmo nó; grupo com membros em nós diferentes | 2º dispositivo de usuário |
| Teste de longa duração | Reenvios, expiração de 72 h e 7 dias e virada do `millis()` com as placas ligadas por dias | Bancada ligada por dias |
| Teste de alcance em campo | RSSI/SNR por distância, potência maior, antenas externas | Saída de campo |
| Repetir o teste de bancada | Rodar `tools/teste_bancada.py` de novo com presença, resumo e criptografia | 3 placas |
| Afastar e aproximar com hardware | Deve aparecer `VIZINHO` e `RESUMO` em até ~20 s | 2 placas |

### 9.2 Nível 1 — o que falta
- [ ] Leitura do QR pela câmera no Android (o QR é gerado no app; a leitura
  pela câmera não foi testada).
- [ ] Criptografia de ponta a ponta entre dois aparelhos reais (hoje testada
  no simulador, nos vetores comuns C++/Dart e em `teste_ble.dart` com 2 nós).

### 9.3 Parte 4 — aplicações
- [ ] **Servidor de arquivos num endereço fixo**: máquina sempre ligada com
  Docker e HTTPS na API. Hoje o servidor roda no notebook (12 de 12) e é
  publicado por um túnel da Cloudflare com HTTPS, cujo endereço muda a cada
  vez (ver [arquivos_ipfs.md](arquivos_ipfs.md)). A AWS foi descartada: não
  é exigência do trabalho.
- [ ] HTTP de arquivos no ESP32 (`enviarArquivoHttp` e `baixarArquivoHttp` em
  `arduino/RedeLoRa/src/arquivo_http.*` existem, mas não foram testados numa placa).
- [x] **Nó de internet com Wi-Fi real**: 2 nós ligados a um servidor MQTT na
  nuvem (EMQX Cloud), isolados no rádio, 16 de 16 em 16/11/2026
  ([testes.md](testes.md), seção 4.1). Falta observar o Wi-Fi caindo e
  voltando no meio de uma conversa.
- [ ] **Conformidade Anatel**: conferir o texto oficial do Ato 14.448 e da
  Resolução 680 (o portal estava fora do ar; ver [regulamentacao.md](regulamentacao.md)).
- [ ] Aplicações de demonstração em campo (ver seção 12); o exemplo
  `estacao_sensor` precisa ser gravado num ESP32.
- [x] Sincronização em ociosidade (IDI 6 e 7), feita: ver seção 8.5.

### 9.4 Documentação
- [x] Roteiro de demonstração: "primeiro uso" em [aplicativo.md](aplicativo.md)
  e roteiro de bancada em [bibliotecas.md](bibliotecas.md).
- [x] Guia para finalizar a documentação: [guia_documentacao.md](guia_documentacao.md).
- [x] Guia de reprodução, do zero até o estado de 2026-11-17: [guia_implantacao.md](guia_implantacao.md).
- [x] Guia completo em PDF (tecnologias, configuração, desenvolvimento; 111 páginas, com exercícios e respostas): `docs/guia_completo_rede_lora.pdf`, gerado por `docs/livro/construir.sh` a partir de `docs/livro/*.md`.
- [ ] Principais aplicações com cenários detalhados (a seção 12 lista as
  áreas; faltam os cenários com passos).
- [ ] Cronograma (não está no repositório).
- [ ] Imagens dos componentes e dos fluxos de dados. Hoje há só as telas do
  aplicativo em `docs/imagens/`.
- [ ] Depois de a documentação estar fechada, `docs/proximos_passos.md` pode
  ser apagado ou resumido.

---

## 10. Estratégias de organização

### 10.1 Divisão da equipe
Pelo documento original, cada pessoa tem uma frente principal. A equipe decidiu
fazer tudo junto, por partes. Mesmo assim, ter um **responsável por frente**
ajuda a revisar e manter:

| Frente | Responsável sugerido | Pasta |
|---|---|---|
| Firmware do nó | Paulo | `firmware_no/` |
| Biblioteca C++ (ESP32) | Charles | `arduino/RedeLoRa/` |
| Biblioteca e app Flutter | Rafael | `flutter/rede_lora/` |
| Protocolo e vetores | todos (mudança exige acordo) | `docs/especificacao_protocolo.md`, `tools/`, `test_vectors/` |

### 10.2 O protocolo é o contrato
1. Toda mudança de formato começa pela `especificacao_protocolo.md`.
2. Depois atualiza `tools/gerar_vetores.py` e regenera os vetores.
3. Só então muda o C++ e o Dart. **Os dois testes têm de passar antes do merge.**
4. Mudanças incompatíveis aumentam a versão do protocolo (hoje "versão 1").

### 10.3 Fluxo de trabalho com git
- Ramo `main` sempre funcionando. Cada tarefa num ramo próprio
  (`feat/cartao-sd`, `fix/nack-timeout`).
- Mensagens de commit no imperativo, dizendo o quê e o porquê
  ("Liga cartão SD no HSPI").
- Pull request revisado por outra pessoa da equipe.
- Marcar versões que funcionam em hardware (`v0.1-nivel0`).

### 10.4 Definição de "pronto"
Uma tarefa só está pronta quando:
- [ ] compila (`pio run`, `flutter analyze`);
- [ ] os testes de unidade passam (`pio test -e native`, `flutter test`);
- [ ] quando afeta rádio ou BLE: o teste de bancada passa **várias rodadas
  seguidas** (sugestão: 5);
- [ ] a documentação foi atualizada (`docs/`).

### 10.5 Bancada e testes
- Identificar as placas com etiquetas (nó A = AEA4, nó B = E514). As portas
  `/dev/ttyUSBx` mudam conforme a ordem dos cabos; usar `pio device list`.
- Antenas sempre conectadas; potência baixa (2 dBm) na bancada.
- Guardar os logs dos testes que falharem: intermitências só aparecem
  repetindo.
- Usar o `perder <n>` e outros comandos de teste para provocar falhas de
  propósito.

### 10.6 Gestão das tarefas
- Usar as fases do [plano](plano.md) como quadro (Kanban: a fazer → fazendo →
  revisão → pronto).
- Cada item da seção 9 vira uma *issue* com critério de aceite.
- Reunião curta semanal: o que foi feito, o que trava, o que testar na bancada.

---

## 11. Lições aprendidas

| # | Lição | Como aprendemos | Consequência |
|---|---|---|---|
| L-01 | **O CRC do LoRa só detecta erro; não reenvia nada** | Leitura do código do RadioLib | Criamos o NACK |
| L-02 | **O Brasil não tem duty cycle de 1%, mas tem 400 ms por canal** | Pesquisa; o exemplo da Heltec usa regra europeia e 866 MHz | Pacote máximo de 128 B; salto de canais planejado |
| L-03 | **O CAD interrompe uma recepção em andamento** | Teste de bancada: o nó B perdia blocos | RSSI instantâneo antes do CAD |
| L-04 | **Rádio half-duplex + flooding = colisões** se os nós transmitem em seguida | Teste de bancada | Pausa entre mensagens, atrasos aleatórios, silêncio após receber |
| L-05 | **Temporizadores iguais sincronizam os nós** e eles reenviam juntos | Os dois nós reenviaram no mesmo segundo | Variação de ±20% e adiamento ao ouvir outro |
| L-06 | **A resposta ao scan BLE pode se perder**; o anúncio tem só 31 bytes | Falha intermitente de conexão | Nome curto no anúncio, novas tentativas, filtro de duplicatas desligado |
| L-07 | **O NimBLE 1.4 não notifica uma conexão específica** | Leitura da API | Uso direto de `ble_gattc_notify_custom` |
| L-08 | **A biblioteca da Heltec define variáveis globais no header** e as macros de pinos conflitam com a placa | Erros de compilação | Incluir `Arduino.h` antes; o header só no `main.cpp` |
| L-09 | **O compressor da ROM do ESP32 precisa de muita RAM** | Leitura dos headers da ROM | Compressor próprio de ~33 KB |
| L-10 | **Cópias atrasadas recriavam remontagens "fantasma"** | Teste de unidade | Lista de mensagens recém-concluídas |
| L-11 | **Testes de hardware precisam de muitas rodadas** | 3 problemas só apareceram depois de várias execuções | Definição de pronto com várias rodadas |
| L-12 | **O teste também erra** (ordem das mensagens, quantidade de blocos no NACK) | Falsos negativos no script | Testar o comportamento, não detalhes incidentais |
| L-13 | **Vetores gerados por uma 3ª implementação** pegam divergências cedo | Planejamento | `tools/gerar_vetores.py` |
| L-14 | **Licenças de dependências mudam** (flutter_blue_plus 2.x é paga para uso comercial) | Leitura do código do pacote | BLE isolado num único arquivo |
| L-15 | **O toolchain do ESP32 usa um padrão C++ mais antigo** que o do PC | Erro de inicialização de struct | Construtores explícitos em vez de inicialização agregada |
| L-16 | **Callbacks do BLE rodam em outra tarefa** | Projeto (FreeRTOS) | Fila de eventos processada no `loop()` |
| L-17 | **O `flutter_blue_plus` no Linux é bem mais limitado que no Android** (MTU, filtro de busca, cache do BlueZ) | Primeiro teste com BLE real | Contornos em `cliente_ble.dart`; testar cada plataforma com hardware |
| L-18 | **Anúncios de presença sincronizados** colidem, como os reenvios | Simulador | Atraso aleatório antes do anúncio |
| L-19 | **Manutenção de 1 s em fase** faz os nós saírem juntos do silêncio de 500 ms | Simulador | Desfasar a manutenção entre nós |
| L-20 | **Controle preso atrás de dados na fila** chega com informação velha | Simulador | ACK, NACK, presença e resumo passam à frente dos dados |
| L-21 | **Perda no primeiro salto só era corrigida após 2 min** | Simulador (cenário "sem eco") | Eco: a origem repete em 12 s (D-31) |
| L-22 | **`exigirCriptografia` aceitava mensagem em claro** com o ID da central forjado | Teste do exemplo `estacao_sensor` | Descartar o que chega sem cifra; corrigido na biblioteca |
| L-23 | **A biblioteca Dart dizia "conectado" antes do registro** | Encontrado na revisão da biblioteca | O estado só vira "conectado" depois do registro |
| L-24 | **Cartão SD e rádio no mesmo barramento SPI** conflitam | Encontrado no planejamento dos pinos | SD no HSPI, GPIO 4–7 (D-24) |
| L-25 | **Barra de pinos só encaixada dá contato intermitente**: o multímetro mede 3,3 V e o cartão não responde | Primeira montagem do módulo SD (2026-11-16) | Soldar os pinos; um programa de diagnóstico que testa velocidades e ordens de fios separa "contato" de "código" |
| L-26 | **Mudar só a frequência não isola duas placas lado a lado** (8 MHz de diferença ainda vazam pacotes) | Teste do nó de internet | Mudar também o SF para provar que a mensagem passou pela internet |
| L-27 | **Planos gratuitos mudam**: o HiveMQ Serverless foi descontinuado enquanto o projeto era feito | Tentativa de criar o cluster | Conferir a página de preços na hora e ter alternativa (EMQX, Mosquitto próprio) |
| L-28 | **O ID do banco Firestore pode não ser `(default)`**: o console deixa escolher | Erro 404 do receptor com o banco existente | ID configurável (`FIREBASE_BANCO`, `firestoreDatabaseId`) |
| L-29 | **A chave pública do Firebase não é segredo, a de serviço é**: quem protege os dados são as regras e a lista `/admins` | Planejamento da segurança do site | Regras fechadas; chave de serviço só no receptor e fora do git |
| L-30 | **`docker kill` conta como parada manual**: não reinicia o contêiner | Teste de reinício do receptor | Simular queda real matando o processo por fora do Docker |
| L-31 | **Gráfico medido antes de a grade estar completa sai encolhido** | Captura de tela do site | Montar todos os cartões e só então desenhar; redesenhar ao mudar a largura |
| L-32 | **A regra de "lacuna" na linha precisa ser local**, não pela mediana global | Dados com intervalos de envio diferentes | Comparar cada intervalo com os vizinhos |

---

## 12. Aplicações possíveis

| Área | Aplicação | Por que a rede serve |
|---|---|---|
| **Zona rural / agro** | Avisos entre propriedades, recados para funcionários no campo, alertas de máquinas | Sem cobertura celular; mensagens podem esperar |
| **Sensores (IoT)** | Estações meteorológicas, nível de rios e caixas d'água, armadilhas de pragas com ESP32 como "usuário" | A biblioteca C++ permite que um sensor envie dados como mensagens |
| **Defesa civil e desastres** | Comunicação quando a rede celular cai (enchentes, deslizamentos) | Descentralizada, a bateria, guarda e entrega quando possível |
| **Comunidades isoladas** | Ribeirinhas, indígenas, quilombolas, ilhas | Baixo custo por nó (~R$ 100–150) e sem mensalidade |
| **Trilhas, montanhismo, expedições** | Mensagens entre grupos e pontos de apoio | Alcance de quilômetros com visada |
| **Campus e eventos** | Recados em feiras, festivais, competições | Rede temporária montada em minutos |
| **Brigadas e segurança** | Brigadistas, vigilância de reservas florestais | Grupos e confirmação de entrega |
| **Educação** | Laboratório de redes, protocolos, sistemas embarcados e criptografia | Código aberto e didático |
| **Arquivos via IPFS** | Fotos de ocorrências, laudos, documentos | A rede LoRa leva só o hash; o arquivo vai pela internet quando houver |
| **Redes privadas (futuro)** | Empresa, condomínio, fazenda com sua própria rede isolada | VLANs / sync word / canais próprios |

---

## 13. Melhorias e funcionalidades futuras

### 13.1 Rede e rádio
- **Flooding gerenciado**: nós mais distantes (RSSI mais baixo) retransmitem
  primeiro; quem ouve uma retransmissão melhor desiste (como no Meshtastic).
  Reduz o tráfego em redes densas.
- **ACK com rota de volta**: lembrar de quem veio a mensagem para não espalhar
  o ACK pela rede inteira.
- **Salto de frequência** (Anatel) e **canais por rede** (redes privadas).
- **Taxa adaptativa**: SF menor entre nós próximos (exige coordenação).
- **Prioridades**: emergência na frente da fila.
- **Limite de tráfego por usuário** contra abuso.

### 13.2 Nó
- Cartão SD com compressão das mensagens guardadas.
- **Relógio** (RTC ou GPS) para que a idade das mensagens sobreviva a
  reinicializações e para registrar a hora de envio.
- **Energia**: deep sleep entre recepções (com wake-on-radio), medição de
  bateria, painel solar.
- **Atualização OTA** do firmware pelo Wi-Fi.
- **Telemetria do nó**: bateria, temperatura, vizinhos e RSSI enviados como
  mensagens para um "usuário monitor".
- **Configuração sem recompilar**: já feita pelo `config.ini`; faltam os
  ajustes pelo BLE ou pelo aplicativo.
- **Mapa de vizinhos** na tela do nó.

### 13.3 Usuário e aplicativos
- App com contatos, histórico, QR code, notificações em segundo plano e envio
  de fotos (IPFS).
- iOS, Windows, macOS e web (trocando `dart:io` pelo pacote `archive` na web).
- **Dicionário de compressão pré-definido** para textos curtos em português
  (melhora muito mensagens pequenas).
- Status de leitura (além de entregue).
- Biblioteca C++ com reconexão automática e fila de envio offline.

### 13.4 Infraestrutura (projetos futuros)
- **Nó de internet**: implementado e testado com Wi-Fi real (seção 8.5).
- **Servidor em Docker**: IPFS e MQTT já estão prontos; falta a retransmissão
  entre regiões e um painel de monitoramento.
- **Gateway LoRaWAN** para integrar sensores comerciais.
- **VLANs e redes privadas**: um nó de fronteira controla o que sai de cada
  rede.
- **Sincronização em ociosidade** por resumo de IDs já está feita; filtros de
  Bloom ficam como melhoria, para resumos maiores.

### 13.5 Qualidade
- **Simulador da rede no PC** (reaproveitando `RedeLoRa`): dezenas de nós
  virtuais, perdas e colisões.
- **Integração contínua** (GitHub Actions): `pio test -e native`,
  `flutter test`, `flutter analyze` a cada push.
- **Testes de campo** com registro de RSSI/SNR e taxa de entrega por distância.
- **Homologação Anatel** se virar produto.

---

## 14. Riscos e pontos de atenção

| Risco | Impacto | Mitigação |
|---|---|---|
| Regulamentação (salto de frequência, potência) não atendida | Uso irregular em campo | Ler o Ato 14.448 e a Res. 680 antes dos testes de campo; potência baixa |
| Congestionamento em redes grandes (flooding) | Perda de mensagens | Flooding gerenciado, TTL menor, limite por usuário |
| Perda de dados ao reiniciar (sem SD) | Mensagens somem | Ligar o cartão SD (código pronto e testado no simulador; módulo ainda não ligado) |
| Texto oficial da Anatel não conferido | Uso fora da regra | Conferir o Ato 14.448 antes de testes de campo; o portal estava fora do ar |
| Senhas e chaves dos servidores de teste ficam no computador | Acesso indevido se o servidor de teste for exposto | `servidor/*/dados` e `.env` estão no `.gitignore`; num servidor público, gerar novas senhas, certificados e token |
| Dependência com licença comercial (flutter_blue_plus) | Custo se virar produto | BLE isolado; alternativa `universal_ble` |
| NimBLE 2.x muda a API | Quebra ao atualizar | Versão fixada em 1.4.3 |
| IDs de 4 B escolhidos à mão podem colidir | Mensagem para a pessoa errada | Nível 1: ID derivado da chave pública |
| Nível 0 não tem privacidade | Qualquer nó lê o conteúdo | Usar nível 0 só em testes; nível 1 por padrão depois |
| Transmitir sem antena | Danifica o rádio | Procedimento de bancada; antena sempre conectada |

---

## 15. Referências

> Links reunidos em 19/10/2026 (nem todos foram abertos um a um; confira antes de citar em trabalhos). Os textos legais podem ter sido revisados;
> consulte sempre a versão oficial.

### 15.1 Bibliotecas e ferramentas
- RadioLib (driver do SX1262) — https://github.com/jgromes/RadioLib · documentação da API: https://jgromes.github.io/RadioLib/
- Heltec ESP32 LoRa v3 (biblioteca não oficial usada) — https://github.com/ropg/Heltec_ESP32_LoRa_v3
- NimBLE-Arduino — https://github.com/h2zero/NimBLE-Arduino · documentação: https://h2zero.github.io/NimBLE-Arduino/
- Arduino-ESP32 (core) — https://github.com/espressif/arduino-esp32 · documentação: https://docs.espressif.com/projects/arduino-esp32/en/latest/
- Driver OLED SSD1306 (ThingPulse) — https://github.com/ThingPulse/esp8266-oled-ssd1306
- PlatformIO — https://docs.platformio.org/
- Unity (testes C) — https://www.throwtheswitch.org/unity
- flutter_blue_plus — https://pub.dev/packages/flutter_blue_plus (ver a licença no repositório)
- universal_ble (alternativa) — https://pub.dev/packages/universal_ble
- cryptography (Dart, nível 1) — https://pub.dev/packages/cryptography
- Monocypher (C, nível 1) — https://monocypher.org/
- miniz (referência de deflate, inclusive a versão na ROM do ESP32) — https://github.com/richgel999/miniz
- Kubo (nó IPFS) — https://github.com/ipfs/kubo · documentação IPFS: https://docs.ipfs.tech/
- Flutter — https://docs.flutter.dev/
- BlueZ (Bluetooth no Linux) — https://www.bluez.org/

### 15.2 Especificações e padrões
- RFC 1951 — DEFLATE Compressed Data Format — https://www.rfc-editor.org/rfc/rfc1951
- Bluetooth Core Specification — https://www.bluetooth.com/specifications/specs/
- LoRa Alliance — especificações técnicas e Regional Parameters (RP002) — https://resources.lora-alliance.org/technical-specifications
- The Things Network — limitações regionais de uso de RF — https://www.thethingsnetwork.org/docs/lorawan/regional-limitations-of-rf-use/

### 15.3 Datasheets e hardware
- Semtech SX1262 (página do produto, datasheet e notas de aplicação, incluindo a fórmula de tempo no ar) — https://www.semtech.com/products/wireless-rf/lora-connect/sx1262
- Espressif ESP32-S3 Datasheet — https://www.espressif.com/sites/default/files/documentation/esp32-s3_datasheet_en.pdf
- Espressif ESP32 Datasheet — https://www.espressif.com/sites/default/files/documentation/esp32_datasheet_en.pdf
- Heltec WiFi LoRa 32 V3 — documentação oficial: https://docs.heltec.org/ · página do produto: https://heltec.org/project/wifi-lora-32-v3/
- Pinagem da Heltec V3 (fonte secundária, conferir com o esquemático oficial) — https://devices.esphome.io/devices/heltec-wifi-lora-32-v3/

### 15.4 Legislação (Brasil)
- **Anatel — Ato nº 14.448, de 4/12/2017**: requisitos técnicos para
  equipamentos de radiocomunicação de radiação restrita (inclui as faixas de
  902–907,5 e 915–928 MHz). Portal de legislação: https://informacoes.anatel.gov.br/legislacao/
  · cópia de referência (não oficial): https://forum.thethingsnetwork.org/forum/uploads/default/original/2X/e/e75d7b1471333df4ddc7f8d4eff114e5a126b59c.pdf
  · em 2021 a Anatel abriu consulta pública para revisar o Anexo I: https://teletime.com.br/26/05/2021/anatel-abre-consulta-para-alterar-requisitos-de-equipamentos-de-radiacao-restrita/
- **Anatel — Resolução nº 680/2017**: regulamento dos equipamentos de radiação
  restrita (base do Ato 14.448) — https://informacoes.anatel.gov.br/legislacao/
- **Anatel — Resolução nº 715/2019**: avaliação da conformidade e homologação
  de produtos (relevante se o nó virar produto) — https://informacoes.anatel.gov.br/legislacao/
- **Lei nº 9.472/1997** (Lei Geral de Telecomunicações) — https://www.planalto.gov.br/ccivil_03/leis/l9472.htm
- **LGPD — Lei nº 13.709/2018** (dados pessoais: IDs, mensagens, servidor IPFS) — https://www.planalto.gov.br/ccivil_03/_ato2015-2018/2018/lei/l13709.htm

### 15.5 Projetos relacionados (inspiração)
- Meshtastic (malha LoRa com flooding gerenciado) — https://meshtastic.org/docs/
- Reticulum (pilha de rede para rádios de baixa banda) — https://reticulum.network/

### 15.6 Documentos internos
- [Especificação do protocolo](especificacao_protocolo.md)
- [Firmware do nó](firmware_no.md)
- [Bibliotecas](bibliotecas.md)
- [Hardware](hardware.md)
- [Testes](testes.md)
- [Plano de ação](plano.md)

---

## 16. Glossário

| Termo | Significado |
|---|---|
| **ACK** | Aviso de que o destinatário recebeu a mensagem (IDI 4) |
| **BLE** | Bluetooth Low Energy |
| **BW** | Largura de banda do canal LoRa (aqui 500 kHz) |
| **CAD** | *Channel Activity Detection*: o rádio verifica se há preâmbulo LoRa no ar |
| **CID** | Identificador de conteúdo do IPFS (o "hash" do arquivo) |
| **CR** | *Coding rate*: redundância para correção de erros (4/5) |
| **CRC** | Código de verificação de integridade; no LoRa, CRC-16 feito pelo rádio |
| **ACL** | Lista de permissões do servidor MQTT: quem pode publicar e ler cada tópico (cada rede) |
| **Código de contato** | Texto `RL1:...` com o ID e a chave pública de uma pessoa ou de um grupo privado; é o que se cola ou se lê do QR |
| **Deflate** | Algoritmo de compressão (o do zip/gzip), RFC 1951 |
| **Eco** | Repetição rápida feita pela origem se nenhum vizinho repassar a mensagem (D-31) |
| **Presença** | Anúncio periódico (IDI 6) de que o nó está no ar; vizinho novo dispara a sincronização |
| **Grupo privado** | Grupo com nome e senha; a chave sai da senha (Argon2id) e nenhum nó a conhece |
| **Nó de internet** | Nó com Wi-Fi que leva as mensagens da rede LoRa a um servidor MQTT, por TLS |
| **Referência de arquivo** | Pacote IDI 3 de 51 a 66 B com o CID do arquivo no IPFS e a semente que permite decifrá-lo |
| **Resumo** | Lista de IDs de mensagens que um nó tem (IDI 7); serve para mandar só o que falta |
| **TLS** | Criptografia do canal entre o nó de internet e o servidor MQTT (certificado e senha) |
| **Receptor** | Serviço que age como destinatário da rede, grava as leituras no Firestore e confirma a entrega |
| **Estação** | ESP32 com sensores que envia leituras pela rede (exemplo `estacao_sensor`) |
| **Firestore** | Banco de documentos do Firebase; as leituras ficam em `estacoes/<ID>/leituras` |
| **Regras de segurança** | Texto que diz quem pode ler e gravar cada documento do Firestore (`site/firestore.rules`) |
| **Conta de serviço** | Identidade de um programa (o receptor) no Firebase; a chave `.json` dela ignora as regras e é segredo |
| **Túnel (Cloudflare)** | Endereço HTTPS público que leva ao servidor local, sem abrir porta no roteador |
| **Flooding** | Cada nó retransmite o que recebe; a mensagem se espalha pela rede |
| **GATT** | Estrutura de serviços e características do BLE |
| **IDI** | Identificador do tipo de pacote (0 a 5) |
| **IPFS** | Sistema de arquivos distribuído endereçado por conteúdo |
| **MTU** | Tamanho máximo de um pacote BLE |
| **NACK** | Pedido de blocos faltantes (IDI 5) |
| **Nó** | Placa Heltec V3 que forma a rede |
| **RSSI / SNR** | Potência do sinal recebido / relação sinal-ruído |
| **SF** | *Spreading factor*: maior = mais alcance e mais lento |
| **Store-and-forward** | Guardar a mensagem e repassar depois |
| **TTL** | Número máximo de saltos de uma mensagem |
| **Vetores de teste** | Pacotes de exemplo com o resultado esperado, usados pelas duas linguagens |
