# Pinagem e hardware

Este documento reúne todas as placas e peças do projeto, para que servem e em que pino cada
coisa está ligada. Os pinos foram tirados do próprio código: `firmware_no/include/pinos.h`,
`firmware_no_esp32/src/pinos.h` e
`arduino/RedeLoRa/examples/estacao_botao_display/estacao_botao_display.ino`. Se um pino mudar
no código, este documento precisa mudar junto.

| Dispositivo | Placa | Quantidade | Papel na rede |
|---|---|---|---|
| Nó de internet | Heltec WiFi LoRa 32 V3 (ESP32-S3 + SX1262) | 2 (RL-E514 e RL-AEA4) | repassa mensagens por LoRa e as publica por MQTT (Wi-Fi) |
| Nó LoRa | placa ESP32 com rádio SX1276 | 2 (RL-1E88 e RL-74B0) | repassa mensagens por LoRa; atende celulares e a estação por BLE |
| Estação de monitoramento | ESP32 DevKit V1 + LDR + botão + display de 7 segmentos | 1 (ID E8) | mede luz, conta cliques e mostra um número; fala com a rede por BLE |

Os datasheets de cada componente estão em [`datasheets/`](datasheets/LEIA-ME.md).

Os SVG de cada diagrama, que podem ser ampliados sem perder qualidade, estão em
[`imagens/pinagem/`](imagens/pinagem/).

---

## 1. Nó de internet: Heltec WiFi LoRa 32 V3

![Heltec WiFi LoRa 32 V3 com cartão SD, bateria e antena](imagens/pinagem/no_internet_heltec.png)

**O que tem na placa.** Um ESP32-S3 (dois núcleos, Wi-Fi e Bluetooth LE), o rádio LoRa
**SX1262** (até 22 dBm, 150–960 MHz), um display **OLED 0,96" 128×64**, carregador de bateria
Li-Po e conversor USB-serial. O rádio, o display e o carregador já vêm ligados por dentro da
placa: só o cartão SD, a bateria e a antena são ligados por fora.

### 1.1 Pinos internos (já ligados na placa, não mexer)

| Função | GPIO | Observação |
|---|---|---|
| SX1262 NSS (CS do SPI) | 8 | barramento HSPI, exclusivo do rádio |
| SX1262 SCK | 9 | |
| SX1262 MOSI | 10 | |
| SX1262 MISO | 11 | |
| SX1262 RESET | 12 | |
| SX1262 BUSY | 13 | o rádio avisa que está ocupado |
| SX1262 DIO1 | 14 | interrupção: pacote recebido ou enviado |
| OLED SDA / SCL | 17 / 18 | I²C |
| OLED RESET | 21 | |
| LED branco da placa | 35 | |
| Vext (liga a alimentação do OLED e periféricos) | 36 | ativo em nível baixo |
| Leitura da bateria (ADC) / habilita a leitura | 1 / 37 | divisor interno 390 kΩ/100 kΩ (×4,9); usado pela carga mostrada no display ([energia.md](energia.md)) |
| Botão PRG | 0 | troca as páginas do display: LOG, STATUS e TABELA |
| Botão RST | — | reinicia a placa |

Quem usa esses pinos é a biblioteca `ropg/Heltec_ESP32_LoRa_v3`, que o firmware do nó carrega.

### 1.2 Cartão micro SD (ligado por fora)

Módulo **Eletrogate H8-003**: só soquete e resistores, **sem regulador nem conversor de nível**.
Alimente com **3,3 V**; 5 V queima o cartão.

| Pino do módulo | Pino da Heltec | Header |
|---|---|---|
| 3V3 | 3V3 | J3 |
| GND | GND | J3 |
| CS | GPIO 4 | J3 |
| CLK (SCK) | GPIO 5 | J3 |
| MOSI | GPIO 6 | J3 |
| MISO | GPIO 7 | J3 |

- **Por que esses pinos.** Ficam juntos no header J3, não são usados pelo rádio (8–14), pelo
  display (17, 18, 21), pelo LED (35), pelo Vext (36), pela bateria (1, 37) nem pelo USB, e
  não são pinos de *boot* (0, 3, 45, 46).
- **Barramento separado.** O cartão usa o **FSPI** e o rádio o **HSPI**. Pôr os dois no mesmo
  barramento faz o rádio sumir (`Radio ERRO -2`), o que aconteceu no primeiro teste.
- **Solde a barra de pinos.** Só encaixada, dá mau contato e o nó diz `Sem cartao SD`.
- Cartão em **FAT32** (até 32 GB). Com cartão, o nó lê o `config.ini` dele e guarda as
  mensagens em `/rede`; sem cartão, usa a memória interna.

### 1.3 Bateria e antena

- **Bateria:** Li-Po 3,7 V, 1000 mAh, com proteção (PCM), no conector branco **SH1.25** ao
  lado do USB. A placa carrega a bateria quando está no USB. **Nunca ligue a bateria nos pinos
  3V3 ou 5V.** Confira a polaridade com o multímetro antes; o passo a passo está em
  [bateria_heltec.md](bateria_heltec.md).
- **Antena:** 915 MHz, no conector U.FL/IPEX da placa. **Nunca transmita sem antena:** a
  potência volta para o rádio e pode queimá-lo.

---

## 2. Nó LoRa: ESP32 + SX1276

![ESP32 com rádio SX1276 (cartão SD previsto no mesmo barramento SPI)](imagens/pinagem/no_esp32_sx1276.png)

