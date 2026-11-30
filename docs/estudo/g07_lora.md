# Gabarito do módulo 7: LoRa

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) 10·log₁₀ 2 = 3,01 dB: +3 dB multiplica a potência por 2. +10 dB = fator 10, por definição.
(b) BW = 125 kHz: −174 + 50,97 = **−123,03 dBm**. A diferença para 500 kHz é 10·log₁₀(4) = **6,02 dB**. Banda menor reduz o ruído e melhora a sensibilidade, ao custo de um tempo no ar maior.
(c) S = −174 + 56,99 + 6 − 15 = **−126,0 dBm**.
(d) O receptor **correlaciona** o sinal com o chirp esperado, somando N amostras de forma coerente: o sinal soma em amplitude e o ruído em potência (D2d). Por isso decodifica com SNR de entrada negativo.

**D2.**
(a) Para n + k ≥ N o índice vale n + k − N. A fase é π(n + k − N)²/N = π(n + k)²/N − 2π(n + k) + πN. O termo −2π(n + k) é múltiplo inteiro de 2π (e^(−j2π(n+k)) = 1) e πN é múltiplo de 2π quando N é par (N = 2^SF, SF ≥ 1). Logo a expressão é igual.
(b) uₖ[n]·u*[n] = exp(jπn²/N)·exp(j2πnk/N)·exp(jπk²/N)·exp(−jπn²/N) = exp(jπk²/N)·exp(j2πnk/N): um tom de frequência k/N ciclos/amostra com fator de fase constante de módulo 1.
(c) X[m] = Σₙ exp(j2πnk/N)·exp(−j2πnm/N) = Σₙ exp(j2πn(k − m)/N). Para m = k, cada termo vale 1 e a soma é N. Para m ≠ k, é uma soma geométrica das raízes N-ésimas da unidade, que vale 0. O pico em m = k revela k: SF bits.
(d) Sinal após o dechirp: amplitude A por amostra, tom coerente: amplitude do pico = N·A, potência N²A². Ruído: soma de N termos independentes de variância σ²: potência Nσ² por *bin*. SNR no *bin* = N²A²/(Nσ²) = N·(A²/σ²) = N·SNR_entrada. Ganho de **N = 2^SF**, ou 10·log₁₀(N) = 3,01·SF dB. A sensibilidade melhora ≈ 2,5 dB por SF (e não 3) porque, com mais símbolos possíveis, o limiar de SNR no *bin* necessário para decidir sobe levemente: da tabela, SNR_min + 3,01·SF vai de 13,6 dB (SF7) a 16,1 dB (SF12).
(e) Tons de *bins* diferentes são ortogonais pelo cálculo de (c). Chirps de SFs diferentes têm inclinações diferentes e correlação cruzada pequena: são **quase** ortogonais (interferência reduzida, não nula).

**D3.**
(a) Tₛ = 2,048 ms; numerador = 1 024 − 40 + 28 + 16 = 1 028; denominador 40; ⌈25,7⌉ = 26; 26·5 = 130; n_carga = 138; T_ar = 150,25 · 2,048 = **307,7 ms**.
(b) Cada 4 bits de dados viram 4 + c bits (código de Hamming). Em blocos de SF palavras codificadas, o intercalador gera 4 + c símbolos de SF bits cada. Por isso o número de símbolos é ⌈bits/(4·SF)⌉·(4 + c).
(c) Tₛ = 2^SF/BW: dobrar BW divide Tₛ por 2 e deixa o número de símbolos igual, logo o tempo cai à metade. Subir um SF dobra Tₛ mas diminui o número de símbolos (cada um carrega mais bits). SF9: 169,2 ms; SF10: 307,7 ms; razão **1,82**.
(d) Taxa efetiva = 128·8/0,3077 = **3 328 bit/s**, menor que Rᵦ = 3 906 bit/s pelo preâmbulo, cabeçalho e CRC.
(e) 1% de 3 600 s = 36 s; 36/0,3077 = **117 pacotes por hora**.

