# Ligar a bateria na Heltec WiFi LoRa 32 V3

Anotado em 2026-12-13.

## Material

- Bateria Li-Po 3,7 V, 1000 mAh, com dois fios soltos (vermelho = +, preto = −).
- Cabinho com conector branco de 2 pinos **SH1.25** (passo de 1,25 mm), que encaixa
  no conector de bateria da Heltec V3 (o branco pequeno, ao lado do USB).
  Se for comprar outro: procure "SH1.25 2 pinos" ou "JST 1.25". O JST PH 2.0 é maior e
  não encaixa.

## Como fica

```
 Heltec                         cabinho                     bateria
┌──────────┐                 ┌──────────────────┐       ┌─────────────┐
│  [□□] ◀──┼── encaixa ──────│ branco  vermelho ┼─solda─┤ vermelho (+)│
│ conector │                 │         preto    ┼─solda─┤ preto    (−)│
│  branco  │                 └──────────────────┘       └─────────────┘
└──────────┘
```

1. A parte branca do cabinho encaixa no conector de bateria da Heltec.
2. Os fios soltos do cabinho são emendados nos fios da bateria.

## Antes de emendar: conferir a polaridade

Alguns cabinhos vêm com as cores invertidas em relação à placa. Ligar invertido queima o
circuito de carga. Conferir **sem a bateria**:

1. Encaixe o cabinho na Heltec, com a placa **desligada do USB**.
2. Multímetro em **continuidade** (o modo que apita).
3. Uma ponta no pino **GND** da barra de pinos da Heltec, a outra no **fio preto** do cabinho.
   - Apitou: está certo. Emende cor com cor (vermelho com vermelho, preto com preto).
   - Não apitou: teste o fio vermelho. Se o vermelho apitar com o GND, o cabinho está
     invertido. Emende o **vermelho do cabinho no preto da bateria** e o **preto do
     cabinho no vermelho da bateria**, e marque o cabo.

## Como emendar

- Um fio de cada vez: emende e isole o primeiro antes de mexer no segundo. As pontas
  da bateria não podem se encostar (curto, a Li-Po esquenta muito).
- Melhor: solda + termorretrátil. Sem isso: torcer bem e isolar cada emenda com fita
  isolante, separadas.

## Não fazer

- Não ligar a bateria nos pinos **3V3** ou **5V** da barra de pinos. A Li-Po carregada
  chega a 4,2 V. A bateria vai só no conector branco.
- Não ligar a placa sem a antena LoRa (transmitir sem antena pode danificar o rádio).

## Uso

Com a bateria ligada, a Heltec funciona sozinha. Com o USB conectado, ela recarrega a
bateria. Ver também `docs/lista_de_compras.md`.
