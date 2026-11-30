# JavaScript, HTML, SVG e o painel de dados

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Estruturar uma página com HTML, CSS e módulos JavaScript, e reagir a eventos e a respostas assíncronas (`fetch`, `async`/`await`).
2. Desenhar gráficos em **SVG** com transformações lineares entre dados e pixels, e escolher os **marcadores do eixo** (*nice ticks*).
3. Derivar e implementar estatísticas de fluxo: média, variância (Welford), média móvel, média exponencial, **regressão linear**, escore z e limites com **histerese**.
4. Reduzir o custo de desenhar muitos pontos (decimação) e manter a página fluida.
5. Evitar falhas de segurança do lado do cliente (XSS) e entender o que é e o que não é segredo em uma página.
6. Projetar um painel **configurável** (blocos descritos por dados), validar a configuração e ligá-lo aos dados do Firestore.

Critério: 70% dos problemas A e B; projeto com testes das funções puras e gráfico correto.

## Pré-requisitos e diagnóstico

Módulos 3, 13, 15 e 16.

1. O que é uma função afim y = a·x + b?
2. O que é o DOM?
3. O que é um evento do navegador?
4. O que a média e o desvio padrão medem?
5. Qual a diferença entre `==` e `===` em JavaScript?

## Leituras-fonte

- {{ref:mdn_js|a linguagem}}, {{ref:mdn_dom|DOM}}, {{ref:mdn_fetch|`fetch`}}, {{ref:mdn_modules|módulos}}, {{ref:mdn_svg|SVG}}
- {{ref:wiki_ls|regressão linear simples}}, {{ref:wiki_welford|algoritmo de Welford}}
- {{ref:owasp_xss|XSS}}, {{ref:d3|D3.js}}, {{ref:chartjs|Chart.js}}

## Derivação guiada

**Premissas:** a página roda em um navegador moderno; os dados chegam como números em vetores; o usuário é autenticado e autorizado por regras do servidor (módulo 16). **[modelo]**

### D1. Do dado ao pixel

**Passos demonstrados.** Em SVG o eixo y cresce **para baixo**. Para um gráfico de altura H com valores em [min, max], a posição de um valor v é

```text
y(v) = H − (v − min) / (max − min) · H
```

e a inversa (para saber que valor o mouse indica) é v(y) = min + (H − y)/H · (max − min). O mesmo vale em x para o tempo. Uma transformação afim com dois parâmetros (escala e deslocamento) resolve ambos.

**Lacunas:**
- (a) Calcule y(25) para min = 10, max = 30, H = 200.
- (b) Deduza a inversa a partir de y(v) e confira com o valor anterior.
- (c) Que acontece quando max = min (série constante)? Proponha uma regra para evitar a divisão por zero.
- (d) Por que o gráfico com margens usa duas áreas (a total e a de desenho) e como o mapeamento muda?
- (e) Desenhe o caminho SVG de uma série (`M x0 y0 L x1 y1 …`) e trate lacunas nos dados (interrompa a linha onde faltam leituras por mais que um limite).

### D2. Marcadores do eixo (*nice ticks*)

**Passos demonstrados.** Para um intervalo [a, b] e cerca de n marcadores, calcula-se o passo bruto s = (b − a)/n; sua ordem de grandeza m = 10^⌊log₁₀ s⌋; a fração f = s/m; escolhe-se o passo "bonito" entre {1, 2, 5, 10}·m mais próximo de f; os marcadores vão do múltiplo do passo ≤ a ao múltiplo ≥ b.

**Lacunas:**
- (a) Aplique ao intervalo [0,3; 97,2] com n = 5. Escreva os marcadores.
- (b) Por que os passos 1, 2, 5 e 10? (divisores confortáveis da base 10)
- (c) Aplique ao intervalo de temperatura [21,3; 24,8] com n = 5.
- (d) Para o eixo de tempo, que "passos bonitos" (1 min, 5 min, 15 min, 1 h, 6 h, 1 dia) você usaria?

### D3. Estatísticas em fluxo

**Passos demonstrados.** *Média incremental:* μₖ = μₖ₋₁ + (xₖ − μₖ₋₁)/k. *Variância* pelo algoritmo de Welford: define-se M₂ₖ = M₂ₖ₋₁ + (xₖ − μₖ₋₁)(xₖ − μₖ); então σ² = M₂ₙ/n (populacional) ou M₂ₙ/(n−1) (amostral). *Média móvel simples* de janela w: média dos últimos w valores. *Média exponencial*: eₖ = α·xₖ + (1 − α)·eₖ₋₁.

