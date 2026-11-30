# As tecnologias e como foram usadas

Para cada tecnologia: o que é, por que foi escolhida e **onde está implementada** no repositório.

## O rádio LoRa (SX1262)

**O que é.** *LoRa* é uma modulação de espalhamento espectral: o sinal é espalhado numa faixa larga, o que o torna capaz de ser recebido com muito ruído, a quilômetros, com pouca energia. Em compensação, a taxa é baixa. O chip **SX1262** da Semtech implementa o LoRa em hardware.

**Parâmetros usados** (mudam no `config.ini`; todos os nós da mesma rede precisam dos mesmos):

| Parâmetro | Valor | Motivo |
|---|---|---|
| Frequência | 917 MHz | canal inteiro dentro da faixa de 915–928 MHz |
| Fator de espalhamento (SF) / banda (BW) / código (CR) | SF10 / 500 kHz / 4/5 | BW de 500 kHz dispensa o salto de frequência exigido pela regulamentação; um pacote de 128 bytes leva cerca de 0,31 s no ar |
| Potência | 2 dBm na bancada; até 22 dBm em campo | sempre com antena |
| Sync word | 0x12 | rede privada (as redes LoRaWAN usam 0x34) |
| CRC | ligado | pacote corrompido é descartado pelo rádio |

**Como foi implementado.** `firmware_no/src/radio_lora.cpp` configura o rádio, recebe por interrupção e transmite só depois de checar o canal: mede o RSSI instantâneo (precisa estar abaixo de −100 dBm) e faz o **CAD** (*Channel Activity Detection*). Se o rádio deixa de responder, o código o reinicia sozinho. A biblioteca usada é a da Heltec para a placa V3 (`ropg/Heltec_ESP32_LoRa_v3`, que usa RadioLib).

## O microcontrolador ESP32-S3 e a placa Heltec WiFi LoRa 32 V3

**O que é.** O **ESP32-S3** é um microcontrolador com dois núcleos, Wi-Fi e Bluetooth LE. A **Heltec V3** junta o ESP32-S3, o rádio SX1262, uma tela OLED de 128×64, um botão (PRG) e a entrada de bateria numa placa só.

**Como foi usado.** Cada nó é uma Heltec V3. O botão PRG alterna as páginas do display (log, estado e tabela de mensagens). Um módulo de **cartão microSD** (Eletrogate H8-003, 3,3 V) liga-se aos pinos 4 (CS), 5 (SCK), 6 (MOSI) e 7 (MISO), num barramento SPI separado do rádio. Sem o cartão, o nó usa a memória interna (LittleFS) para a configuração. A estação de sensores usa um ESP32 DevKit comum, que só precisa de Bluetooth.

## C++, Arduino e PlatformIO

**O que é.** O firmware é escrito em C++ com a estrutura *Arduino*, compilado e gravado pelo **PlatformIO** (`pio run -t upload`).

**Como foi organizado.** A lógica do nó não depende do hardware: fica em `firmware_no/lib/nucleo` e conversa com o resto por quatro interfaces (`IRadio`, `IBle`, `IRegistro`, `IPonte`). Por isso o **mesmo código** roda na placa e num **simulador no PC** (`lib/simulador`), que cria redes inteiras de nós virtuais para testar situações como perda de pacotes e nós que se afastam. Os testes do protocolo rodam no computador com `pio test -e native`.

| Arquivo | Responsabilidade |
|---|---|
| `lib/nucleo/no.*` | a lógica do nó: alagamento, remontagem, NACK, ACK, presença, sincronização, reenvios, expiração |
| `lib/nucleo/tabela.*` | tabela de mensagens (estado, blocos, tempos) com limite de memória (96 mensagens e 48 kB por padrão) |
| `lib/nucleo/persistencia.*` | grava cada mensagem no cartão SD, com soma de verificação (FNV-1a) |
| `lib/nucleo/configuracao.*` | lê o `config.ini` |
| `src/servidor_ble.*` | servidor GATT |
| `src/ponte_mqtt.*` | ponte de internet |
| `src/painel.*` | logs e display |

## FreeRTOS

**O que é.** Um sistema operacional de tempo real, incluído no ESP32. Permite várias *tarefas* concorrentes e *filas* para passar dados entre elas.

**Como foi usado.** Os eventos do Bluetooth chegam em outra tarefa; o servidor BLE os coloca numa **fila do FreeRTOS**, e o laço principal os consome, para a lógica do nó nunca ser executada de duas tarefas ao mesmo tempo. O Wi-Fi e o MQTT do nó de internet rodam numa tarefa própria, de modo que conectar (que pode demorar) não impede o nó de ouvir o rádio.

## Bluetooth Low Energy (BLE) e GATT

**O que é.** O BLE é um Bluetooth de baixo consumo. Um aparelho publica um **serviço GATT** com *características* que o outro lê, escreve ou assina para receber notificações.

**Como foi usado.** O nó é o servidor; o celular, o cliente. O serviço tem o UUID `6e4c0001-7b3a-4c8e-9f2a-1a2b3c4d5e6f`, e o nó se anuncia como `RL-XXXX` (os 2 últimos bytes do MAC). Há três características:

