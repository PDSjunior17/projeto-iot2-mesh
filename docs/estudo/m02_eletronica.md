# Eletrônica básica e segurança de bancada

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Derivar as leis de Kirchhoff e a lei de Ohm a partir de carga, energia e do modelo do resistor.
2. Projetar um **divisor de tensão** (com e sem carga) e escolher o resistor de um LED.
3. Resolver a carga de um capacitor por uma equação diferencial e obter o tempo para atingir uma fração da tensão final.
4. Estimar a **autonomia** de uma bateria com corrente média, incluindo ciclo de trabalho.
5. Usar um multímetro com segurança (tensão, continuidade, corrente em série) e **verificar uma montagem antes de ligá-la**.
6. Explicar por que 5 V num pino de 3,3 V pode danificar a placa e como evitar.

Critério: acertar 70% dos problemas A e B e montar o projeto seguindo todas as verificações de segurança.

## Pré-requisitos e diagnóstico

Pré-requisito: álgebra do ensino médio e a noção de derivada e integral (apêndice A).

1. Resolva 2x + 3 = 11 e depois 1/R = 1/330 + 1/470.
2. O que é uma derivada? Dê um exemplo físico.
3. Qual é a solução de dy/dt = −y/τ com y(0) = y₀?
4. Quanto é 10 log₁₀(100)?
5. O que significa dizer que um pino é "tolerante a 5 V"?

Se errar a 3, leia o apêndice A (equações diferenciais de primeira ordem).

## Leituras-fonte

- {{ref:ocw6002|aulas de circuitos resistivos e de primeira ordem}}
- {{ref:aac|volume I, "DC circuits": capítulos de lei de Ohm, divisores e Kirchhoff}}
- {{ref:esp32s3ds|capítulo "Electrical Characteristics", limites de tensão e corrente dos pinos}}

## Derivação guiada

**Premissas:** circuitos de parâmetros concentrados (fios sem resistência nem indutância relevantes), baixa frequência, resistor ôhmico. **[modelo]**

### D1. Kirchhoff e Ohm

**Passos demonstrados.**
1. *Lei das correntes (KCL):* a carga elétrica se conserva. Num nó que não acumula carga, a soma das correntes que entram é igual à soma das que saem: Σ I = 0. **[fato]**
2. *Lei das tensões (KVL):* a tensão é uma diferença de potencial; ao percorrer um laço fechado, o trabalho por unidade de carga é nulo (campo conservativo): Σ V = 0 no laço. **[fato]**
3. *Resistor ôhmico:* V = R·I é a **definição** de resistência para materiais em que V e I são proporcionais. **[modelo]**

**Lacunas:**
- (a) Deduza que resistores em série somam (R = R₁ + R₂) usando KCL e KVL.
- (b) Deduza o paralelo 1/R = 1/R₁ + 1/R₂.
- (c) Mostre que a potência dissipada é P = V·I = I²R = V²/R começando pela definição de potência como energia por tempo.

### D2. Divisor de tensão, sem e com carga

**Passos demonstrados.** Dois resistores em série ligados a Vin. Pela KCL a corrente é a mesma: I = Vin/(R₁ + R₂). A tensão sobre R₂ é V₂ = I·R₂ = Vin·R₂/(R₁ + R₂).

**Lacunas:**
- (a) Ligue uma carga R_L em paralelo com R₂. Deduza V₂ = Vin·(R₂‖R_L)/(R₁ + R₂‖R_L), em que ‖ é o paralelo.
- (b) Mostre que, para o erro ser menor que 1%, é preciso R_L ≥ 99·(R₁‖R₂), aproximadamente.
- (c) Conecte isso à entrada de um conversor analógico-digital: o que a impedância de entrada faz com a leitura?

### D3. O capacitor e a constante de tempo

**Passos demonstrados.** Uma fonte Vs alimenta R em série com C. A corrente é I = C·dV/dt (definição de capacitância). Pela KVL: Vs = R·I + V. Substituindo:

```text
RC · dV/dt = Vs − V
```

Separando variáveis: dV/(Vs − V) = dt/(RC).