**Regressão linear simples:** queremos reta ŷ = a + b·x que minimize S = Σ(yᵢ − a − b·xᵢ)². Igualando as derivadas parciais a zero (**equações normais**): Σ(yᵢ − a − b·xᵢ) = 0 e Σ xᵢ(yᵢ − a − b·xᵢ) = 0.

**Lacunas:**
- (a) Deduza que b = (nΣxy − ΣxΣy)/(nΣx² − (Σx)²) e a = ȳ − b·x̄.
- (b) Aplique a x = [0,1,2,3,4], y = [1,3,2,5,4] e verifique que a soma dos resíduos é zero.
- (c) Deduza a recorrência de Welford para a média e mostre por que ela evita a perda de precisão da fórmula "média dos quadrados menos quadrado da média" quando a média é grande.
- (d) Calcule média, variância populacional e desvio de [2, 4, 4, 4, 5, 5, 7, 9] por Welford.
- (e) Escore z: z = (x − μ)/σ. Para z > 3, um valor é "anômalo" sob o modelo gaussiano. Qual a fração esperada de valores com |z| > 3?
- (f) Histerese: alerta liga acima de 30 e só desliga abaixo de 28. Descreva a máquina de estados e mostre como evita o "pisca-pisca" com ruído.
- (g) Como uma **tendência** (inclinação b por hora) é usada para alertas ("a temperatura sobe mais de 2 °C por hora")?

### D4. Desempenho do gráfico

**Passos demonstrados.** Desenhar n pontos tem custo O(n) no navegador. Para mostrar 86 400 pontos (1 dia a 1 Hz) em 800 pixels de largura, a **decimação por mínimo e máximo** divide o eixo em 800 baldes e guarda, em cada, os valores mínimo e máximo: 1 600 pontos preservam picos e vales.

**Lacunas:**
- (a) Por que média por balde apaga picos, e por que o mínimo/máximo os preserva?
- (b) Estime o custo de 86 400 pontos contra 1 600 (razão) e o tempo de um quadro.
- (c) Como usar `requestAnimationFrame` para agrupar atualizações e evitar redesenhar a cada dado?
- (d) O que muda se o painel receber dados em tempo real (uma assinatura do Firestore)?

### D5. Segurança no navegador

**Passos demonstrados.** XSS ocorre quando dados do usuário são inseridos como HTML. `elemento.innerHTML = dado` interpreta tags; `elemento.textContent = dado` trata como texto. Uma leitura com nome `<img src=x onerror=alert(1)>` executa código se for inserida por `innerHTML`.

**Lacunas:**
- (a) Mostre os dois modos e a diferença na tela.
- (b) O que é uma política de segurança de conteúdo (CSP) e por que ela reduz o dano de um XSS?
- (c) O que pode ser colocado em um arquivo de configuração público do site (`apiKey`, `projectId`) e o que **nunca** pode (chaves de serviço, senhas)?
- (d) Por que esconder botões na interface **não** é controle de acesso?

### D6. Painel configurável por dados

**Passos demonstrados.** Um bloco é um objeto JSON descritivo: `{titulo, estacao, grandeza, exibicao, periodo, analise, params}`. A página tem um **registro** de renderizadores: `exibicao → função(bloco, dados) → elemento`. Validar a configuração antes de usá-la evita falhas: tipos, faixas e valores permitidos. As análises são funções puras `(série, params) → resultado`, fáceis de testar.

**Lacunas:**
- (a) Escreva o **esquema** de um bloco (campos, tipos, valores permitidos) e a função de validação com mensagens de erro úteis.
- (b) Projete as análises iniciais: último valor, média, mínimo, máximo, tendência (D3), limite com histerese. Para cada uma: entrada, saída, caso-limite.
- (c) Dois blocos da mesma estação e período devem compartilhar uma só consulta ao banco. Descreva o mecanismo (cache por chave estação + período).
- (d) Como persistir os blocos por usuário (Firestore) com regras de dono, e como carregar na abertura?

## Perguntas de reflexão