**D4.**
(a) Pᵣ(dBm) = Pₜ + Gₜ + Gᵣ + 20·log₁₀(λ/(4πd)) com λ = c/f. Isso é −20·log₁₀(4πdf/c). Com d em km (10³ m) e f em MHz (10⁶ Hz): 20·log₁₀(4π·10⁹/299 792 458) = 20·log₁₀(41,92) = **32,44**.
(b) Perda máxima = 14 + 2 + 2 − (−126) − 10 = **134 dB**. 20·log₁₀(d) = 134 − 32,44 − 59,25 = 42,3, d = **130,7 km**. É irrealista: supõe espaço livre sem obstáculos, linha de visada e zona de Fresnel livres (o horizonte e a curvatura da Terra limitam).
(c) PL(1 m) = −60 + 59,25 + 32,44 = **31,7 dB**. Alcance = 10^((134 − 31,7)/(10n)): n = 2,7 → **6,2 km**; n = 3 → **2,6 km**; n = 3,5 → **0,84 km**.
(d) Cada perda adicional de 10 dB reduz o alcance por um fator 10^(1/n) (2,2 vezes para n = 3). Antena interna, cabo e conector ruim somam perdas facilmente.
(e) 6 dB = fator 2 em amplitude: FSPL cresce 20·log₁₀(d); dobrar d dá +6,02 dB. Para n = 2, 6 dB de ganho compensa exatamente dobrar a distância.

**D5.**
(a) S = G·e^(−2G); dS/dG = e^(−2G)(1 − 2G) = 0 → G = 0,5; S = 0,5·e^(−1) = 1/(2e) = **0,184**.
(b) G por nó = 0,3077/60 = 0,00513; N = 0,5/0,00513 ≈ **97** nós.
(c) Os atrasos X, Y independentes e uniformes em [0, W]: P(|X − Y| < τ) = 1 − (1 − τ/W)². Com τ = 0,3077 e W = 1,2: **0,447**. Para reduzir: janela W maior, tempo no ar menor (SF mais baixo), ou **suprimir a repetição** se o nó ouvir um vizinho repetindo o mesmo pacote antes de transmitir.
(d) A escuta detecta a atividade que o nó consegue ouvir, mas **nós escondidos** (fora do alcance um do outro, ambos ao alcance do receptor) não percebem o outro e colidem.
(e) Se um sinal é bem mais forte (limiar da ordem de alguns dB, depende do chip e do SF), o demodulador trava nele e ignora o fraco.

**D6.**
(a) A interrupção permite que a CPU durma ou execute outras tarefas e reage no instante exato; o *polling* gasta CPU e energia.
(b) 102,4 µs/307,7 ms = **0,033%**.
(c) O CRC do rádio protege **o enlace** de um salto; o CRC (ou MAC) de cima protege contra erros introduzidos depois da verificação do rádio (memória, *software*) ao longo dos saltos, ponta a ponta.
(d) Sem antena, a potência refletida volta ao amplificador e pode danificá-lo. Potência acima do permitido interfere e é ilegal.

## Reflexão (referência)

1. Mais símbolos distintos por tempo de símbolo mais longo significam mais energia por bit e mais ganho de processamento: alcance cresce, taxa cai.
2. O ruído térmico vem da agitação térmica dos elétrons: potência = kTB, independente da portadora.
3. Banda dobrada deixa passar o dobro de ruído (+3 dB); o tempo de símbolo cai pela metade.
4. Abaixo do ruído significa SNR < 0 dB em potência; ainda decodificável com ganho de processamento. Não decodificável significa SNR abaixo do SNR_min do SF.
5. O desvio de frequência desloca o pico da FFT por um número fixo de *bins* para todo o pacote; o receptor mede no preâmbulo e corrige. **[fato]** (detalhes do chip variam).
6. O deslocamento é linear com o desvio; o preâmbulo tem chirps conhecidos que expõem o deslocamento.
7. O tempo no ar limita quantas transmissões cabem no canal e o consumo de energia.
8. A banda de 500 kHz pode evitar a exigência de salto de frequência em regulamentações; confira o apêndice E (NÃO_VERIFICADO).

## Problemas

