# Datasheets dos componentes

Documentos dos fabricantes de cada peça usada no projeto. A pinagem que o projeto usa, com os
diagramas, está em [../pinagem.md](../pinagem.md).

| Componente | Onde é usado | Origem | Arquivo(s) | Fonte |
|---|---|---|---|---|
| Heltec WiFi LoRa 32 V3 (V3.1/V3.2) | nós de internet RL-E514 e RL-AEA4 | comprado (2 × R$ 125,34 com importação) | `Heltec_WiFi_LoRa_32_V3.2_datasheet.pdf` (medidas na pág. 14, usadas na caixa 3D), `Heltec_WiFi_LoRa_32_V3_datasheet_rev1.1.pdf`, `Heltec_WiFi_LoRa_32_V3.2_esquema.pdf`, `Heltec_WiFi_LoRa_32_V3.1_esquema.pdf`, `Heltec_WiFi_LoRa_32_V3.2_pinagem.png` | resource.heltec.cn/download/WiFi_LoRa_32_V3 |
| ESP32-S3 | microcontrolador da Heltec V3 | (na Heltec) | `ESP32-S3_datasheet.pdf` | espressif.com |
| Semtech SX1262 | rádio LoRa da Heltec V3 | (na Heltec) | `SX1261-2_datasheet.pdf` | Semtech (cópia SparkFun) |
| SSD1306 | controlador do display OLED 0,96" da Heltec | (na Heltec) | `SSD1306_OLED_datasheet.pdf` | Solomon Systech (cópia Adafruit) |
| Placa ESP32 + rádio LoRa SX1276 915 MHz | nós RL-1E88 e RL-74B0 | já tínhamos (2) | `ESP32_datasheet.pdf`, `SX1276-7-8-9_datasheet.pdf` | espressif.com; Semtech (cópia SparkFun) |
| ESP32 DevKit V1 (módulo ESP32-WROOM-32) | estação de monitoramento | já tínhamos | `ESP32-WROOM-32_datasheet.pdf`, `ESP32_datasheet.pdf`, `ESP32-DevKitC_V4_esquema.pdf` (placa de referência da Espressif, mesmo módulo e mesma ligação USB) | espressif.com |
| LDR GL5528 | sensor de luz da estação (com resistor de 10 kΩ) | já tínhamos | `LDR_GL5528_datasheet.pdf` | SparkFun |
| Display de 7 segmentos, 1 dígito, catodo comum, 0,56" | display da estação (com resistor de 150 Ω) | já tínhamos | `Display_7seg_catodo_comum_SC56-11.pdf` (Kingbright SC56-11, modelo equivalente: mesma pinagem do padrão de catodo comum) | kingbrightusa.com |

## Peças sem datasheet de fabricante

| Peça | Origem | O que vale como especificação |
|---|---|---|
| Bateria Li-Po 3,7 V 1000 mAh com proteção (PCM), formato 603450 (~6 × 34 × 50 mm) | comprada (2 × R$ 59,90) | etiqueta da peça ("BATRI LI-PO 3.7V 1000mAh"), sem fabricante identificado. Carga feita pelo carregador da Heltec; ligação em [../bateria_heltec.md](../bateria_heltec.md). |
| Módulo micro SD Eletrogate H8-003 | comprado (4 × R$ 4,50) | só soquete e resistores, sem regulador: **3,3 V**. Pinagem em [../pinagem.md](../pinagem.md). |
| Cartões micro SD (kit com 4) | comprado (R$ 107,90) | formatar em FAT32 (até 32 GB). |
| Botão de pressão (*push button*) 6 × 6 mm, protoboard, jumpers, resistores, cabinho SH1.25 | já tínhamos | peças genéricas, sem fabricante identificado. |

Os datasheets são dos fabricantes e foram incluídos só como referência do projeto.
