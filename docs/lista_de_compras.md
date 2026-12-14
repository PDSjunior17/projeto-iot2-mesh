# Lista de compras: bateria e caixa do nó

Situação em 2026-11-30. Os preços são os que apareceram nos anúncios nessa data e
podem mudar. **Antes de pagar, confira na página:** prazo de entrega (procure o selo
Full ou "chega amanhã"), vendedor e o texto do título.

## 1. Essenciais (R$ 77,61 no total)

| # | Item | Preço | Onde comprar |
|---|---|---|---|
| 1 | **Bateria Li-Po 3,7 V 1000 mAh 603450 com PCM (proteção), Rontek**: 6 x 34 x 50 mm, dois fios soltos (vermelho e preto), sem plugue | R$ 59,90 (12x R$ 5,90 parcelado; prefira à vista) | https://www.mercadolivre.com.br/bateria-li-po-37v-1000mah-603450-c-pcm-rontek/up/MLBU5506492285 |
| 2 | **Kit Conector JST 1.25 mm, 2 pinos, macho + fêmea, com fio de 10 cm** (1 par, fios já crimpados) | R$ 17,71 | Mercado Livre: anúncio "Kit Conector Jst 1.25 2 Pinos Macho + Fêmea Com Fio 10cm" (cole o link do anúncio que você abriu aqui: `____________`) |

Notas:
- A Heltec WiFi LoRa 32 V3 chama a tomada da bateria de "SH1.25-2" (datasheet, seção
  de características). O passo é de **1,25 mm** com 2 pinos. Anúncios que dizem "JST 1.25"
  costumam encaixar, mas isso vem de relatos de usuários em fóruns, não da Heltec.
  **Evite** anúncios que só digam "SH" sem o passo, ou que citem PH, XH ou ZH.
- A bateria vem sem plugue. O kit do item 2 traz os dois lados do conector, então você
  testa qual encaixa na placa antes de soldar.

## 2. Ferramentas e materiais (compre só o que você ainda não tem)

Não achei anúncios específicos para estes itens. Os links abaixo são **buscas** do
Mercado Livre; escolha um anúncio com entrega rápida.

| Item | Para quê | Busca |
|---|---|---|
| Multímetro digital | medir a polaridade e a tensão da bateria (essencial) | https://lista.mercadolivre.com.br/multimetro-digital |
| Ferro de solda (30 a 40 W, ponta fina) e solda com fluxo | soldar os fios da bateria ao conector | https://lista.mercadolivre.com.br/ferro-de-solda-30w |
| Espaguete termo-retrátil de 1 a 2 mm | isolar cada solda | https://lista.mercadolivre.com.br/espaguete-termo-retratil |
| Alicate de corte e descascador de fios | cortar e preparar os fios | https://lista.mercadolivre.com.br/alicate-descascador-de-fios |
| Pinça ou "terceira mão" | segurar os fios ao soldar | https://lista.mercadolivre.com.br/terceira-mao-solda |
| Fita dupla-face de espuma | prender a bateria dentro da caixa | https://lista.mercadolivre.com.br/fita-dupla-face-espuma |
| Cabo USB-C com dados | carregar a bateria pela própria Heltec (ela já tem carregador) | https://lista.mercadolivre.com.br/cabo-usb-c-dados |
| Filamento PLA ou PETG (1 kg) | imprimir a caixa. PETG aguenta melhor o calor e o sol | https://lista.mercadolivre.com.br/filamento-petg |

Não precisa de módulo TP4056: a Heltec V3 já tem gerenciamento de bateria e carregamento.

## 3. Opcional

- **Antena externa:** a caixa tem um furo de 6,8 mm na parede direita para um conector
  SMA fêmea de painel. Se for usar, compre um cabo **pigtail U.FL (IPEX) para SMA fêmea
  de painel** e uma antena da mesma frequência da sua placa (868 ou 915 MHz).
  **Nunca transmita sem antena ligada.**
- **Espuma fina** (1 a 1,5 mm) colada na tampa, para a placa não balançar dentro da caixa.

## 4. Montagem da bateria

1. Encaixe os dois lados do kit na Heltec, sem a bateria, para ver qual serve.
2. Corte os fios da bateria **um de cada vez**, isolando a ponta antes de cortar o segundo
   (a bateria entra em curto se os dois fios se tocarem).
3. Solde vermelho com vermelho e preto com preto, e isole cada solda com espaguete.
4. Meça com o multímetro: a tensão deve estar entre 3,0 V e 4,2 V.
5. **Confira o positivo com a marcação da placa.** Não confie só na cor do fio: a
   polaridade varia entre fabricantes, e invertida queima a placa.
6. Carregue pelo USB-C, acompanhando nos primeiros minutos. Se esquentar muito ou inchar,
   desligue e não use a bateria.

## 5. Caixa para impressão 3D

Arquivos em `hardware/caixa_3d/` (gerados por `caixa_no.py`):

| Arquivo | O que é |
|---|---|
| `gabarito_encaixe.stl` | peça rasa de poucos minutos de impressão: **imprima primeiro** para ver se a placa e a bateria cabem |
| `base.stl` | caixa: bateria embaixo, placa sobre prateleiras, abertura do USB-C, furo da antena |
| `tampa.stl` | tampa plana com janela para o display e lábio que encaixa na base |

Tamanho externo: cerca de **55 x 39 x 21 mm**. Imprima a base com a abertura para cima e a
tampa com a face plana para baixo, sem suportes. PLA ou PETG, camada de 0,2 mm, 3 paredes,
20% de preenchimento.

**O que não foi conferido.** As medidas da placa (50,2 x 25,5 mm e a janela do display)
vêm do datasheet da Heltec. A posição do display, do USB-C e da antena foi lida do
desenho, e a posição da tomada da bateria não está no desenho. Se algo não encaixar,
mude o valor no topo de `caixa_no.py` e gere de novo:

```bash
pip install trimesh manifold3d numpy
python3 hardware/caixa_3d/caixa_no.py
```

Para ver as peças sem instalar nada, abra https://3dviewer.net e arraste os arquivos
`.stl` para a página.