1. Por que funções puras (sem DOM) facilitam testes e reuso entre página e servidor?
2. Autoexplicação: por que o eixo y de SVG para baixo exige o "H −" na fórmula?
3. Por que `async`/`await` mantém a página responsiva enquanto espera a rede?
4. Autoexplicação: por que a regressão linear minimiza a soma dos **quadrados** dos resíduos e não dos valores absolutos?
5. O que um **z alto** diz e o que não diz (causa)?
6. Por que decimar não é "perder dados" se o gráfico serve a olhos humanos?
7. Que riscos há em carregar bibliotecas de CDN e como fixar versões e integridade?
8. Por que um painel "vazio com botão +" favorece o usuário e que validações ele exige?

## Exemplo resolvido

**Tarefa:** desenhar uma série de temperatura em um SVG de 600 × 200 pixels e marcar a tendência.

1. Dados: 5 leituras, v = [21,0; 21,8; 21,5; 22,4; 22,1], tempos 0 a 4 horas.
2. Escalas: min = 21,0, max = 22,4, H = 200: y(22,4) = 0; y(21,0) = 200; y(21,8) = 200 − (0,8/1,4)·200 = 85,7.
3. x para o tempo: x(t) = t/4 · 600.
4. Regressão: Σx = 10, Σy = 108,8, Σxy = 0 + 21,8 + 43,0 + 67,2 + 88,4 = 220,4, Σx² = 30; b = (5·220,4 − 10·108,8)/(5·30 − 100) = (1 102 − 1 088)/50 = **0,28 °C/h**; a = (108,8 − 2,8)/5 = 21,2.
5. Reta: de (0; 21,2) a (4; 22,32). Em pixels, de y = 200 − (0,2/1,4)·200 = 171,4 a y = 200 − (1,32/1,4)·200 = 11,4.

**Comentário.** O mapeamento linear transforma qualquer escala em pixels; a reta de tendência é calculada em unidades de dados e só depois convertida.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule y(v) para v = 10, 17,5, 25 e 30 com min = 10, max = 30, H = 200; e a inversa de y = 50.
- **A2** [GUIADO] Escolha marcadores para [0,3; 97,2] e [21,3; 24,8] com n = 5 e n = 8.
- **A3** [GUIADO] Aplique Welford a [10, 12, 11, 15, 14] e calcule a média móvel de janela 3 e a exponencial com α = 0,3.
- **A4** [GUIADO] **Intercalado (módulo 3):** escreva a função de média móvel de janela fixa usando um **buffer circular** sem alocação, e compare com recalcular a soma a cada passo.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Implemente a regressão linear, a média e o desvio incrementais e os marcadores do eixo como funções puras e escreva testes (incluindo os casos-limite max = min, série vazia, um ponto).
- **B2** [EXPLORADOR] **Intercalado (módulo 16):** implemente a decimação por mínimo e máximo e meça o tempo de desenho com 86 400 pontos contra os decimados; mostre que os picos são preservados.
- **B3** [SEM CONSULTA] Descreva, sem consultar, uma máquina de estados de histerese e dê uma sequência de leituras em que um limite simples dispara 6 vezes e a histerese, 2.

**Nível C (desafio)**

- **C1** Projete o editor de blocos (botão +): formulário, validação, pré-visualização, persistência por usuário e remoção; liste os estados de erro (estação sem dados, grandeza inexistente, cota esgotada) e a mensagem de cada.
- **C2** **Intercalado (módulo 7):** use a regressão para ajustar o expoente de perda de percurso (log-distância) a medidas de RSSI contra distância (módulo 7, projeto) e mostre o gráfico com a reta e os resíduos.

## Simulador (especificação)

**Pergunta:** como funções de análise e de desenho se comportam com ruído, falhas e muitos pontos?

**Modelo.** Um gerador de séries (tendência + ciclo diário + ruído gaussiano + falhas e picos) e um conjunto de funções puras: escalas, marcadores, estatísticas, decimação, regressão, histerese.

**Hipóteses:** ruído gaussiano branco (versão 1); amostragem uniforme (versão 1), irregular (versão 2).

**Parâmetros:** n, ruído, taxa de falhas, inclinação, limites.

**Saídas:** valores calculados, erro contra o valor verdadeiro conhecido, tempo.

