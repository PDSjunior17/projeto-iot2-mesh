# Gabarito do módulo 2: Eletrônica básica

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) Em série a corrente é a mesma (KCL no nó entre eles, sem acúmulo de carga): I. KVL no laço: Vs = V₁ + V₂ = I·R₁ + I·R₂ = I(R₁ + R₂). Logo R = R₁ + R₂.
(b) Em paralelo a tensão é a mesma V. KCL no nó: I = I₁ + I₂ = V/R₁ + V/R₂ = V(1/R₁ + 1/R₂). Como I = V/R, 1/R = 1/R₁ + 1/R₂.
(c) Potência é energia por tempo: P = dE/dt = (dE/dq)(dq/dt) = V·I. Com V = IR: P = I²R = V²/R.

**D2.**
(a) Para o resistor R₂ ligado em paralelo com R_L, o equivalente é R₂‖R_L = R₂R_L/(R₂ + R_L). Substitui-se R₂ pelo equivalente na fórmula do divisor.
(b) Pelo equivalente de Thévenin (veja C2 abaixo): V_carga = V_th · R_L/(R_L + R_th), com V_th = Vin R₂/(R₁ + R₂) e R_th = R₁‖R₂. Erro < 1% quando R_L/(R_L + R_th) ≥ 0,99, ou seja, **R_L ≥ 99·R_th**.
(c) A entrada do ADC é uma carga R_L (e um capacitor de amostragem). Se a fonte do sinal tem impedância alta, a leitura cai e a amostragem fica lenta. Use R_th baixo ou um capacitor em paralelo.

**D3.**
(a) ∫ dV/(Vs − V) = −ln(Vs − V) + k. Aplicando V(0) = 0: −ln((Vs − V)/Vs) = t/RC, logo V = Vs(1 − e^(−t/RC)).
(b) 63,2% em t = τ. 90% em t = τ ln 10 = **2,303 τ**. De 10% a 90%: τ(ln 10 − ln(10/9)) = τ ln 9 = **2,197 τ**.
(c) Energia fornecida pela fonte: Vs·Q = Vs·(C·Vs) = CVs². No capacitor ficam ½CVs². Dissipado: ∫ I²R dt com I = (Vs/R)e^(−t/τ) → (Vs²/R)·(τ/2) = ½CVs². Independente de R.
(d) t = RC·ln(7/3) = **0,8473·RC**. R_max = 300 ns/(0,8473 · 100 pF) = **3,54 kΩ**.

**D4.**
(a) Ī = 0,1·10 + 0,9·0,1 = 1,09 mA. T = 1 000/1,09 = **917 h = 38,2 dias**.
(b) E = 3,7 V·1 Ah = 3,7 Wh; com 85% restam 3,145 Wh úteis. Em carga: a corrente da bateria é aproximadamente Ī/η (se a tensão for a mesma); com Ī = 1,09 mA e η = 0,85, I_bat ≈ 1,28 mA e T ≈ 780 h. **[modelo]** A relação exata depende do tipo de regulador (linear: a corrente é a mesma; chaveado: a razão de potências).
(c) Autodescarga é uma perda mesmo sem carga (alguns % ao mês): ela define um teto de autonomia que não se vence com sono profundo.

**D5.**
(a) VIH é a menor tensão que a entrada reconhece como alta; VIL a maior reconhecida como baixa. Margem de ruído alta: NM_H = VOH − VIH. Uma saída de 3,3 V com VOH ≈ 3,3 V excede o VIH = 2,0 V de uma entrada TTL de 5 V, mas **não** o VIH = 0,7·5 V = 3,5 V de uma entrada CMOS de 5 V: por isso "às vezes".
(b) R = (5 − 3,3 − 0,7)/0,001 = **1 kΩ**.
(c) A corrente depende dos diodos, da sequência de alimentação e das tolerâncias; o fabricante só garante o funcionamento dentro dos limites do datasheet.

## Reflexão (referência)