**Lacunas:**
- (a) Integre dos dois lados com V(0) = 0 e obtenha V(t) = Vs(1 − e^(−t/RC)).
- (b) Calcule o tempo para chegar a 63,2%, a 90% e o tempo de subida de 10% a 90%. Escreva cada um em função de τ = RC.
- (c) Mostre que a energia dissipada no resistor durante a carga é ½CVs², **independente de R**.
- (d) Para o barramento I²C, o tempo de subida de 30% a 70% é t = RC·ln(7/3). Calcule a constante e o R máximo para t ≤ 300 ns com C = 100 pF.

### D4. Energia, carga e autonomia

**Passos demonstrados.** A carga que sai da bateria em um tempo T é Q = ∫ I(t) dt. Para uma corrente que alterna entre I_a (fração d do tempo) e I_s (fração 1 − d), a corrente média é Ī = d·I_a + (1 − d)·I_s. A autonomia ideal é T = C/Ī, com C em mAh e Ī em mA.

**Lacunas:**
- (a) Calcule a autonomia de uma bateria de 1 000 mAh com I_a = 10 mA, d = 10%, I_s = 0,1 mA.
- (b) A energia armazenada é E = V_nom·C. Se um regulador de 85% de eficiência alimenta a carga, como muda o cálculo? Faça a conta em energia e em carga.
- (c) Quanto vale o termo "autodescarga" no modelo e por que ele limita a autonomia de anos?

### D5. Níveis lógicos e proteção

**Lacunas:**
- (a) Defina VIH e VIL e a margem de ruído. Explique por que um sinal de 3,3 V é aceito por uma entrada de 5 V (TTL) só às vezes.
- (b) Um pino de 3,3 V tem diodos de proteção para a alimentação. Se aplicarmos 5 V por um resistor, a corrente pelo diodo é I = (5 − 3,3 − 0,7)/R. Calcule R para limitar a 1 mA.
- (c) Explique por que isso é uma **proteção de emergência**, não um projeto.

## Perguntas de reflexão

1. Por que KCL implica que a corrente é a mesma em todos os elementos em série?
2. Autoexplicação: por que o divisor sem carga é uma boa aproximação só se a carga for muito maior que R₂?
3. Por que a corrente de um LED deve ser limitada por um resistor e não pela tensão da fonte?
4. Por que a energia dissipada na carga de um capacitor não depende de R? Para onde vai a outra metade da energia da fonte?
5. Por que a autonomia calculada é um **limite superior**? Liste três efeitos que a reduzem.
6. Por que se mede corrente **em série** e tensão **em paralelo**? O que acontece se o multímetro estiver no modo de corrente e você medir tensão?
7. Autoexplicação: por que verificar continuidade e curto-circuito **antes** de aplicar energia?
8. O que a "descarga eletrostática" (ESD) faz a um chip e como evitá-la na bancada?

## Exemplo resolvido

**Tarefa:** ligar um LED vermelho a um pino de 3,3 V com corrente de 5 mA. Queda típica do LED: V_f = 2,0 V. **[convenção]** Confira no datasheet do seu LED.

**Passo 1.** Pela KVL: 3,3 = I·R + V_f.
**Passo 2.** R = (3,3 − 2,0)/0,005 = **260 Ω**.
**Passo 3.** Não existe resistor de 260 Ω na série comercial E12; escolhe-se **270 Ω**, que fica acima do valor calculado e, portanto, **protege**.
**Passo 4.** Corrente real: I = 1,3/270 = **4,81 mA**.
**Passo 5.** Potência no resistor: P = I²R ≈ **6,3 mW**, muito abaixo de ¼ W.