**Testes de validação obrigatórios:**
1. O exemplo resolvido produz b = 0,28 e a = 21,2.
2. Welford coincide com o cálculo em duas passagens (erro < 10⁻⁹) em séries de média 10⁶ e variância pequena.
3. A decimação preserva o mínimo e o máximo globais e de cada balde.
4. Marcadores de [0,3; 97,2] com n = 5 são 0, 20, 40, 60, 80, 100.
5. A histerese gera menos transições que o limite simples em sinal ruidoso.

**Experimentos:** preveja a inclinação estimada com ruído crescente; simule 1 000 vezes e trace o erro.

**Limitações:** sem efeitos de cache do navegador e sem rede real.

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** um painel estático com botão "+" que cria blocos configuráveis (último valor, gráfico, tendência, limite) a partir de dados do Firestore (ou de dados simulados), persistindo os blocos por usuário.

**Restrições:** JavaScript puro e SVG (sem biblioteca de gráficos); funções de análise puras e testadas; nada de `innerHTML` com dados; modo de demonstração sem login.

**Critérios de aceitação:**
1. Um bloco criado aparece com os dados corretos; a tendência confere com o cálculo manual do exemplo (±0,001).
2. Configurações inválidas são recusadas com mensagem clara (teste com 6 casos).
3. Dois blocos da mesma estação fazem **uma** consulta (meça a contagem).
4. 86 400 pontos desenham em < 100 ms por decimação.
5. Um dado malicioso como nome de estação não executa código (teste XSS).

**Marcos:** M1 escalas e marcadores; M2 gráfico; M3 análises; M4 blocos e persistência; M5 segurança e desempenho.

**Limite de tempo por bloqueio:** 45 minutos.

**Escada de dicas:** (1) escreva primeiro as funções puras e os testes; (2) valide o bloco antes de renderizar; (3) use o modo de demonstração para não depender da rede.

**Riscos e segurança:** regras abertas expõem dados; nunca publique chaves de serviço.

**Debrief:** que análise foi mais difícil de tornar pura? Que erro de escala você cometeu?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:chartjs|Chart.js}} | biblioteca pronta de gráficos em canvas | produtividade contra controle e tamanho da página | [EXPLORADOR] refaça o gráfico e compare o tamanho do código e o desempenho |
| {{ref:d3|D3.js}} | biblioteca de escalas e formas, base para visualizações sob medida | as escalas e *ticks* que você escreveu | [EXPLORADOR] compare a sua função de marcadores com a do D3 |
| Grafana | painel configurável por usuário sobre bancos de séries e muitos provedores | como o "botão +" de painéis foi resolvido em um produto maduro | [SEM CONSULTA] liste os recursos que o seu painel não terá |
| Planilha com gráficos | os dados e as fórmulas na mesma ferramenta | validar suas estatísticas contra funções de planilha | [EXPLORADOR] compare regressão e média móvel com as da planilha |

Detalhes de Grafana e outras ferramentas devem ser conferidos nas páginas oficiais antes de afirmar.

## Verificação sem consulta

**Quiz:**

1. Fórmula do mapeamento de dado a pixel em SVG.
2. Algoritmo dos marcadores.
3. Recorrência de Welford.
4. Equações normais da regressão e suas soluções.
5. Decimação por mínimo e máximo.
6. `innerHTML` contra `textContent`.
7. O que é histerese?
8. Quais itens da configuração do site são públicos?

**Tarefa de reconstrução:** sem consultar, calcule a reta de tendência de [3, 5, 4, 7, 8] em x = 0 a 4 e converta seus dois pontos extremos para pixels em um SVG de altura 100 com min = 3 e max = 8.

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
    A1: função afim com y invertido. A2: passo bonito entre 1, 2, 5, 10. B1: funções puras. C2: o expoente é a inclinação, em unidades de 10·n.

!!! dica2 "Nível 2: estratégia"
    A3: atualize μ e M₂ a cada valor. B2: baldes de largura fixa e dois valores por balde. B3: dois limites diferentes.

!!! dica3 "Nível 3: primeiro passo"
    A1: y(10) = 200; y(30) = 0. A3: μ₁ = 10; d = x₂ − μ₁.

## Referências

- {{ref:mdn_js}}
- {{ref:mdn_dom}}
- {{ref:mdn_fetch}}
- {{ref:mdn_modules}}
- {{ref:mdn_svg}}
- {{ref:wiki_ls}}
- {{ref:wiki_welford}}
- {{ref:owasp_xss}}
- {{ref:d3}}
- {{ref:chartjs}}
