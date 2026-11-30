# Gabarito do módulo 6: FreeRTOS

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) Seja T₁ < T₂ < 2T₁, de modo que ⌊T₂/T₁⌋ = 1. Para a tarefa 2 ocupar toda a CPU restante: se C₁ ≤ T₂ − T₁ a tarefa 1 executa duas vezes em [0, T₂] e C₂ = T₂ − 2C₁, com U = 1 + C₁(T₂ − 2T₁)/(T₁T₂), **decrescente** em C₁ (pois T₂ < 2T₁). Se C₁ ≥ T₂ − T₁, C₂ = T₁ − C₁ e U = T₁/T₂ + C₁(1/T₁ − 1/T₂), **crescente** em C₁. O mínimo está na junção C₁ = T₂ − T₁, onde C₂ = 2T₁ − T₂.
(b) U = (T₂ − T₁)/T₁ + (2T₁ − T₂)/T₂ = (r − 1) + (2/r − 1) = r + 2/r − 2.
(c) dU/dr = 1 − 2/r² = 0 → r = √2; U = √2 + 2/√2 − 2 = 2√2 − 2 = **0,828**.
(d) Com 2^(1/n) = e^(ln 2/n) ≈ 1 + (ln 2)/n, n(2^(1/n) − 1) → **ln 2 ≈ 0,693**.
(e) O limite vem do pior caso entre **todos** os conjuntos possíveis; um conjunto particular pode ser melhor. Exemplo: (C, T) = (2, 4) e (4, 8) tem U = 1 e é escalonável (períodos harmônicos).

**D2.**
(a) No intervalo [0, R) a tarefa j, de período Tⱼ, é liberada ⌈R/Tⱼ⌉ vezes (inclui a liberação em t = 0), e cada liberação exige Cⱼ de CPU antes de a tarefa i poder terminar.
(b) R₁ = 5, R₂ = 15, R₃ = 40 (ms).
(c) f(R) = Cᵢ + Σ ⌈R/Tⱼ⌉Cⱼ é não decrescente. A sequência R⁰ = Cᵢ, Rᵏ⁺¹ = f(Rᵏ) é não decrescente e, se a utilização das tarefas de maior prioridade é U_hp < 1, é limitada por Cᵢ/(1 − U_hp). Em inteiros, uma sequência não decrescente e limitada converge.

**D3.**
(a) λ = 40/0,1 = 400 mensagens/s; acúmulo = (400 − 100)·0,1 = **30** mensagens; profundidade ≥ 30 (com margem).
(b) Some, para cada item, o tempo que ele ficou no sistema. Essa soma é igual à área sob a curva N(t). Média de itens L = área/T. Se n itens passaram em T, λ = n/T, e o tempo médio é W = área/n. Logo L = área/T = (n/T)(área/n) = λW.
(c) L = 50·0,2 = **10**. A fila deve ter pelo menos cerca de 10 posições, mais margem para variações (por exemplo, 2 a 3 vezes).
(d) Leituras de sensor: descartar o **mais antigo** (o dado mais novo é mais útil). Comandos: **bloquear ou recusar com erro**, porque cada comando importa e não deve sumir em silêncio.

**D4.**
(a) T₁ lê 5; T₂ lê 5; T₁ escreve 6; T₂ escreve 6: um incremento perdido. Prova do limite: cada incremento realiza uma escrita; o valor da variável só aumenta por escritas, e cada escrita aumenta no máximo 1 em relação ao valor lido (que nunca excede o número de escritas já concluídas). Assim o valor final ≤ número de escritas = 2k.
(b) Sem herança: H espera os 10 ms de L **mais** os 50 ms de M: ≥ **60 ms** (e potencialmente sem limite se M se repete). Com herança: L roda com a prioridade de H, termina a seção crítica e H espera ≤ **10 ms**.
(c) Exclusão mútua, posse e espera, não preempção e espera circular. Uma ordem global de aquisição quebra a **espera circular**.
(d) Uma interrupção não pode bloquear, e um *mutex* tem dono e pode bloquear a tarefa dona. Usam-se as versões `FromISR` de semáforos, filas e notificações.

**D5.**
(a) 1 000 trocas/s × 10 µs = 10 ms por segundo = **1%**.
(b) O *tick* é a base de tempo: com 1 kHz a resolução é 1 ms; com 100 Hz, 10 ms. Cada *tick* acorda a CPU, impedindo períodos longos de sono, e consome mais.
(c) `vTaskDelay(n)` espera n *ticks* **a partir da chamada**, então o período real é n + tempo de execução (deriva). `vTaskDelayUntil` usa um tempo absoluto de referência e mantém o período. Com atraso de 100 ms e trabalho de 5 ms o período é 105 ms; após 1 000 iterações a deriva é de 5 s.

## Reflexão (referência)