1. KCL: sem acúmulo de carga no nó entre dois elementos em série, o que entra sai.
2. O divisor sem carga assume corrente zero na saída; com carga, a corrente desviada altera a tensão. Só é boa aproximação se R_L ≫ R₂ (e R_th).
3. O LED não é ôhmico: pequenas mudanças na tensão causam grandes mudanças na corrente. O resistor dá a regra de corrente.
4. Metade da energia da fonte fica no capacitor; a outra metade vira calor no resistor, por mais baixo que seja R (correntes maiores durante menos tempo).
5. Efeitos: queda da tensão da bateria com a carga, eficiência do regulador, autodescarga, temperatura, envelhecimento.
6. Corrente é fluxo que atravessa o ponto, então o instrumento entra no caminho; tensão é diferença entre dois pontos. No modo de corrente a resistência do aparelho é baixíssima: medir tensão faz um curto-circuito e pode queimar o fusível ou o circuito.
7. Porque um curto descoberto depois de ligar já danifica a placa ou a bateria.
8. A descarga eletrostática injeta pulsos de alta tensão que rompem óxidos; use pulseira ou toque num metal aterrado e guarde as placas em embalagem antiestática.

## Problemas

**A1.** V₂ = 4,2·100k/200k = **2,1 V**. Com R_L = 1 MΩ: R₂‖R_L = 90,91 kΩ, V = 4,2·90,91/190,91 = **2,000 V**; erro = 4,8%.

**A2.** τ = 10 kΩ·100 nF = **1 ms**; 90% em **2,30 ms**; 10% a 90% em **2,20 ms**.

**A3.** Ī = 1,09 mA; T = **917 h** = **38,2 dias**.

**A4.** ⌈log₂ 16⌉ = **4** medidas, como `git bisect`: cada medida elimina metade dos trechos.

**B1.** R₁ = R₂(Vin/Vout − 1) = 2k·(5/3,3 − 1) = 1,03 kΩ; adote **1,0 kΩ** (Vout = 3,33 V; ou 1,2 kΩ para 3,125 V). Corrente: 5/3k = 1,67 mA. Com carga de 10 kΩ: R₂‖R_L = 1,667k, V = 5·1,667/2,667 = **3,125 V** (erro de −6,3%). Tempo de subida com 20 pF: R_th = 1k‖2k = 667 Ω, τ = 13,3 ns, t_r = 2,197τ = **29,3 ns**. Para t_r ≤ 10% do período, T ≥ 293 ns e **f ≤ 3,4 MHz**.

**B2.** Subida: R ≤ 3,54 kΩ. Baixa: com V_OL máximo de 0,4 V e 3 mA, R ≥ (3,3 − 0,4)/0,003 = **967 Ω**. Faixa viável: **0,97 kΩ a 3,54 kΩ**; 2,2 kΩ é uma escolha comum. **[convenção]** (confira os limites na especificação do I²C e no datasheet).

**B3.** 22 dBm = 20 dBm (100 mW) + 2 dB (×1,6) ≈ **160 mW** (valor exato 158 mW). Potência elétrica ≈ 158/0,4 ≈ **0,4 W**.

**C1.** Carga por período: 120·1 + 15·5 + 0,02·24 = 195,48 mA·s; corrente média = 6,52 mA. Com η = 0,85: T = 2 000·0,85/6,52 ≈ **261 h ≈ 10,9 dias**. A transmissão responde por 61% da carga. Duas mudanças: transmitir a cada 60 s em vez de 30 s (reduz muito a média); reduzir o tempo de recepção com escuta programada ou pacotes mais curtos. Outras respostas são aceitas se justificadas por conta.

**C2.** Tensão aberta V_th = Vin·R₂/(R₁ + R₂) e resistência vista R_th = R₁‖R₂. Para 100k/100k com 4,2 V: V_th = 2,1 V, R_th = 50 kΩ. Para erro < 1%: R_L ≥ 99·50k ≈ 4,95 MΩ, que o ADC não tem; então usam-se resistores menores (por exemplo 10k/10k, R_th = 5k) ou um capacitor em paralelo com R₂, trocando consumo por exatidão.

## Quiz

1. KCL: Σ I = 0 no nó (conservação da carga). KVL: Σ V = 0 no laço (campo conservativo).
2. Sem carga: V₂ = Vin R₂/(R₁ + R₂). Com carga: troque R₂ por R₂‖R_L.
3. V = Vs(1 − e^(−t/RC)); τ = RC.
4. Ī = d·I_a + (1 − d)·I_s.
5. Um resistor maior reduz a corrente, que é o lado seguro.
6. Continuidade (ou resistência).
7. Pino cuja especificação aceita 5 V sem dano.
8. ≈ 158 mW.

**Reconstrução.** Divisor 100k/100k lê 2,1 V; com ADC de 1 MΩ lê 2,00 V (erro 4,8%); corrente 21 µA. Para erro menor, use 10k/10k (R_th = 5 kΩ, erro de 0,5% com 1 MΩ, corrente 210 µA).
