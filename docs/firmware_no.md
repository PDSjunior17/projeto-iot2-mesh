# Firmware do nó (`firmware_no/`)

C++ Arduino (PlatformIO) para a Heltec WiFi LoRa 32 V3.

```bash
cd firmware_no
pio run -e no_lora -t upload --upload-port /dev/ttyUSB0   # grava
pio device monitor -p /dev/ttyUSB0                        # logs
pio test -e native                                        # testes do protocolo no PC
```

## Módulos

A lógica do nó não depende do hardware: fica em `lib/nucleo` e fala com o
resto por interfaces (`interfaces.h`). Assim o **mesmo código** roda na placa
e no simulador do PC (`lib/simulador`).

| Arquivo | Responsabilidade |
|---|---|
| `lib/nucleo/no.*` | lógica do nó: flooding, remontagem, NACK, ACK, presença, entrega BLE, reenvios, expiração, nó de internet |
| `lib/nucleo/tabela.*` | tabela de mensagens (estado, blocos, tempos) e limite de memória |
| `lib/nucleo/configuracao.*`, `carga_config.*` | parâmetros do nó e leitura do `config.ini` ([configuração](configuracao.md)) |
| `lib/nucleo/persistencia.*` | formato do arquivo de mensagem e gravação (cartão SD) |
| `lib/nucleo/interfaces.h` | `IRadio`, `IBle`, `IRegistro`, `IPonte` |
| `lib/simulador/` | rede simulada para os testes no PC |
| `include/pinos.h` | pinos do cartão SD |
| `src/main.cpp` | inicialização (cartão, memória interna, configuração), botão, comandos pela serial |
| `src/radio_lora.*` | SX1262: configuração, CRC, recepção por interrupção, RSSI + CAD, transmissão, auto-recuperação |
| `src/servidor_ble.*` | servidor GATT NimBLE; callbacks viram eventos numa fila do FreeRTOS |
| `src/ponte_mqtt.*` | nó de internet: Wi-Fi + MQTT/TLS numa tarefa separada ([nó de internet](no_internet.md)) |
| `src/arquivos_fs.*` | arquivos no cartão SD e na memória interna (LittleFS) |
| `src/painel.*` | logs na serial e no OLED, páginas de status |
| `src/bateria.*` | tensão e carga da bateria, USB ou bateria, tempo restante (cabeçalho do OLED) |
| `../arduino/RedeLoRa` | protocolo, fragmentação, compressão e núcleo do cliente (compartilhados com o usuário ESP32) |

Detalhe de compilação: `#include <Arduino.h>` precisa vir **antes** de
`heltec_unofficial.h`, senão as macros de pinos da biblioteca conflitam com a
definição da placa. E a biblioteca da Heltec define `radio`, `display` e
`button` no próprio header, então ela só é incluída em `main.cpp`.

## Display (logs para teste)

Título com o ID curto do nó (2 últimos bytes do MAC, ex.: `No AEA4`). O botão
**PRG** alterna as páginas:

| Página | Conteúdo |
|---|---|
| LOG | últimas 5 linhas do log (as mesmas da serial) |
| STATUS | rádio, contagem de mensagens (P pendentes, I incompletas, E entregues) e bytes, contadores RX/TX/CRC, fila, RSSI/SNR, usuários BLE |
| TABELA | as 5 mensagens mais recentes: `id estado rem>dest recebidos/total` |

No canto direito do título fica a **bateria**: ícone, carga e tempo restante (`87% 9h30`), ou `USB 92%` quando carregando. Ao trocar de página, o nome dela aparece ali por 2 s. Detalhes, cálculo e consumo de cada nó em [energia.md](energia.md); `src/bateria.*`.

Mensagens do log (serial com hora `[hh:mm:ss]`):

| Log | Significado |
|---|---|
| `RX MSG 932D t7 -13dB` | recebeu pelo rádio: tipo, 2 últimos bytes do msgId, TTL, RSSI |
| `VIZINHO 5A3C -40dB` | ouviu a presença (IDI 6) de um nó novo ou que voltou ao alcance |
| `RESUMO envio P3 E5` | mandou a lista do que tem: 3 pendentes e 5 entregues |
| `RESUMO de 5A3C: mando 1, soube de 2 entregues` | comparou com a lista do vizinho: vai mandar 1 mensagem que ele não tem e aprendeu 2 entregas |
| `ANTECIPA 2 pendentes` | o vizinho novo não mandou resumo em 20 s: reenvia todas as pendentes |
| `RADIO nao responde` / `RADIO recuperado` | o SX1262 não voltou à recepção e foi reiniciado |
| `BLE travado: derrubo 2` | as notificações para o dispositivo não saem; a conexão foi encerrada |
| `RX BLK E501 b1 -9dB` | recebeu o bloco 1 |
| `RX CRC invalido` | pacote corrompido descartado pelo CRC do LoRa |
| `TX BLK E501 b0 346ms` | transmitiu (com o tempo no ar) |
| `BLE> MSG 3A68` / `BLE< 3A68 para 2` | pacote vindo do / indo para o dispositivo |
| `OK 932D 1>2 28B` | mensagem completa (remetente > destino, bytes) |
| `NACK E501 falta 1` / `NACK E501: envio 1` | pediu / respondeu blocos faltantes |
| `ENTREGUE 932D` | destinatário confirmou (ou chegou o ACK) |
| `REENVIO D903 #1` | reenvio periódico de pendente |
| `REG 2 g0 pend 2` | usuário 2 registrou, 0 grupos, 2 mensagens guardadas para ele |

## Comandos pela serial

| Comando | Efeito |
|---|---|
| `config`, `config+ <linha>`, `config limpar`, `reiniciar` | ver e mudar a configuração sem cartão ([configuração](configuracao.md)) |
| `perder <n>` | teste: descarta os próximos `n` blocos recebidos pelo rádio (força o NACK) |

## Memória e persistência

A tabela fica na RAM: por padrão até 96 mensagens (incluindo registros de
entregues) e 48 kB de conteúdo (`[memoria]` no `config.ini`). Ao faltar
espaço, saem primeiro os registros de entregues e depois as mensagens mais
antigas; o remetente, se estiver conectado ao nó, recebe o **erro 3 (sem
espaço)** com o ID da mensagem apagada. Uma mensagem maior que toda a memória
é recusada na hora com o mesmo erro.

**Sem cartão SD, reiniciar o nó apaga tudo.** Com cartão, cada mensagem é um
arquivo `/rede/<msgId>.msg`, regravado a cada mudança de estado e lido de
volta ao ligar (`Tabela (SD): N msgs`):

```
"RLM2"(4) estado(1) idi(1) flags(1) ttl(1) msgId(4) destino(4) remetente(4)
temCabecalho(1) nBlocos(1) origemLocal(1) reenvios(1) idadeMs(4)
nGrupo(1) usuariosGrupo(4·nGrupo)
qtdBlocos(2) { tam(1) dados(tam) } × qtdBlocos      // tam 0 = bloco faltando
soma(4)                                             // FNV-1a de tudo que vem antes
```

- A escrita vai para um `.tmp` e depois é renomeada: desligar no meio não
  corrompe a versão anterior.
- Ao ligar, arquivos `.tmp`, cortados ou com a soma errada são apagados.
- A placa não tem relógio: o arquivo guarda a **idade** da mensagem, e a
  contagem das 72 h / 7 dias continua de onde estava na última gravação.
- Mensagens incompletas também são guardadas; o que falta é pedido por NACK.
- Cartão que falha com o nó ligado não derruba o nó: ele segue só com a RAM.
