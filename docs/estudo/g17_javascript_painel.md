# Gabarito do módulo 17: JavaScript e o painel

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare. Os números foram recalculados por programa.

## Derivação guiada

**D1.**
(a) y(25) = 200 − (15/20)·200 = **50**.
(b) De y = H − (v − min)/(max − min)·H: (v − min) = (H − y)/H·(max − min), logo v = min + (H − y)/H·(max − min). Para y = 50: v = 10 + (150/200)·20 = **25** ✓.
(c) Divisão por zero. Regra: se max = min, expanda o intervalo (por exemplo, ±1 ou ±5% do valor) para desenhar uma linha central.
(d) A área total contém margens e rótulos; a área de desenho é a total menos as margens; as escalas mapeiam os dados para a área de desenho e depois se desloca pelas margens.
(e) `M x0 y0 L x1 y1 L x2 y2 …`; onde a diferença entre tempos consecutivos passa de um limite, recomece com `M` em vez de `L`, para não ligar pontos separados por uma falha.

**D2.**
(a) s = 96,9/5 = 19,38; m = 10; f = 1,938 → passo bonito 2·10 = **20**; marcadores: **0, 20, 40, 60, 80, 100**.
(b) 1, 2, 5, 10 dividem potências de 10 de modo a gerar marcadores fáceis de ler (múltiplos de 1, 2, 5).
(c) s = 0,7; m = 0,1; f = 7 → entre {1, 2, 5, 10} o mais próximo de 7 é 5 (distância 2) → passo **0,5**: 21,0; 21,5; 22,0; 22,5; 23,0; 23,5; 24,0; 24,5; 25,0. Algoritmos que "arredondam para cima" escolheriam 10 (passo 1,0): variações aceitáveis.
(d) Por exemplo: 1, 5, 15 e 30 minutos; 1, 3, 6 e 12 horas; 1 dia; 1 semana.

**D3.**
(a) ∂S/∂a = −2Σ(y − a − bx) = 0 ⇒ Σy = na + bΣx. ∂S/∂b = −2Σx(y − a − bx) = 0 ⇒ Σxy = aΣx + bΣx². Da primeira, a = ȳ − b·x̄. Substituindo na segunda: b = (nΣxy − ΣxΣy)/(nΣx² − (Σx)²).
(b) Σx = 10, Σy = 15, Σxy = 38, Σx² = 30: b = (190 − 150)/50 = **0,8**; a = (15 − 8)/5 = **1,4**. Resíduos: −0,4; 0,8; −1,0; 1,2; −0,6; soma **0** (a primeira equação normal).
(c) μₖ = μₖ₋₁ + (xₖ − μₖ₋₁)/k. Para M₂ₖ = Σ(xᵢ − μₖ)², vale M₂ₖ = M₂ₖ₋₁ + (xₖ − μₖ₋₁)(xₖ − μₖ). A fórmula "média dos quadrados − quadrado da média" subtrai dois números enormes e quase iguais quando a média é grande, perdendo dígitos significativos (cancelamento); Welford trabalha com desvios pequenos.
(d) Média **5**; variância populacional **4**; desvio **2** (amostral 4,571).
(e) P(|z| > 3) ≈ **0,27%** (cerca de 1 a cada 370).
(f) Estados: DESLIGADO e LIGADO. DESLIGADO → LIGADO quando v > 30; LIGADO → DESLIGADO quando v < 28. Entre 28 e 30 o estado se mantém: o ruído em torno de 30 não faz o alerta piscar.
(g) Calcule a inclinação b da regressão sobre uma janela (em unidades por hora) e compare com um limite; alerta se b excede o limite por uma duração mínima.

**D4.**
(a) A média por balde "dilui" um pico de um ponto no balde; o mínimo e o máximo mantêm os extremos.
(b) 86 400 contra 1 600: **54 vezes** menos pontos; o tempo de desenho, proporcional a n, cai na mesma proporção (meça no seu navegador).
(c) `requestAnimationFrame` agenda o desenho para o próximo quadro; várias atualizações entre quadros se fundem em um só redesenho.
(d) Surge a necessidade de atualizar incrementalmente (acrescentar pontos, deslizar a janela) e de limitar a taxa de redesenho.

**D5.**
(a) `el.innerHTML = '<img src=x onerror=alert(1)>'` cria o elemento e executa o código; `el.textContent = '<img src=x onerror=alert(1)>'` mostra o texto literal.
(b) A CSP restringe de onde scripts e recursos podem vir e proíbe scripts embutidos; um XSS injetado fica sem poder executar.
(c) `apiKey`, `projectId` e domínios são públicos; chaves de conta de serviço, senhas e tokens de servidor nunca.
(d) Quem controla o navegador reativa o botão ou chama a API direto: o controle precisa estar no servidor (regras).

