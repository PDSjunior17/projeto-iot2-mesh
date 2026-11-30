# Plataforma: ESP32, Heltec V3 e ferramentas

Este capítulo apresenta o hardware e as ferramentas de desenvolvimento usadas no firmware: o que é um microcontrolador, como os periféricos conversam (SPI, I²C, UART), o que é o FreeRTOS e como o PlatformIO organiza um projeto.

## Microcontrolador, ESP32 e ESP32-S3

Um **microcontrolador** é um computador completo num chip: processador, memória e periféricos (pinos, rádio, conversores). O **ESP32** da Espressif tem dois núcleos de 32 bits, Wi-Fi e Bluetooth. O **ESP32-S3**, usado na Heltec V3, é uma versão mais nova com Wi-Fi e **Bluetooth 5 (LE)** e USB nativo.

Duas ideias importam para quem programa:

- **Memória pequena.** São centenas de kB de RAM, divididos entre o seu programa, as pilhas do Wi-Fi e do Bluetooth e os buffers. Por isso o projeto limita a tabela de mensagens (96 mensagens e 48 kB por padrão) e escreveu um compressor próprio de ~33 kB em vez de usar o da ROM, que precisaria de ~165 kB.
- **A RAM some ao reiniciar.** Por isso as mensagens guardadas só sobrevivem a um reinício se forem gravadas em memória permanente (cartão SD).

## A placa Heltec WiFi LoRa 32 V3

| Bloco | Componente | Observação |
|---|---|---|
| CPU, Wi-Fi, BLE | ESP32-S3 | o programa roda aqui |
| Rádio | **SX1262** (Semtech) | LoRa em 150 a 960 MHz; liga ao ESP32 por SPI |
| Display | OLED 128×64 | I²C; mostra o log e o status |
| USB | ponte serial (CP2102) | gravação do firmware e logs; aparece como `/dev/ttyUSB0` |
| Botão **PRG** | GPIO 0 | no projeto alterna as páginas do display |
| LED | GPIO 35 | |
| Bateria | conector LiPo, divisor de tensão nos GPIO 1 e 37 | leitura da bateria (planejada) |

Pinos usados pelo projeto: rádio nos GPIO 8 a 14 (barramento HSPI), display nos 17, 18 e 21, e o **cartão SD** nos GPIO 4 (CS), 5 (SCK), 6 (MOSI) e 7 (MISO), num barramento SPI só dele (FSPI). Esses pinos ficam juntos no header J3, não são usados pelo rádio nem pelo display e não são pinos de inicialização (0, 3, 45, 46).

!!! perigo "Perigo: tensão e antena"
    Os pinos do ESP32-S3 trabalham em **3,3 V**. O módulo de cartão SD do projeto (Eletrogate H8-003) não tem regulador nem conversor de nível: **5 V queima o cartão**. E o rádio nunca deve transmitir sem antena em potência alta; o padrão do projeto é 2 dBm e acima de 10 dBm é sempre com antena.

### Revisões V3.1 e V3.2

A Heltec V3 teve revisões. O projeto roda nas duas; a polaridade do pino que habilita a leitura da bateria (GPIO 37) e o fator do divisor podem mudar de uma revisão para outra. Antes de calibrar a bateria, confirme no esquemático da sua placa ou com um multímetro.

## Como os chips conversam

| Barramento | Fios | Usado para |
|---|---|---|
| **UART** (serial) | TX, RX | USB↔computador (logs, comandos, gravação) |
| **SPI** | SCK, MOSI, MISO e um CS por dispositivo | rádio SX1262 e cartão SD |
| **I²C** | SDA, SCL | display OLED |

No **SPI**, um dispositivo (o ESP32) é o mestre: ele gera o relógio (SCK) e escolhe com quem fala puxando o pino CS do periférico para baixo. MOSI leva dados do mestre ao periférico e MISO, o contrário. O cartão SD usa o SPI com um protocolo próprio de comandos (CMD0 reinicia, CMD8 verifica a tensão etc.).

!!! dica "Dica: rádio e cartão não dividem o barramento"
    No primeiro teste com o cartão, ligá-lo no mesmo barramento do rádio fez o rádio sumir (`Radio ERRO -2`). O ESP32-S3 tem barramentos SPI independentes; o projeto põe o rádio no HSPI e o cartão no FSPI, com pinos diferentes.

## FreeRTOS: várias tarefas num chip

O ESP32 roda o **FreeRTOS**, um sistema operacional de tempo real: o programa pode ter várias **tarefas** (como processos leves) que o sistema alterna. Elas se comunicam por **filas** (`xQueueSend`, `xQueueReceive`), que são seguras entre tarefas.

