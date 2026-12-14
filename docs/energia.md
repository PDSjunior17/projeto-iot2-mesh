# Energia: bateria, autonomia e custo de cada nó

## Bateria no display da Heltec

O canto direito do cabeçalho do OLED mostra a bateria:

| Display | Significado |
|---|---|
| `▭ 87% 9h30` | na bateria: carga e tempo restante estimado |
| `▭ 87%` | primeiros 3 minutos depois de ligar (ainda avaliando se está no USB) |
| `▭ USB 92%` | no USB: carregando (ou carregada) |
| `USB` | sem bateria (tensão fora de 2,5 a 4,6 V) |

Ao apertar o botão PRG, o nome da página (LOG, STATUS, TABELA) aparece no lugar da bateria por 2 s. Pela serial, o comando `bateria` mostra os detalhes:

```
bateria: 3.779 V (ultima 3.780 V, -1.2 mV/min) | 44% | na bateria | 1000 mAh | consumo 150 mA (estimado) | restante 2h56
```

### Como é calculado (`firmware_no/src/bateria.cpp`)

- **Tensão:** o divisor da placa (390 kΩ / 100 kΩ, fator 4,9) leva a bateria ao GPIO 1 e só é ligado durante a leitura, pelo GPIO 37 (ADC_Ctrl). O nível que liga o divisor mudou entre as revisões V3.1 e V3.2, então o firmware lê nos dois e fica com o maior. A leitura acontece a cada 10 s (média de 8 amostras, com média móvel), porque o rádio transmitindo derruba a tensão por instantes.
- **Porcentagem:** curva de descarga medida de uma Li-Po, a mesma da biblioteca `heltec_unofficial`. A tensão não cai em linha reta: fica perto de 3,7 a 3,8 V durante boa parte da descarga e despenca no fim.
- **USB ou bateria:** a Heltec V3 não tem um pino que diga se o USB está ligado. O nó deduz pela tensão (acima de 4,12 V, o carregador está segurando a bateria) e pela tendência dos últimos 5 minutos: subindo mais de ~1 mV/min, está carregando; caindo, está na bateria.
- **Tempo restante** = carga (% × `bateria_mah`) ÷ consumo. O consumo é:
  1. `consumo_ma` do `config.ini`, se diferente de 0;
  2. senão, o **medido pelo próprio nó**: depois de 30 min na bateria com queda de pelo menos 3 pontos, consumo = queda × capacidade ÷ tempo;
  3. senão, a estimativa da tabela abaixo (100 mA; 150 mA no modo `internet`; 10 mA a menos com o display desligado).

As chaves estão em [configuracao.md](configuracao.md): `bateria_mah` (padrão 1000; 0 = sem bateria) e `consumo_ma` (padrão 0).

## Consumo estimado de cada nó

Os valores são **estimativas** a partir dos datasheets (`docs/datasheets/`) e de medições publicadas para placas iguais; o grupo não tinha um medidor USB de corrente. O firmware da Heltec refina o seu próprio valor quando roda na bateria (item 2 acima), e um medidor USB barato (tipo UM25C) confirma os números.

| Nó | O que fica ligado o tempo todo | Corrente | Potência (na entrada de 5 V) |
|---|---|---|---|
| Heltec V3, modo normal | ESP32-S3 a 240 MHz sem sono, BLE anunciando/conectado, SX1262 em recepção (~5 mA), OLED (~10 mA) | ~100 mA (na bateria, 3,7 V) | ~0,5 W |
| Heltec V3, modo `internet` | o mesmo + Wi-Fi conectado e MQTT com TLS | ~150 mA | ~0,75 W |
| ESP32 + SX1276 | ESP32 a 240 MHz, BLE, SX1276 em recepção (~11 mA), regulador linear e LED da placa | ~110 mA (5 V) | ~0,55 W |
| Estação (ESP32 DevKit) | ESP32 com BLE cliente, display de 7 segmentos (~9 mA por segmento aceso com 150 Ω), LDR | ~120 mA (5 V) | ~0,6 W |

Na bateria de 1000 mAh (cerca de 90% aproveitáveis), isso dá:

| Nó | Autonomia estimada |
|---|---|
| Heltec, modo normal (100 mA) | ~9 h |
| Heltec, modo normal com display desligado (90 mA) | ~10 h |
| Heltec, modo `internet` (150 mA) | ~6 h |

Para durar dias, o nó precisaria dormir (*light sleep* com o rádio acordando o ESP32 pelo DIO1) ou de uma bateria maior com painel solar: um painel de 2 W e uma bateria de 3000 mAh cobrem com folga um nó de 0,5 W em Belo Horizonte (~5 h de sol pleno por dia equivalente).

## Custo de energia

Tarifa usada: **R$ 1,18/kWh**, a residencial B1 da Cemig com impostos e bandeira, aproximada a partir de faturas de 2026 (R$ 1,13/kWh em março) e do reajuste de 5,21% de maio de 2026. É um valor aproximado: o exato depende da fatura (ICMS, PIS/COFINS e bandeira do mês).

Energia por mês = potência × 24 h × 30 dias; por ano, × 365 dias.

| Nó | Potência | kWh/mês | R$/mês | R$/ano |
|---|---|---|---|---|
| Heltec, modo normal | 0,5 W | 0,36 | 0,42 | 5,17 |
| Heltec, modo `internet` | 0,75 W | 0,54 | 0,64 | 7,75 |
| ESP32 + SX1276 | 0,55 W | 0,40 | 0,47 | 5,69 |
| Estação | 0,6 W | 0,43 | 0,51 | 6,20 |
| **Rede do projeto** (1 internet + 1 Heltec normal + 2 ESP32 + estação) | 2,95 W | 2,12 | **2,51** | **30,49** |

A energia dos nós custa menos de R$ 3 por mês para a rede inteira. O custo de operação que pesa é a nuvem: a instância da AWS (~US$ 17/mês) custa dezenas de vezes mais que a energia de todos os nós. A carga da bateria em si é desprezível: encher 1000 mAh a 3,7 V são 3,7 Wh, menos de meio centavo.