**D6.**
(a) Esquema: `titulo` (texto até 60), `estacao` (identificador existente), `grandeza` (texto em lista conhecida), `exibicao` ∈ {valor, linha, limite}, `periodo` ∈ {1h, 6h, 24h}, `analise` ∈ lista, `params` (números dentro de faixas). A validação devolve a lista de erros com o campo e o motivo.
(b) Último valor (entrada: série; saída: número; vazio → "sem dados"); média, mínimo, máximo (idem); tendência (b da regressão; com 1 ponto → indefinida); limite com histerese (estado final e número de transições).
(c) Cache por chave `estacao + periodo`: o primeiro bloco dispara a consulta, os demais esperam a mesma promessa e reutilizam o resultado.
(d) `paineis/{uid}/blocos/{id}`; regras: `allow read, write: if request.auth.uid == uid`; na abertura, lê a coleção e monta os blocos.

## Reflexão (referência)

1. Sem DOM, as funções recebem números e devolvem números: podem ser testadas em qualquer lugar.
2. O pixel y = 0 é o topo; o maior valor deve ficar no topo, então se subtrai do total.
3. `await` suspende só a função; a página continua.
4. O quadrado é diferenciável (permite as equações normais), pune desvios grandes e dá uma solução única; o valor absoluto leva a outra estimativa (mediana).
5. Diz que o valor é raro sob o modelo; não diz a causa (defeito do sensor, evento real).
6. Um gráfico de 800 pixels não distingue 86 400 pontos; decimar preserva o que se vê (picos e vales).
7. Um script externo pode ser alterado; fixe versão e use integridade de sub-recurso (SRI) ou copie localmente.
8. Reduz a complexidade inicial; exige validar tudo o que o usuário informa.

## Problemas

**A1.** y(10) = 200; y(17,5) = 125; y(25) = 50; y(30) = 0; a inversa de y = 50 é v = 25.

**A2.** [0,3; 97,2], n = 5: 0, 20, 40, 60, 80, 100; n = 8: passo bruto 12,1 → passo 10: 0, 10, …, 100. [21,3; 24,8], n = 5: passo 0,5 (21,0 … 25,0); n = 8: passo bruto 0,44, fração 4,4, mais próximo 5 → passo 0,5. (Variações de arredondamento são aceitáveis.)

**A3.** Welford: μ = 10; 11; 11; 12; **12,4**; variância populacional **3,44** (amostral 4,3). Média móvel (w = 3): 11; 12,67; 13,33. Exponencial (α = 0,3): 10; 10,6; 10,72; 12,004; 12,6028.

**A4.** Buffer circular de w posições e soma: ao chegar x, `soma += x − buf[i]; buf[i] = x; i = (i + 1) % w;` custo O(1) por valor, contra O(w) ao recalcular. Para evitar o acúmulo de erro de ponto flutuante, recalcule a soma de tempos em tempos.

**B1.** Casos-limite: série vazia (sem resultado), 1 ponto (tendência indefinida), max = min (intervalo expandido), todos iguais (variância 0), valores muito grandes (Welford estável).

**B2.** Esperado: tempo de desenho ≈ proporcional a n; a série decimada mantém os picos e vales; compare visualmente e por mínimo/máximo globais.

**B3.** Sequência: 29; 30,5; 29,8; 30,4; 29,7; 30,6; 29,9; 30,2; 28,5; 27; 31; 29,9; 30,1; 28. Limite simples (liga acima de 30): **6** ativações. Histerese (liga > 30, desliga < 28): **2** ativações (30,5 até 27, e 31 em diante).

**C1.** Resposta aberta; esperado: formulário com validação linha a linha, pré-visualização, botão salvar (grava em `paineis/{uid}/blocos`), remoção; estados de erro: estação sem dados ("nenhuma leitura no período"), grandeza inexistente, cota esgotada ("limite de leituras atingido; tente mais tarde").

**C2.** RSSI = P₀ − 10·n·log₁₀(d). Regressão de RSSI contra x = log₁₀(d): inclinação b = −10n, logo **n = −b/10**; os resíduos mostram o desvanecimento.

## Quiz

1. y(v) = H − (v − min)/(max − min)·H.
2. s = (b − a)/n; m = 10^⌊log₁₀ s⌋; f = s/m; escolher 1, 2, 5 ou 10; marcadores nos múltiplos.
3. μₖ = μₖ₋₁ + (xₖ − μₖ₋₁)/k; M₂ₖ = M₂ₖ₋₁ + (xₖ − μₖ₋₁)(xₖ − μₖ).
4. b = (nΣxy − ΣxΣy)/(nΣx² − (Σx)²); a = ȳ − b·x̄.
5. Por balde de pixels, guardar mínimo e máximo.
6. `innerHTML` interpreta HTML; `textContent` trata como texto.
7. Dois limites: liga acima de um e desliga abaixo de outro, mais baixo.
8. `apiKey` e `projectId`: públicos.

**Reconstrução.** [3, 5, 4, 7, 8]: Σy = 27, Σxy = 66, Σx² = 30; b = (330 − 270)/50 = **1,2**; a = (27 − 12)/5 = **3,0**. Extremos: (0; 3,0) e (4; 7,8). Em pixels (H = 100, min = 3, max = 8): y(3,0) = **100**; y(7,8) = 100 − (4,8/5)·100 = **4**.