No firmware do nó isso aparece em dois lugares:

- **Callbacks do Bluetooth** (NimBLE) rodam em outra tarefa; por isso viram eventos numa fila, tratados no `loop()`. Mexer na tabela de mensagens direto do callback causaria corrida de dados.
- **A ponte de internet** (Wi-Fi + MQTT/TLS) roda numa tarefa própria, fixada no núcleo 0, com pilha de 12 kB (o TLS exige), e conversa com o resto por duas filas de 24 itens (entrada e saída). Assim o nó continua ouvindo o rádio enquanto conecta.

## Arduino, PlatformIO e a organização de um projeto

O **framework Arduino** dá ao ESP32 funções simples (`digitalWrite`, `Serial.println`, `setup()` e `loop()`). O **PlatformIO** (`pio`) é a ferramenta de compilação: baixa a plataforma e as bibliotecas, compila, grava e abre o monitor serial. A configuração fica em `platformio.ini`. O do nó:

```ini
[env:no_lora]
platform = espressif32@7.0.1          ; versão fixa da plataforma
board = heltec_wifi_lora_32_V3
framework = arduino
monitor_speed = 115200
board_build.filesystem = littlefs     ; memória interna como sistema de arquivos
build_flags = -DCORE_DEBUG_LEVEL=0 -std=gnu++17
lib_deps =
  RedeLoRa                            ; biblioteca do projeto (lib_extra_dirs = ../arduino)
  ropg/Heltec_ESP32_LoRa_v3@0.9.2     ; rádio (RadioLib), display, botão
  h2zero/NimBLE-Arduino@1.4.3         ; Bluetooth LE
  knolleary/PubSubClient@2.8          ; cliente MQTT

[env:native]                          ; testes no PC, sem placa
platform = native
```

Os ambientes (`env`) são "alvos" de compilação: `no_lora` gera o firmware da placa e `native` compila os testes para o PC. Comandos que você usará sempre:

```bash
pio run -e no_lora -t upload --upload-port /dev/ttyUSB0    # compila e grava
pio device monitor -p /dev/ttyUSB0                          # logs
pio test -e native                                          # testes no PC
pio run -e no_lora -t uploadfs --upload-port /dev/ttyUSB0   # grava a pasta data/ na memória interna
```

!!! aviso "Aviso: a porta serial reinicia a placa"
    Abrir a porta serial mexe nos sinais DTR e RTS, que reiniciam o ESP32. Isso apaga a tabela de mensagens que está na RAM. Em testes, abra o monitor **antes** e não o feche.

### Sistemas de arquivos: SD, LittleFS e a configuração

- **Cartão SD** (FAT32, até 32 GB): guarda as mensagens (uma por arquivo, em `/rede`) e o `config.ini`.
- **LittleFS**: uma partição da própria memória flash da placa, usada quando não há cartão (o `config.ini` e o certificado `ca.pem` do nó de internet). A pasta `firmware_no/data/` é gravada nela com `uploadfs`.

## Bibliotecas externas do firmware

| Biblioteca | Para quê | Observação |
|---|---|---|
| Heltec_ESP32_LoRa_v3 | inicializa rádio, display, botão | traz o **RadioLib**; define `radio`, `display` e `button` no próprio header, então só pode ser incluída em `main.cpp` |
| NimBLE-Arduino 1.4.3 | servidor GATT (BLE) | usa menos RAM que o BLE padrão e aceita várias conexões |
| PubSubClient 2.8 | cliente MQTT | só publica com QoS 0 |
| Monocypher 4.0.2 | criptografia | código do projeto (`arduino/RedeLoRa/src`), domínio público |

!!! dica "Dica: a ordem dos includes importa"
    `#include <Arduino.h>` precisa vir **antes** de `heltec_unofficial.h`; senão as macros de pinos da biblioteca conflitam com a definição da placa (erro de compilação que já aconteceu).

!!! exercicio "Exercício 2.1"
    Por que a leitura do cartão SD e o rádio usam barramentos SPI diferentes neste projeto? O que aconteceu quando dividiram o mesmo?

!!! exercicio "Exercício 2.2"
    O callback do Bluetooth recebe um pacote do celular. Por que ele não deve alterar a tabela de mensagens diretamente? Como o projeto resolve?

!!! exercicio "Exercício 2.3"
    Quais as diferenças entre gravar o `config.ini` no cartão SD e na memória LittleFS? Em que situação cada um é a escolha certa?