| Característica | Propriedade | Conteúdo |
|---|---|---|
| Entrada | escrita | um pacote do celular para o nó |
| Saída | notificação | um pacote do nó para o celular |
| Controle | escrita e notificação | comandos `REGISTRAR` e `CONFIRMAR`; eventos `REGISTRADO`, `ACEITA`, `ENTREGUE` e `ERRO` |

O nó usa a biblioteca **NimBLE** (`servidor_ble.cpp`). No celular, a conexão usa **flutter_blue_plus** (`flutter/rede_lora/lib/src/cliente_ble.dart`). O MTU mínimo é 131 bytes, para que um pacote LoRa caiba numa escrita. Se as notificações travam, o nó derruba a conexão e o app reconecta.

## Compressão deflate

**O que é.** Algoritmo de compressão sem perdas (RFC 1951), o mesmo do ZIP e do PNG.

**Como foi usado.** O texto é comprimido antes de cifrar, porque dado cifrado não comprime. Se não ficar menor, segue cru; o bit "comprimido" do byte de controle avisa o receptor. No ESP32, `compressao.cpp` usa o miniz da ROM do chip; no Dart, `ZLibCodec(raw: true)` de `dart:io`. Os dois produzem o formato *deflate cru*, sem cabeçalho zlib, e são testados com os mesmos vetores.

## Criptografia

**Primitivas e onde estão**

| Função | Algoritmo | C++ | Dart |
|---|---|---|---|
| Acordo de chaves | **X25519** (curva elíptica) | Monocypher 4.0.2 (`monocypher.c`) | pacote `cryptography` |
| Resumo (hash) | **BLAKE2b** | Monocypher | `cryptography` |
| Cifra autenticada | **XChaCha20-Poly1305** | Monocypher | `cryptography` |
| Chave a partir de senha | **Argon2id** (32 kB, 4 passadas) | Monocypher | `cryptography` |
| Assinatura | **Ed25519** | — | `cryptography` (moderação) |

**Como foi implementado.** Veja o caso F do capítulo 2. A garantia de que as duas linguagens estão certas é um **arquivo de vetores de teste gerado com uma terceira implementação independente** (libsodium, via PyNaCl, `tools/gerar_vetores_cripto.py`): C++ e Dart precisam produzir exatamente os mesmos bytes, inclusive a chave do Argon2id. Os testes também verificam que nada abre com destinatário, remetente, cabeçalho ou senha errados.

**Para arquivos**, cada um tem sua chave: `BLAKE2b-256("RedeLoRa-arquivo" ‖ semente)`, com a semente de 16 bytes sorteada por arquivo.

**Para a moderação**, o Ed25519 assina `rede-lora-mod1|tipo|alvo|número`. A chave pública está em `lib/feed/moderacao.dart`; a privada fica num arquivo fora do repositório.

## MQTT e TLS

**O que é.** O **MQTT** é um protocolo de mensagens do tipo publicação e assinatura: quem publica num *tópico* o entrega a quem o assinou, por meio de um servidor (*broker*). O **TLS** cifra a conexão e permite conferir quem é o servidor por meio de um certificado.

**Como foi usado.** Duas funções:

1. **Ligar nós de internet.** Tópico `redelora/<rede>/p`, conteúdo `id_do_no(4 bytes) + pacote`. O ID do nó serve para ele ignorar o que ele mesmo publicou. A conexão é TLS (porta 8883), com certificado conferido e usuário e senha. O servidor é o **EMQX Cloud Serverless** (plano gratuito), já que a AWS foi descartada. Há também uma alternativa própria em **Mosquitto** (`servidor/mqtt/`, com certificados e listas de acesso por rede, testada com 7 de 7 verificações). No firmware, `ponte_mqtt.cpp` usa a biblioteca PubSubClient.
2. **Descoberta do servidor de arquivos.** O tópico `redelora/<rede>/arquivos` tem a mensagem retida com o endereço atual. Os aplicativos usam o pacote `mqtt_client`.

**Segurança.** Quem está na internet não lê os pacotes (TLS), um servidor falso é recusado (certificado), estranhos não entram (usuário e senha). O dono do servidor MQTT ainda vê os pacotes; só a criptografia ponta a ponta o impede de ler as mensagens.

## Docker

**O que é.** Programas empacotados em *contêineres*, isolados, que rodam em qualquer máquina com Docker e reiniciam sozinhos.

**Como foi usado.** Cada serviço do servidor é um contêiner definido por um `docker-compose.yml`: o servidor de arquivos (`servidor/ipfs`: kubo e a API), o túnel da Cloudflare, o anunciador (`servidor/anunciador`) e o receptor (`servidor/receptor`). Todos com reinício automático.

## IPFS (kubo) e a API de arquivos

**O que é.** O **IPFS** é um sistema de arquivos endereçado pelo conteúdo: o identificador (CID) de um arquivo é o seu hash. **kubo** é a implementação de referência.