**Comentário.** Escolher o valor comercial **maior** é a escolha segura, pois reduz a corrente. Verifique no datasheet do microcontrolador a corrente máxima por pino antes de ligar; use sempre poucos mA.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Um divisor para ler uma bateria de 4,2 V com entrada máxima de 3,3 V usa R₁ = 100 kΩ e R₂ = 100 kΩ. Qual a tensão lida? Qual o erro se a entrada do conversor tem 1 MΩ?
- **A2** [GUIADO] R = 10 kΩ e C = 100 nF. Calcule τ, o tempo para 90% e o tempo de subida de 10% a 90%.
- **A3** [GUIADO] Uma bateria de 1 000 mAh alimenta uma carga que consome 10 mA por 10% do tempo e 0,1 mA no resto. Calcule a autonomia ideal em horas e em dias.
- **A4** [GUIADO] Intercalado (módulo 1): você tem 16 trechos de cabo em série e sabe que um está interrompido. Use **bisseção** com o multímetro em continuidade e diga o número máximo de medidas; relacione com `git bisect`.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Projete um divisor 5 V → 3,3 V para um sinal lento com R₂ = 2 kΩ. Calcule R₁, a corrente consumida e o erro ao ligar uma entrada de 10 kΩ. Calcule o tempo de subida de 10% a 90% com 20 pF de capacitância de entrada e estime até que frequência o divisor é aceitável se o tempo de subida deve ficar abaixo de 10% do período.
- **B2** [EXPLORADOR] Dimensione os resistores de *pull-up* de um barramento I²C de 400 kHz com 100 pF, exigindo tempo de subida ≤ 300 ns e corrente de baixa ≤ 3 mA a 3,3 V. Encontre a faixa de R viável.
- **B3** [SEM CONSULTA] Sem calculadora, estime a potência de rádio de 22 dBm em mW e a potência elétrica consumida se a eficiência do amplificador for 40%.

**Nível C (desafio)**

- **C1** Escreva o **orçamento de energia** de um nó que alterna 1 s de transmissão a 120 mA, 5 s de recepção a 15 mA e 24 s de sono profundo a 0,02 mA, a cada 30 s. Calcule a corrente média e a autonomia com 2 000 mAh e eficiência de 85%. Proponha duas mudanças que dobrem a autonomia.
- **C2** Mostre que um divisor com carga é equivalente a um divisor sem carga alimentado por uma fonte de Thévenin; calcule V_th e R_th de um divisor 100 kΩ / 100 kΩ e explique o que isso diz sobre a escolha dos resistores para um ADC.

## Simulador (especificação)

**Pergunta:** como tensões e correntes evoluem em circuitos RC e como a autonomia depende do ciclo de trabalho?

**Modelo.** (1) Carga/descarga RC por integração numérica de RC·dV/dt = Vs − V (Euler) comparada com a solução analítica; (2) divisor com carga; (3) bateria com perfil de corrente por estados e descarga linear em carga.

**Hipóteses:** componentes ideais, temperatura constante, bateria sem queda de tensão com a carga.

**Parâmetros e faixas:** R de 100 Ω a 1 MΩ, C de 1 pF a 1 mF, passo Δt de τ/1000 a τ/5.

**Saídas:** curvas V(t), erro máximo entre Euler e analítica, corrente média e autonomia.

**Testes de validação obrigatórios:**
1. Com Δt → 0 o erro de Euler → 0 (ordem 1: reduzir Δt pela metade reduz o erro máximo aproximadamente pela metade).
2. V(τ) ≈ 0,632·Vs.
3. Casos-limite: R → 0 (carga instantânea), C → 0.
4. Conservação: energia da fonte = energia no capacitor + energia dissipada (diferença menor que 0,1%).
5. Autonomia com d = 0 igual a C/I_s; com d = 1, C/I_a.

**Experimentos:** preveja a autonomia do exemplo e compare; dobre o ciclo de trabalho e preveja o efeito antes de simular; use Δt = τ/5 e veja a instabilidade do erro.

**Limitações:** sem efeitos não lineares (Peukert, queda de tensão da bateria, regulador real).

## Projeto

**Modo:** [GUIADO].

**Objetivo:** montar e **medir** três circuitos numa placa de montagem alimentada pelo pino de 3,3 V da placa de desenvolvimento: (1) LED com resistor, (2) divisor de tensão com potenciômetro lido por multímetro, (3) circuito RC com chave.

**Restrições:** apenas 3,3 V; sem soldar componentes ao módulo; resistores ≥ 220 Ω para LEDs.

