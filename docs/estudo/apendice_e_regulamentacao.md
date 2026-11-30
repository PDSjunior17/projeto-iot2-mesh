# Regulamentação do rádio

!!! aviso "Estado deste apêndice"
    Este apêndice **não substitui a leitura do texto oficial** e **não foi verificado** contra a norma vigente. Todas as afirmações abaixo estão `NÃO_VERIFICADO`. Antes de transmitir, leia a regulamentação atual do seu país.

## O que sempre precisa ser conferido

Para qualquer rádio de baixa potência você deve responder, com fonte oficial:

1. **Faixa de frequência** permitida para o seu equipamento (por exemplo, 915 a 928 MHz no continente americano).
2. **Potência máxima** (de saída do transmissor e, quando a norma pede, **EIRP**: potência conduzida mais ganho da antena em dBi menos perdas do cabo).
3. **Largura de banda** e tipo de modulação: algumas normas exigem **salto de frequência** (*frequency hopping*) para canais estreitos, e outras permitem **modulação digital** de banda larga sem salto se a largura de banda ocupada for maior que um mínimo.
4. **Ciclo de trabalho** (*duty cycle*) ou outras regras de acesso ao meio.
5. **Certificação** do equipamento (homologação) e restrições de uso (interno, externo, fins comerciais).
6. **Antena**: limites de ganho e antenas permitidas.

## Referências usadas no projeto de origem (a verificar)

O projeto de origem registra, como pontos de partida de leitura, o Ato nº 14.448/2017 da Anatel (requisitos técnicos de equipamentos de radiação restrita) e a Resolução nº 680/2017. **Procure os textos vigentes no portal da Anatel** e confira se há versões mais novas. O projeto adotou **500 kHz** de largura de banda com base em uma leitura técnica, ainda não confirmada, de que essa largura evitaria a exigência de salto de frequência nas faixas de 902 a 907,5 MHz e 915 a 928 MHz. Essa leitura **deve ser confirmada** por você no texto oficial.

## Exemplos de outras regiões (a verificar)

Em regiões como a União Europeia, a banda de 868 MHz traz limites de ciclo de trabalho (por exemplo, 1% em alguns sub-bandas); com 1%, o tempo no ar de um dispositivo é limitado a 36 s por hora, o que, para pacotes de 308 ms, dá cerca de 117 pacotes por hora. Confirme sempre os valores atuais.

## Cálculo de EIRP

EIRP (dBm) = P_conduzida (dBm) + G_antena (dBi) − perdas de cabo e conector (dB). Exemplo: 14 dBm + 2 dBi − 1 dB = 15 dBm EIRP ≈ 31,6 mW.

## Exercícios

1. [EXPLORADOR] Encontre o texto oficial da regulamentação do seu país e preencha a tabela dos 6 itens acima, com o link e o trecho que justifica cada resposta.
2. [GUIADO] Calcule a EIRP para 22 dBm conduzidos, antena de 3 dBi e perda de 0,5 dB, e compare com o limite que você encontrou.
3. [SEM CONSULTA] Explique por que um limite de ciclo de trabalho torna o desenho de protocolos com retransmissão e inundação mais difícil.

Respostas (item 2): 24,5 dBm de EIRP (≈ 282 mW). Itens 1 e 3 são abertos.