**A1.** SF7/BW125: Tₛ = **1,024 ms**, Rₛ = **976,6** símbolos/s, Rᵦ = 7·976,6·0,8 = **5 469 bit/s**. SF12/BW125: **32,768 ms**, **30,52** símbolos/s, **293 bit/s**. SF10/BW500: **2,048 ms**, **488,3**, **3 906 bit/s**.

**A2.** 156/40 → ⌈3,9⌉ = 4; ·5 = 20; n_carga = 28; T_ar = (8 + 4,25 + 28)·32,768 = **1 318,9 ms**.

**A3.** SF7: −174 + 50,97 + 6 − 7,5 = **−124,5 dBm**; SF12: −174 + 50,97 + 6 − 20 = **−137,0 dBm**; diferença 12,5 dB, cerca de 4× em alcance no espaço livre (10^(12,5/20) = 4,2).

**A4.** 0,033%.

**B1.** Resultado esperado: pico em 37 sem ruído. A curva de erro cruza ≈ 1% perto de −7 a −8 dB para SF7 (depende da definição de erro e do número de amostras); o valor tabelado −7,5 dB é um valor típico de folha de dados.

**B2.** O rádio tem prazo curto (10 ms): por taxa monotônica deve ter prioridade maior que a tela. Capacidade: 1/(0,3077 + 0,010) = **3,15 pacotes/s**, mas na prática a carga do canal deve ficar abaixo de G ≈ 0,1 a 0,2.

**B3.** +6 dBi em cada ponta = +12 dB no total = 2² = **4 vezes** o alcance no espaço livre.

**C1.** Tráfego original: 50/300 = 0,167 pacotes/s. Com cada pacote repetido por 10 nós: 0,167·11 = 1,83 pacotes/s; G = 1,83·0,3077 = 0,56; probabilidade de sucesso e^(−2G) = 0,32: **inviável**. Mudanças: (1) suprimir repetições se um vizinho repetir antes (reduz para ~2 repetições: 0,5 pkt/s, G = 0,154, sucesso 0,73); (2) reduzir o SF para 7 (T = 53,8 ms: G ≈ 0,1 com 10 repetições, sucesso 0,82); (3) aumentar o intervalo de envio.

**C2.** Um CRC-16 de grau 16 com termo constante 1 detecta toda rajada de até 16 bits (módulo 3, D5). A camada superior verifica de novo porque o erro pode ocorrer **depois** do CRC do rádio (memória de nós intermediários, defeito de *software*) e porque o CRC não resiste a alterações maliciosas: é o princípio **ponta a ponta**.

## Quiz

1. N = −174 + 10·log₁₀(BW) dBm.
2. S = −174 + 10·log₁₀(BW) + NF + SNR_min.
3. uₖ[n] = exp(jπn²/N)·exp(j2πnk/N)·exp(jπk²/N); após o dechirp resta um tom exp(j2πnk/N) a menos de fase constante.
4. Tₛ = 2^SF/BW; Rₛ = BW/2^SF; Rᵦ = SF·Rₛ·4/(4 + c).
5. T_ar = (n_pre + 4,25 + n_carga)·Tₛ, com n_carga = 8 + max(⌈…⌉·(c + 4), 0).
6. FSPL = 20·log₁₀ d + 20·log₁₀ f + 32,44.
7. S = G·e^(−2G); máximo 1/(2e) ≈ 0,184 em G = 0,5.
8. BUSY: o rádio está ocupado, não envie comando; DIO1: interrupção de eventos (fim de TX, pacote recebido, erro).

**Reconstrução.** SF9/BW250, 64 bytes: Tₛ = 2,048 ms; numerador = 512 − 36 + 44 = 520... (conferir: 8·64 − 4·9 + 28 + 16 = 520); denominador = 36; ⌈14,4⌉ = 15; ·5 = 75; n_carga = 83; T_ar = 95,25·2,048 = **195,1 ms**. Sensibilidade: −174 + 53,98 + 6 − 12,5 = −126,5 dBm; perda máxima = 14 + 4 + 126,5 − 10 = 134,5 dB; alcance (n = 3, PL(1 m) = 31,7 dB) ≈ **2,7 km**.