**Como foi usado.** O kubo guarda os arquivos (já cifrados), e uma API pequena em Python na frente (`servidor/ipfs/api/servidor.py`, só biblioteca padrão) oferece:

| Rota | Função |
|---|---|
| `POST /arquivos` | recebe os bytes, exige o token, fixa no IPFS e responde com o identificador |
| `GET /arquivos/<id>` | devolve os bytes, sem token, só de arquivos enviados por esta API |
| `GET /saude` | `{"ok": true}` |

O limite é de 200 MB por arquivo; o envio é gravado em disco e repassado ao IPFS em blocos de 1 MiB, sem carregar tudo na memória. Arquivos com mais de 30 dias são despinados e coletados. O identificador, o **multihash**, é `0x12 0x20` mais o SHA-256, e cabe no aviso de arquivo do rádio.

## Túnel da Cloudflare

**O que é.** Um serviço que publica um servidor local na internet com HTTPS, sem abrir porta no roteador.

**Como foi usado.** O contêiner `tunel-rede-lora` executa `cloudflared tunnel --url http://localhost:8090`. É grátis, mas **o endereço muda a cada recriação** e o túnel pode perder o registro; por isso existe o anunciador. É uma solução de demonstração: um servidor com IP fixo (por exemplo, na AWS) eliminaria a necessidade.

## Dart e Flutter

**O que é.** O **Dart** é a linguagem e o **Flutter**, o conjunto de ferramentas para interfaces; um só código roda no Android e no Linux.

**Como foi usado.** Três programas compartilham código em Dart: o aplicativo, o receptor e o anunciador. A biblioteca `rede_lora` (protocolo, fragmentação, compressão, criptografia, BLE) é reaproveitada pelo app e pelo receptor. Pacotes principais do aplicativo:

| Pacote | Para quê |
|---|---|
| `flutter_blue_plus` | Bluetooth LE |
| `cryptography` | X25519, BLAKE2b, XChaCha20-Poly1305, Argon2id, Ed25519 |
| `mqtt_client` | descoberta do servidor |
| `connectivity_plus` | saber se há Wi-Fi ou dados móveis |
| `flutter_image_compress`, `video_compress` | reduzir fotos e vídeos |
| `file_picker` | escolher arquivos (e a chave do moderador) |
| `video_player` | tocar vídeos |
| `mobile_scanner`, `qr_flutter` | ler e mostrar o QR code do contato |
| `path_provider` | pasta de dados |

**Padrão de projeto.** Cada parte é um `ChangeNotifier` (o serviço) que as telas observam. Tudo que toca o mundo externo (rede BLE, internet, compressor, servidor, descoberta) está atrás de uma **interface**, e os testes trocam cada uma por uma versão falsa. São 76 testes automatizados.

## Firebase: Firestore, Hosting e login

**O que é.** O **Firestore** é um banco de documentos na nuvem; o **Hosting** publica o site; o **Authentication** cuida do login.

**Como foi usado.** O receptor grava as leituras por **REST** com uma chave de serviço (`servidor/receptor/lib/firestore.dart`). O site, em `rede-lora.web.app`, lê com o SDK do Firebase. As **regras** do banco só permitem leitura a quem está na lista de administradores. A chave de serviço fica fora do repositório.

## O site (HTML, JavaScript)

O painel (`site/public/`) é JavaScript puro, em módulos, sem framework. `dados.js` carrega o SDK do Firebase e escuta o Firestore em tempo real; `grafico.js` desenha **gráficos de linha em SVG sem biblioteca**, com mira vertical e navegação por teclado; `app.js` cuida do login e das telas. Foi publicado com o Firebase Hosting.

## Cartão SD e LittleFS

Com cartão, cada mensagem do nó é um arquivo `/rede/<id>.msg`, regravado a cada mudança de estado e relido ao ligar. A escrita vai para um `.tmp` e depois é renomeada, então desligar no meio não corrompe a versão anterior; uma soma FNV-1a no fim detecta arquivos cortados. Como a placa não tem relógio, o arquivo guarda a **idade** da mensagem, e a contagem das 72 horas continua de onde parou. Sem cartão, reiniciar o nó apaga as mensagens guardadas, e o `config.ini` vem da memória interna (**LittleFS**).

## Relógio lógico híbrido

Técnica de sistemas distribuídos usada no feed para ordenar posts sem depender do relógio dos celulares (veja o capítulo 3). É o que mantém todos os aparelhos com a mesma ordem.

## Testes

| Nível | Como |
|---|---|
| Protocolo | vetores de teste gerados em Python e conferidos em C++ e Dart |
| Lógica do nó | simulador de rede no PC (`pio test -e native`) |
| Hardware | roteiro `teste_ble.dart`, com BLE real: 16 de 16 pela internet com dois nós isolados no rádio |
| Servidores | `servidor/ipfs/testar.sh` (12 de 12), `servidor/mqtt/testar.sh` (7 de 7) |
| Aplicativo | 76 testes: serviço, interface e moderação |