1. Em um núcleo, o escalonador alterna rapidamente entre tarefas: é concorrência (ilusão de simultaneidade). Com dois núcleos há paralelismo real.
2. Quando todas as tarefas de maior prioridade são liberadas ao mesmo tempo, a tarefa de menor prioridade sofre a máxima interferência.
3. Tarefas mais frequentes têm prazos menores; dar-lhes prioridade maior reduz o atraso das mais urgentes.
4. A fila combina dados e sincronização, desacopla produtor e consumidor e absorve rajadas; o *mutex* serve para proteger uma estrutura compartilhada pequena.
5. `delay` coloca a tarefa em estado bloqueado e libera a CPU; o laço ocupado a mantém *executando*.
6. A herança limita o bloqueio à duração da seção crítica; o bloqueio existe, mas não é ilimitado.
7. Com dois núcleos há acessos verdadeiramente simultâneos e a ordenação de memória pode variar; é preciso *mutex*, operações atômicas ou barreiras.
8. O *watchdog* reinicia o sistema se a tarefa monitorada não o "alimenta" no prazo; não detecta resultados errados nem laços que alimentam o *watchdog*.

## Problemas

**A1.** U = 1/4 + 2/6 + 3/12 = **0,833**; limite 0,780: o teste do limite é inconclusivo. Tempos de resposta: R₁ = 1, R₂ = 3, R₃ = 10 (iterando 3 → 6 → 7 → 9 → 10 → 10). Todos ≤ T (4, 6, 12): **escalonável**. O teste do limite é só suficiente.

**A2.** λ = 60/0,2 = 300/s; acúmulo = (300 − 100)·0,2 = **40** mensagens; profundidade ≥ 40.

**A3.** L = 30·0,5 = **15**.

**A4.** Uma leitura alinhada de 32 bits em CPU de 32 bits é uma única instrução e atômica. Um `uint64_t` exige duas leituras: uma interrupção pode ocorrer entre elas e a leitura "rasga" (valor com metade nova e metade velha).

**B1.** (2, 4) e (4, 8): R₁ = 2; R₂: 4 → 4 + ⌈4/4⌉·2 = 6 → 4 + ⌈6/4⌉·2 = 8 → 4 + ⌈8/4⌉·2 = 8. R₂ = 8 ≤ 8 ✓. O limite 0,828 < 1 reprova, mas o conjunto é escalonável. Em conjuntos harmônicos (cada período divide o seguinte) as liberações alinham-se e não há ociosidade desperdiçada, de modo que U = 1 é alcançável.

**B2.** 115 200 baud → 11 520 bytes/s. Em 20 ms chegam 230,4 bytes: a fila precisa de **231** posições para não perder nada com o fluxo contínuo (ou **128** para uma única rajada de 128 bytes). Tempo para encher 128 posições: 128/11 520 = 11,1 ms.

**B3.** L adquire o *mutex*; H prepara e tenta adquiri-lo e bloqueia; M fica pronta e, tendo prioridade maior que L, preempta L; H espera L, que espera M. A herança eleva L à prioridade de H, e M deixa de poder preemptá-la.

**C1.** Resposta aberta; bons elementos: rádio por interrupção que só enfileira o pacote; tarefa de decodificação de prioridade alta; tabela com *mutex* e seção curta; BLE e tela com prioridade baixa; filas de profundidade calculada pela lei de Little e por rajada; teste de tempo de resposta para a pior sequência.

**C2.** Teste de estresse com semente fixa para repetir a sequência; corridas raras dependem do entrelaçamento exato; no PC, o tempo simulado torna o entrelaçamento determinístico. O `git bisect run` automatiza a busca do commit que introduziu o defeito.

## Quiz

1. Em execução, pronta, bloqueada e suspensa.
2. U = Σ Cᵢ/Tᵢ; limite n(2^(1/n) − 1).
3. Rᵢ = Cᵢ + Σ ⌈Rᵢ/Tⱼ⌉Cⱼ sobre tarefas de maior prioridade.
4. L = λW.
5. Tarefa baixa segura o recurso, a média preempta a baixa e atrasa a alta; herança de prioridade.
6. Fila: dados entre tarefas; semáforo: sinalização; *mutex*: exclusão mútua com herança.
7. Exclusão mútua, posse e espera, não preempção, espera circular.
8. `vTaskDelay` conta a partir da chamada; `vTaskDelayUntil` mantém o período absoluto.

**Reconstrução.** U = 4/20 + 8/40 + 15/80 = 0,2 + 0,2 + 0,1875 = 0,5875 < 0,78: escalonável. Tempos: R₁ = 4, R₂ = 8 + 4 = 12, R₃ = 15 + ⌈R/20⌉4 + ⌈R/40⌉8: 15 → 27 → 15 + 8 + 8 = 31 → 15 + 8 + 8 = 31; R₃ = 31 ≤ 80 ✓.