**Critérios de aceitação:**
1. Corrente do LED medida em série entre 3 e 6 mA e igual ao valor calculado com erro ≤ 15%.
2. Tensão do divisor medida concorda com a fórmula (erro ≤ 5%), com e sem carga.
3. Tempo de subida do RC estimado com cronômetro de vídeo coerente com RC·ln 9 (tolerância ampla, compatível com C de 20%).
4. Antes de ligar, as verificações da lista de segurança foram feitas e anotadas.

**Marcos testáveis:** M1 continuidade e ausência de curto; M2 LED; M3 divisor; M4 RC.

**Lista de segurança antes de ligar:** (1) USB desligado; (2) continuidade entre 3V3 e GND **ausente** (sem curto); (3) polaridade correta; (4) nenhum pino de dado recebe mais de 3,3 V; (5) antena conectada, se houver rádio.

**Riscos:** curto-circuito, bateria, ESD. **Não use** bateria LiPo neste projeto.

**Rubrica:** 0 a 2 por critério.

**Retrospectiva:** qual medida surpreendeu? Que erro de leitura apareceu e por quê?

**Extensão "troque uma peça sem consulta":** troque o LED por outra cor e refaça o cálculo do resistor.

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:ngspice|simulador de circuitos ngspice}} | simula o circuito por modelos de componentes, em vez de uma conta à mão | comparar a sua solução analítica com a simulação | [EXPLORADOR] simule o RC e compare com a sua fórmula |
| {{ref:rpipico|Raspberry Pi Pico}} | outra família de microcontroladores, também de 3,3 V | os limites elétricos mudam por placa: leia sempre o datasheet | [SEM CONSULTA] liste três limites a conferir em qualquer placa nova |
| Placas de 5 V (família Arduino clássica) | lógica de 5 V | por que "ligar direto" funciona numa e queima a outra | [EXPLORADOR] projete o divisor ou o conversor de nível para ligar um sensor de 5 V |

## Verificação sem consulta

**Quiz:**

1. Enuncie KCL e KVL e a origem física de cada uma.
2. Fórmula do divisor sem e com carga.
3. Solução da carga do RC e o valor de τ.
4. Como se calcula a corrente média de uma carga com ciclo de trabalho?
5. Por que o resistor do LED é arredondado para cima?
6. Em que modo do multímetro se verifica um curto antes de ligar?
7. O que é um pino tolerante a 5 V?
8. Quanto é 22 dBm em mW?

**Tarefa de reconstrução:** com o texto fechado, desenhe um circuito para ler a tensão de uma bateria de 4,2 V com um ADC de 3,3 V, escolha os resistores, calcule o erro por carga e a corrente consumida.

## Registro

| Campo | Valor |
|---|---|
| Nível A: acertos / total | |
| Nível B: acertos / total | |
| Nível C: acertos / total | |
| Diagnóstico: acertos / 5 | |
| Tempo gasto (horas) | |
| Bloqueios principais | |
| Dívida cognitiva | |

Lembre-se do checklist de verificação humana da apresentação.

## Dicas em três níveis

!!! dica1 "Nível 1: conceito"
    A1: um divisor de tensão. A4: dividir o problema ao meio a cada medida. B2: o tempo de subida e a corrente de baixa dão **duas desigualdades** sobre R. C1: corrente média ponderada pelo tempo.

!!! dica2 "Nível 2: estratégia"
    A1: calcule V₂ sem carga; depois troque R₂ por R₂‖R_L. B2: de t = 0,8473·R·C tire o R máximo; de I = V/R na baixa tire o R mínimo. C1: some cargas por estado e divida pelo período.

!!! dica3 "Nível 3: primeiro passo"
    A1: V = 4,2 · 100k/(100k + 100k). A4: meça entre o início e o trecho 8. B2: R_max = 300 ns/(0,8473 · 100 pF).

## Referências

- {{ref:ocw6002}}
- {{ref:aac}}
- {{ref:esp32s3ds|limites elétricos}}
- {{ref:ngspice}}
- {{ref:rpipico}}
