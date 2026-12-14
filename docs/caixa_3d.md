# Caixa impressa em 3D do nó Heltec (`hardware/caixa_3d/`)

Caixa para a Heltec WiFi LoRa 32 V3 com a bateria Li-Po embaixo da placa. Tem janela para o display, abertura para o USB-C, saída para a antena e acesso aos botões.

## Arquivos

| Arquivo | O que é |
|---|---|
| `caixa_no.py` | gera as peças em STL a partir de parâmetros em milímetros |
| `base.stl` | fundo com prateleiras para a bateria e apoios da placa |
| `tampa.stl` | tampa com a janela do display |
| `gabarito_encaixe.stl` | peça fina e rápida de imprimir, para conferir o encaixe antes da caixa inteira |

Medida externa: **59,6 × 40,2 × 21,4 mm**.

## Gerar as peças

```bash
cd hardware/caixa_3d
python3 -m venv .venv && . .venv/bin/activate
pip install trimesh manifold3d numpy
python3 caixa_no.py              # cria base.stl, tampa.stl e gabarito_encaixe.stl
```

O script confere que as três peças são sólidos fechados (*watertight*), condição para o fatiador.

## De onde vêm as medidas

- **Placa:** 50,2 × 25,5 × 1,6 mm, e a janela visível do display tem 27,28 × 18,56 mm, pelo desenho da página 14 do datasheet da Heltec (`docs/datasheets/Heltec_WiFi_LoRa_32_V3.2_datasheet.pdf`). A posição da janela, do USB-C e da antena foi lida do desenho e **não foi conferida numa placa real**: imprima primeiro o gabarito.
- **Bateria:** "Li-Po 3.7V 1000mAh", formato 603450 (cerca de 34 × 50 mm), com os fios saindo pelo lado curto, conferida pela foto da peça comprada. A espessura (6 mm no parâmetro `BAT_Z`) não estava na foto: meça e ajuste.
- **Folgas:** `BAT_TOLERANCIA = 1,0 mm` em volta da bateria e `BAT_CABO_X = 4,0 mm` de espaço para a curva dos fios, além de calços no fim das prateleiras para a bateria não correr.

Orientação, vista de cima: USB-C à esquerda, antena à direita, display para cima. A placa fica encostada na parede do USB-C, para o conector alcançar o lado de fora.

## Ajustar

Todas as medidas ficam no bloco `PARÂMETROS`, no início de `caixa_no.py`. Se algo não encaixar, mude o número, rode o script de novo e reimprima só o gabarito até acertar.

## Impressão sugerida

PLA ou PETG, camada de 0,2 mm, 3 paredes, 20% de preenchimento. A base vai com o fundo na mesa; a tampa, com a face de cima na mesa. Nenhuma das duas precisa de suporte.
