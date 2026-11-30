# O rádio LoRa

## O que é LoRa

**LoRa** (*Long Range*) é uma técnica de modulação de rádio criada para comunicações de baixíssimo consumo e longo alcance. Ela troca **velocidade** por **alcance**: em vez de variar a amplitude ou a fase do sinal, ela varre a frequência dentro de uma faixa. Essa varredura se chama **chirp** (como o canto de um pássaro) e a técnica se chama *chirp spread spectrum* (espalhamento espectral por chirp). O sinal fica espalhado em toda a banda, o que o torna muito resistente a ruído e a interferência: o receptor consegue decodificar sinais **abaixo do nível do ruído**.

**LoRaWAN** é outra coisa: um protocolo de rede (gateways, servidores, chaves) construído sobre a modulação LoRa. Este projeto usa **só a modulação LoRa**, com um protocolo próprio de rede em malha (capítulo 4). Por isso a palavra de sincronização do rádio é `0x12` (rede privada) e não `0x34` (LoRaWAN público): os nós não se misturam com redes LoRaWAN.

{{fig:chirp|Cada símbolo LoRa é um chirp; o ponto em que ele começa dentro da banda carrega os bits}}

## Os parâmetros do rádio

Quatro parâmetros definem o comportamento. Todos os nós de uma rede precisam usar os mesmos.

| Parâmetro | Símbolo | Valores | Efeito |
|---|---|---|---|
| Frequência central | f | 902–928 MHz no Brasil (faixas permitidas na seção "Regulamentação") | onde o canal fica no espectro |
| Largura de banda | **BW** | 125, 250 ou 500 kHz | maior = mais rápido, menos sensível |
| *Spreading factor* | **SF** | 7 a 12 | maior = mais alcance, **muito** mais lento |
| *Coding rate* | **CR** | 4/5 a 4/8 | correção de erros: mais redundância, mais lento |
| Potência de transmissão | | −9 a 22 dBm no SX1262 | mais alcance, mais consumo |

### Tempo de símbolo e velocidade

Um chirp cruza a banda em um tempo **Ts = 2^SF / BW**. Cada símbolo carrega **SF bits**. A velocidade bruta de bits é

**Rb = SF × (BW / 2^SF) × CR**, com CR = 4/(4+n) para o coding rate 4/(4+n).

No padrão do projeto (SF10, BW 500 kHz, CR 4/5): Ts = 1024/500 000 = **2,048 ms** e Rb = 10 × (500 000/1024) × 0,8 ≈ **3 906 bit/s**. Para comparar: SF12 com BW 125 kHz dá cerca de 293 bit/s (13 vezes mais lento); SF7 com BW 500 kHz dá cerca de 21 875 bit/s.

Cada aumento de 1 no SF **dobra** o tempo de símbolo (e o tempo no ar) e ganha cerca de 2,5 dB de sensibilidade. Dobrar a BW **reduz pela metade** o tempo no ar e perde cerca de 3 dB de sensibilidade (entra o dobro de ruído). Por isso SF10/500 kHz tem o **mesmo tempo de símbolo** que SF9/250 kHz (2,05 ms), carrega um bit a mais por símbolo e perde só cerca de 0,5 dB.

## Tempo no ar

O tempo que um pacote ocupa o canal é a soma do **preâmbulo** (série de chirps iguais que o receptor usa para se sincronizar) e dos símbolos de **cabeçalho e dados**. A fórmula padrão da Semtech está no Apêndice C. Para o pacote máximo do projeto (128 bytes, CR 4/5, CRC ligado, preâmbulo de 8 símbolos):

| BW \ SF | 7 | 8 | 9 | 10 | 11 | 12 |
|---|---|---|---|---|---|---|
| 125 kHz | 215 ms | 379 ms | 677 ms | 1 231 ms | 2 707 ms | 4 923 ms |
| 250 kHz | 108 ms | 190 ms | 338 ms | 615 ms | 1 149 ms | 2 462 ms |
| **500 kHz** | 54 ms | 95 ms | 169 ms | **308 ms** | 574 ms | 1 067 ms |

{{fig:grafico_tempo_no_ar|O tempo no ar cresce rápido com o SF e cai com a largura de banda}}

No padrão do projeto, um ACK (6 bytes) leva cerca de 62 ms, um cabeçalho (15 bytes) 82 ms, um NACK (38 bytes) 123 ms e um pacote de 255 bytes 574 ms. Uma mensagem longa de 3 000 bytes vira cerca de 25 blocos de 121 bytes: **mais de 7 segundos de ar**, sem contar as pausas que a rede faz entre pacotes. Esse custo é a razão pela qual o projeto desvia os arquivos para a internet (capítulo 12).

!!! exercicio "Exercício 3.1"
    Confira na fórmula do Apêndice C o tempo no ar de 128 bytes em SF10 e BW 500 kHz (308 ms). Quantos símbolos de dados são? Quanto vale o preâmbulo?

## Sensibilidade, orçamento de enlace e alcance

**Sensibilidade** é o menor sinal que o receptor decodifica. Uma estimativa:

**S = −174 + 10·log10(BW) + NF + SNRmín**   (dBm)

onde −174 dBm/Hz é o ruído térmico, NF é a figura de ruído do receptor (tipicamente 6 dB, valor assumido aqui) e SNRmín é a menor relação sinal-ruído demodulável: −7,5 dB para SF7, −10 (SF8), −12,5 (SF9), **−15 (SF10)**, −17,5 (SF11) e −20 dB (SF12). Para BW 500 kHz e SF10: −174 + 57 + 6 − 15 ≈ **−126 dBm** (estimativa; o datasheet do SX1262 traz os valores medidos).

O **orçamento de enlace** (*link budget*) soma os ganhos e perdas entre o transmissor e o receptor:

