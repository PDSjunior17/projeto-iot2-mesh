# Nó ESP32 + SX1276 (`firmware_no_esp32/`)

É o mesmo nó da rede que roda na Heltec, numa placa mais simples: um **ESP32 DevKit comum com um módulo de rádio SX1276**, sem display. O grupo já tinha duas dessas placas e elas viraram nós da malha sem nenhuma compra.

## O que é igual e o que muda

O firmware **não copia** o código da Heltec: compila os mesmos arquivos.

| Parte | De onde vem |
|---|---|
| Lógica do nó: protocolo, tabela de mensagens, retransmissão, ACK/NACK, presença, grupos | `firmware_no/lib/nucleo` (biblioteca `nucleo`), igual |
| Bluetooth (servidor GATT) | `firmware_no/src/servidor_ble.cpp`, incluído por `compartilhado_ble.cpp` |
| Nó de internet (ponte MQTT) | `firmware_no/src/ponte_mqtt.cpp`, incluído por `compartilhado_mqtt.cpp` |
| Arquivos (cartão SD e memória interna), `config.ini` | `firmware_no/src/arquivos_fs.cpp`, incluído por `compartilhado.cpp` |
| **Rádio** | `src/radio_sx1276.*`, próprio (o chip é outro) |
| **Pinos** | `src/pinos.h`, próprio |
| **`main.cpp`** | próprio: sem OLED, os logs e as telas de status vão para a serial |

Uma correção no protocolo ou no BLE vale para as duas placas na próxima compilação. O `config.ini` tem as mesmas chaves ([configuracao.md](configuracao.md)), e os dois tipos de nó conversam entre si na mesma rede.

## Ligações

| Sinal | GPIO | Observação |
|---|---|---|
| SX1276 SCK / MISO / MOSI | 5 / 19 / 27 | barramento VSPI com pinos remapeados |
| SX1276 NSS (CS) | 18 | |
| SX1276 RST | 14 | |
| SX1276 DIO0 | 26 | interrupção de RxDone, TxDone e CadDone |
| Cartão SD CS | 13 | divide SCK, MISO e MOSI com o rádio; opcional |
| Botão BOOT | 0 | um clique mostra STATUS e TABELA na serial |

Diagrama e foto em [pinagem.md](pinagem.md).

## Diferenças do rádio SX1276 em relação ao SX1262

`radio_sx1276.cpp` implementa a mesma interface (`IRadio`) do rádio da Heltec. As diferenças tratadas:

- **Interrupção pelo DIO0**, não pelo DIO1. A placa não liga o DIO1, então o resultado da escuta do canal (CAD) é lido no registrador.
- **Potência:** o SX1276 usa o PA_BOOST, de 2 a 17 dBm ou 20 dBm. Um `potencia_dbm` acima de 17 (o `config.ini` da Heltec aceita até 22) é limitado a 17, e 20 é aceito como está. A proteção de sobrecorrente sobe para 140 mA, porque a padrão (100 mA) corta a transmissão em 17/20 dBm.
- **Palavra de sincronia:** com a mesma frequência, largura de banda, SF, CR e palavra `0x12`, o SX1276 conversa com o SX1262 (o RadioLib converte `0x12` para o `0x1424` do SX126x).

## Partição da memória

BLE, Wi-Fi e TLS não cabem nos 1,25 MB de aplicação da tabela padrão do ESP32 (flash de 4 MB). O `platformio.ini` usa `board_build.partitions = min_spiffs.csv`, que dá mais espaço ao programa e menos à memória de arquivos (LittleFS), suficiente para o `config.ini` e o certificado.

## Gravar e usar

```bash
cd firmware_no_esp32
pio run -e no_esp32 -t upload --upload-port /dev/ttyUSB0
pio device monitor -p /dev/ttyUSB0
```

Saída esperada: `Iniciando No XXXX (ESP32 + SX1276)`, `Radio SX1276 917.0MHz SF10 BW125 20dBm` e `BLE RL-XXXX`.

Comandos pela serial (115200):

| Comando | Efeito |
|---|---|
| `status` / `tabela` | as mesmas páginas do OLED da Heltec |
| `sd teste` | testa as ligações do cartão SD (resposta ao CMD0) |
| `config`, `config+ <linha>`, `config limpar` | iguais aos da Heltec ([configuracao.md](configuracao.md)) |
| `reiniciar` | reinicia o nó |
| `perder <n>` | teste: descarta os próximos n blocos recebidos (força NACK) |

## Limitações

- Não tem display nem leitura de bateria: a placa não tem divisor de tensão para isso. Normalmente fica na tomada (consumo em [energia.md](energia.md)).
- O cartão SD não respondeu nos testes com as placas do grupo (`sd teste` ajuda a achar o problema de ligação). Sem ele, o nó usa a memória interna para o `config.ini` e a RAM para as mensagens: um reinício apaga as pendentes daquele nó.
