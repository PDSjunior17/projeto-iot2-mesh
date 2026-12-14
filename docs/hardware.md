# Hardware

**Pinagem completa de todas as placas (nós, estação, cartão SD, bateria), com diagramas e explicação de cada peça: [pinagem.md](pinagem.md).**

## Placas

| Papel | Placa | Chip | Observação |
|---|---|---|---|
| Nó | Heltec WiFi LoRa 32 V3 | ESP32-S3 + SX1262 + OLED 128×64 | 2 unidades |
| Usuário (teste) | ESP32 DevKit | ESP32 (D0WD) | qualquer ESP32 com BLE |

Na bancada atual as portas foram: `/dev/ttyUSB0` e `/dev/ttyUSB1` = nós,
`/dev/ttyUSB2` = usuário. **A numeração muda conforme a ordem em que os cabos
são ligados**; confira com `pio device list`.

## Rádio

Padrões do firmware (mudam no [`config.ini`](configuracao.md), seção `[radio]`):

| Parâmetro | Valor | Motivo |
|---|---|---|
| Frequência | 917,0 MHz | canal inteiro dentro de 915–928 MHz |
| SF / BW / CR | 10 / 500 kHz / 4/5 | 500 kHz dispensa o salto de frequência ([regulamentação](regulamentacao.md)); pacote de 128 B ≈ 310 ms no ar |
| Potência | 2 dBm | bancada; até 22 dBm em campo, **sempre com antena** |
| Sync word | 0x12 | rede privada (LoRaWAN usa 0x34) |
| CRC | ligado (CRC-16 do LoRa) | pacote corrompido é descartado pelo rádio |

Tempo no ar por tamanho de pacote (ms), pela fórmula do LoRa:

| SF/BW | 64 B | 128 B | 200 B | 255 B |
|---|---|---|---|---|
| SF7/125 | 118 | 215 | 318 | 400 |
| SF9/250 (padrão antigo, medido) | 195 | 338 | 502 | 625 |
| **SF10/500** | 175 | **308** | 461 | 574 |

## Cartão SD

Módulo: **Mini Módulo Cartão Micro SD (Eletrogate H8-003)** — só os resistores
e o soquete, **sem regulador nem conversor de nível: alimentar com 3,3 V**
(5 V queima o cartão). A Heltec V3 trabalha em 3,3 V, então liga direto.

| Pino do módulo | GPIO da Heltec V3 | Header |
|---|---|---|
| 3V3 | 3V3 | J3 |
| GND | GND | J3 |
| CS | 4 | J3 |
| CLK (SCK) | 5 | J3 |
| MOSI | 6 | J3 |
| MISO | 7 | J3 |

Por que esses pinos: ficam juntos no header J3, não são usados pelo rádio
(8–14), display (17, 18, 21), LED (35), Vext (36), bateria (1, 37) ou USB, e
não são pinos de boot (0, 3, 45, 46). **Confira na serigrafia antes de soldar.**
**Solde a barra de pinos no módulo:** só encaixada nos furos ela dá contato
intermitente — o multímetro mede 3,3 V (a ponta de prova pressiona o pino) e
mesmo assim o nó diz `Sem cartao SD`. Foi o que aconteceu na primeira
montagem (2026-11-16). O cartão deve entrar até travar no soquete.
Fios curtos (até ~10 cm); se o cartão falhar, baixe `SD_FREQUENCIA_HZ` em
`firmware_no/include/pinos.h`.

O cartão usa um barramento SPI só dele (**FSPI**). O rádio fica no **HSPI**:
com a definição de placa do PlatformIO, a biblioteca da Heltec escolhe o HSPI
para o SX1262, e pôr o cartão no mesmo barramento faz o rádio sumir
(`Radio ERRO -2`) — foi o que aconteceu no primeiro teste nas placas.

Não há nada a ativar no código: o nó detecta o cartão ao ligar (`Cartao SD
<tamanho>MB` ou `Sem cartao SD` no log). Com cartão ele lê o
[`config.ini`](configuracao.md) e guarda as mensagens em `/rede`. Cartão em
**FAT32** (até 32 GB). Com cartão, o `config.ini` do cartão vale e o da memória interna
(`config+`) é ignorado. Em 2026-11-18 as duas placas (AEA4 e E514) estavam com cartão. Preparação: `cartao_sd/LEIA-ME.txt`.

## Bluetooth do computador (para o app Flutter no Linux)

BlueZ instalado e funcionando (testes com BLE real em `docs/testes.md`).