**Prx = Ptx + Gtx + Grx − perdas**

Em espaço livre a perda de percurso é **FSPL = 32,44 + 20·log10(d em km) + 20·log10(f em MHz)** dB. A 917 MHz, 1 km perdem ~91,7 dB. Com Ptx = 2 dBm e antenas de 0 dBi, recebe-se −89,7 dBm a 1 km, 36 dB acima da sensibilidade estimada. Em teoria o alcance livre passaria de 60 km; na prática prédios, árvores e o solo cortam isso por uma ou duas ordens de grandeza, e só o **teste de campo** diz o alcance real (ainda não foi feito neste projeto).

O que o código mostra no log: `RX MSG 932D t7 -13dB` (RSSI de −13 dBm: placas coladas) e, no isolamento por frequência dos testes, pacotes a −109 e −120 dBm com muito `RX CRC invalido`.

- **RSSI** (*Received Signal Strength Indicator*) é a potência recebida, em dBm.
- **SNR** é a relação sinal-ruído; no LoRa pode ser negativa e ainda decodificar.

## Colisões, canal ocupado e o rádio half-duplex

O SX1262 **não transmite e recebe ao mesmo tempo** (half-duplex). Se dois nós transmitem juntos no mesmo canal, os pacotes se destroem (colisão), a menos que um seja bem mais forte (efeito de captura). Dois SF diferentes quase não interferem entre si, mas a rede usa **um SF só**, porque nós em SFs diferentes não se escutam (decisão D-14).

Para reduzir colisões o firmware faz, antes de cada transmissão:

1. espera um **atraso aleatório** (100 a 1 200 ms);
2. mede o **RSSI instantâneo** do canal (ocupado se acima de −100 dBm);
3. faz um **CAD** (*Channel Activity Detection*): o rádio procura um preâmbulo LoRa;
4. se o canal estiver ocupado, espera e tenta de novo (até 8 vezes).

O motivo do passo 2: o CAD sozinho **interrompe uma recepção em andamento** (achado dos testes de bancada: um nó perdia blocos). E há um **silêncio** de 500 ms (mais um sorteio de até 600 ms) depois de ouvir um pacote, e uma **pausa de 2 a 3,5 s** entre mensagens diferentes, para não colidir com a retransmissão dos vizinhos.

## Regulamentação no Brasil (Anatel)

O Brasil não impõe o limite de ocupação de 1 % por hora (*duty cycle*) da Europa nos 915 MHz, mas impõe regras sobre **como** se usa a faixa. A leitura técnica feita no projeto do Ato 14.448/2017 da Anatel (itens sobre as faixas 902–907,5 MHz e 915–928 MHz) é:

| Caminho | Exigência principal |
|---|---|
| **Modulação digital** (item 10.3) | largura de faixa a 6 dB **≥ 500 kHz**; potência de pico ≤ 1 W; densidade ≤ 8 dBm em 3 kHz; **sem salto de frequência** |
| Salto em frequência (10.2) | muitos canais (≥ 35 para canal estreito) e tempo máximo por canal; sequência pseudoaleatória |
| Híbrido (10.4) | salto mais modulação digital |

Com **500 kHz** de banda o projeto se enquadra no caminho mais simples. O firmware recusa uma frequência cujo canal saia de 902–907,5 ou 915–928 MHz: 917 MHz com 500 kHz ocupa de 916,75 a 917,25 MHz. A configuração aceita 125 e 250 kHz (úteis em bancada), mas avisa no log que essa largura exigiria salto.

!!! aviso "Aviso: não é parecer jurídico"
    Isto é a leitura técnica da norma para o projeto. O texto consolidado atual da Anatel **não foi conferido** na fonte oficial (o portal estava fora do ar em 2026-11-14). Para vender ou distribuir um produto é preciso homologá-lo e o laboratório de ensaio dá a palavra final. Uma fonte secundária indica que uma dispensa que beneficiava o LoRa estreito foi revogada em 2025, com transição até 5 de outubro de 2026; confirme no portal da Anatel antes de qualquer certificação.

## Antena e potência

- **Nunca** transmita sem antena em potência alta; o amplificador pode queimar.
- O padrão do projeto é **2 dBm** (bancada). Em campo vai até 22 dBm (0,16 W), sempre com antena.
- Antena com ganho acima de 6 dBi exige reduzir a potência na mesma medida (item 10.5 da norma).

## O papel do rádio no projeto

O firmware controla o SX1262 pela biblioteca RadioLib (via biblioteca da Heltec): frequência, BW, SF, CR, preâmbulo, palavra de sincronização, potência e CRC-16 do próprio LoRa. A recepção é por **interrupção**: o rádio avisa que chegou um pacote. Há ainda uma **auto-recuperação**: se o rádio ficar `rearme_radio_s` (90 s) sem nenhum evento, o firmware o reinicia (`RADIO nao responde` / `RADIO recuperado`).

O **CRC** (verificação de erros) do LoRa só **detecta** pacote corrompido e o descarta; não pede reenvio. Por isso o protocolo tem o NACK (capítulo 4).

!!! exercicio "Exercício 3.2"
    Por que o projeto usa um único SF para toda a rede, apesar de dois SFs diferentes quase não se interferirem?

!!! exercicio "Exercício 3.3"
    Sem mudar o alcance, o que aconteceria com o tempo no ar de 128 bytes se a rede passasse de SF10/500 kHz para SF10/125 kHz? E com a sensibilidade? Use a tabela.

!!! exercicio "Exercício 3.4"
    Calcule a perda em espaço livre a 917 MHz para 5 km e diga qual margem sobra, com Ptx = 14 dBm, antenas de 3 dBi nas duas pontas e sensibilidade de −126 dBm.
