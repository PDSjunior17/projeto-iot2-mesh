# Regulamentação (Anatel)

**Conclusão: com 500 kHz de largura de banda a rede não precisa de salto de
frequência.** Com 125 ou 250 kHz, precisaria. O padrão do firmware passou a
ser 917,0 MHz / 500 kHz / SF10.

> Isto é a leitura técnica da norma feita para o projeto, não um parecer
> jurídico. Para vender ou distribuir um produto é preciso homologá-lo na
> Anatel, e o laboratório de ensaio é quem dá a palavra final.

## O que a norma diz

Ato nº 14.448/2017 (requisitos técnicos de equipamentos de radiação
restrita), item 10 — faixas 902–907,5 MHz e 915–928 MHz. Há três caminhos:

| Caminho | Item | Exigências |
|---|---|---|
| **Modulação digital** | 10.3 | largura de faixa a 6 dB **≥ 500 kHz**; potência de pico ≤ 1 W; densidade ≤ 8 dBm em qualquer 3 kHz. **Sem salto.** |
| Salto em frequência | 10.2 | canal < 250 kHz (a 20 dB): ≥ 35 frequências e no máx. 0,4 s por frequência a cada 14 s. Canal ≥ 250 kHz: ≥ 17 frequências e 0,4 s a cada 7 s. Canal ≤ 500 kHz. Sequência pseudoaleatória, uso igual de todas. |
| Híbrido | 10.4 | salto + modulação digital: 0,4 s por frequência num período de (nº de frequências × 0,4 s), e os limites de potência do 10.3. |

Até 2026 o LoRa de 125/250 kHz costumava ser certificado pelo item 10.3
graças à dispensa do subitem 10.3.4.4 (quem media a potência média ficava
dispensado dos 500 kHz). O **Ato nº 14.158/2025 revogou essa dispensa**; a
transição terminou em 5 de outubro de 2026. Desde então, para certificações
novas, LoRa estreito só pelo caminho do salto (10.2) ou híbrido (10.4).
Equipamentos homologados antes continuam válidos.

## Como a rede atende

| Requisito (10.3) | Nesta rede |
|---|---|
| ≥ 500 kHz a 6 dB | LoRa com BW 500 kHz (o mesmo enquadramento dos canais de 500 kHz do LoRaWAN) |
| ≤ 1 W (30 dBm) | o SX1262 chega a 22 dBm (0,16 W) |
| ≤ 8 dBm / 3 kHz | 22 dBm espalhados em 500 kHz ≈ −0,2 dBm / 3 kHz |
| canal dentro da faixa | 917,0 ± 0,25 MHz; o firmware recusa frequência cujo canal saia de 902–907,5 ou 915–928 |
| antena | com ganho acima de 6 dBi, reduzir a potência na mesma medida (item 10.5) |

O padrão antigo (915,0 MHz com 250 kHz) tinha dois problemas: exigiria salto
e metade do canal ficava abaixo de 915 MHz, fora da faixa.

O `config.ini` ainda aceita 125 e 250 kHz (úteis em bancada e em outros
países), mas o nó avisa no log que essa largura exigiria salto.

## Efeito no desempenho

SF10 em 500 kHz tem o mesmo tempo de símbolo de SF9 em 250 kHz (2,05 ms),
leva um bit a mais por símbolo e perde cerca de 0,5 dB de sensibilidade. O
pacote máximo de 128 B fica em ~310 ms no ar (antes ~338 ms). Os testes de
bancada e com BLE real passaram com o novo padrão em 2026-11-14.

## Se um dia for preciso usar canal estreito

Seria o caminho do salto (10.2): no mínimo 17 canais de 250 kHz (ou 35 de
125 kHz), todos os nós trocando de canal em sincronia. Numa rede assíncrona
sem relógio comum isso exige um preâmbulo longo ou um canal de encontro, e
complica bastante o protocolo. Como os 500 kHz resolvem, **não foi
implementado**.

## Fontes e o que não foi possível conferir

- Texto do Ato 14.448 (itens 10.2 a 10.4): cópia de 2018 do portal de
  legislação da Anatel. O portal estava em manutenção em 2026-11-14, então o
  texto consolidado atual **não foi conferido na fonte oficial**.
- Revogação do 10.3.4.4 e datas: resumo de um laboratório de certificação
  (IB-Lenhardt, 2026-08-20) sobre o Ato 14.158/2025 — fonte secundária.
- Confirmar no portal da Anatel antes de qualquer homologação:
  https://informacoes.anatel.gov.br/legislacao/atos-de-certificacao-de-produtos/2017/1139-ato-14448