**O que tem na placa.** Um ESP32 clássico (ESP32-D0WD, Wi-Fi e Bluetooth LE) e o rádio LoRa
**SX1276** de 915 MHz, já ligados entre si na placa, mais o conversor USB-serial (CH9102 ou
CP2102). Não tem display: o log sai pela serial (115200 baud). O SX1276 usa a saída
**PA_BOOST**, que vai até **20 dBm** (o firmware aceita 2 a 17 dBm, ou 20 dBm).

| Função | GPIO | Observação |
|---|---|---|
| SX1276 SCK | 5 | barramento VSPI com pinos remapeados |
| SX1276 MISO | 19 | |
| SX1276 MOSI | 27 | |
| SX1276 NSS (CS) | 18 | |
| SX1276 RESET | 14 | |
| SX1276 DIO0 | 26 | interrupção: pacote recebido ou enviado |
| Cartão SD CS (opcional) | 13 | divide SCK 5, MISO 19 e MOSI 27 com o rádio; só o CS é dele |
| Botão BOOT | 0 | um clique mostra STATUS e TABELA na serial |

- **Por que o cartão divide o barramento.** O SX1276 aceita dividir o SPI (cada um tem seu CS);
  o GPIO 13 está livre e não é pino de *boot*.
- **Sem cartão** (situação atual: o cartão não respondeu nos testes), o nó guarda o
  `config.ini` na memória interna (LittleFS) e as mensagens na RAM. Funciona normalmente.
- **Antena** de 915 MHz sempre ligada antes de energizar.
- Abrir a porta serial reinicia a placa (o conversor puxa o EN), então os celulares ligados
  por BLE caem e reconectam.

---

## 3. Estação de monitoramento: ESP32 DevKit V1

![Estação: ESP32, LDR, botão e display de 7 segmentos](imagens/pinagem/estacao.png)

**O que tem.** Um **ESP32 DevKit V1** (ESP32-D0WD, Bluetooth LE, ADC de 12 bits), alimentado
pelo USB. A estação não tem rádio LoRa: ela fala por **BLE** com o nó mais próximo da rede, que
leva as leituras até a internet.

| Peça | Pino do ESP32 | Como ligar |
|---|---|---|
| Botão (*push button*) | GPIO 23 | um terminal no GPIO 23, o outro no GND; *pull-up* interno ligado no código |
| LDR (sensor de luz) | GPIO 34 | 3V3 → LDR → **GPIO 34** → resistor de 10 kΩ → GND |
| Display, segmento a | GPIO 13 | |
| Display, segmento b | GPIO 14 | |
| Display, segmento c | GPIO 27 | |
| Display, segmento d | GPIO 26 | |
| Display, segmento e | GPIO 25 | |
| Display, segmento f | GPIO 33 | |
| Display, segmento g | GPIO 32 | |
| Display, comum (catodo) | GND | por um resistor de 150 Ω |
| LED da placa | GPIO 2 | comando `led on` / `led off` |

### 3.1 Explicação de cada peça

- **Botão.** Com o *pull-up* interno, o pino fica em nível alto e vai a zero quando o botão é
  apertado. O firmware filtra o repique (*debounce*), soma 1 no contador `cont` e manda uma
  leitura (no máximo uma a cada 2 s; cliques rápidos entram na mesma mensagem).
- **LDR.** É um resistor que diminui com a luz. Com o resistor de 10 kΩ, forma um divisor de
  tensão: quanto mais luz, maior a tensão no GPIO 34. O firmware tira a média de 16 leituras
  (`analogReadMilliVolts`, atenuação de 11 dB, faixa até ~3,1 V) e converte para 0–100 %. Uma
  mudança de 10 pontos manda uma leitura nova. O **GPIO 34 é do ADC1**: o ADC2 do ESP32 não
  funciona com o rádio Bluetooth/Wi-Fi ligado. O GPIO 34 também é só de entrada, o que basta
  para um sensor. Nos testes: 14–20 % na luz da sala, 83 % com a lanterna do celular e 4 % com
  o sensor tampado.
- **Display de 7 segmentos (1 dígito, catodo comum).** Cada segmento é um LED; o pino em
  nível alto acende o segmento. O resistor de 150 Ω no comum limita a corrente. Ele mostra o
  número mandado pelo comando `display <0-9>` do site ou do app, e o número fica salvo na
  flash (volta depois de um reinício).
- **Pinos evitados.** 0, 2, 12 e 15 (de *boot*; o 2 só aciona o LED), 6–11 (memória flash), 1
  e 3 (serial USB) e 34–39 como saída (só entrada).

---

## 4. Rádio: o que todos os nós precisam ter igual

| Parâmetro | Valor na entrega | Observação |
|---|---|---|
| Frequência | 917,0 MHz | canal inteiro dentro de 915–928 MHz |
| Largura de banda | 125 kHz | padrão do firmware: 500 kHz (ver [regulamentacao.md](regulamentacao.md)) |
| SF / CR | 10 / 4/5 | |
| Potência | 22 dBm (SX1262) e 20 dBm (SX1276) | máximo de cada chip |
| Sync word | 0x12 | rede privada |

O SX1262 e o SX1276 são de gerações diferentes, mas com os mesmos parâmetros se entendem: isso
foi testado com as quatro placas. Os valores mudam pela serial, sem recompilar
(`config+ [radio]`, depois `config+ sf=10` etc. e `reiniciar`); ver
[configuracao.md](configuracao.md).

## 5. Cuidados gerais

1. **Antena ligada** antes de energizar qualquer nó.
2. **Cartão SD só em 3,3 V.**
3. **Bateria só no conector SH1.25**, com a polaridade conferida.
4. Lógica do ESP32 em **3,3 V**: nenhum pino aceita 5 V.
5. Fios curtos (até ~10 cm) no SPI do cartão; se falhar, baixe `SD_FREQUENCIA_HZ` no `pinos.h`.
