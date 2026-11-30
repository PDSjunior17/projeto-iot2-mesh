# FreeRTOS: tarefas, filas e tempo real

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Explicar tarefa, estados, prioridade, *tick* e **preempção**, e a diferença entre concorrência e paralelismo.
2. Escolher entre fila, semáforo, *mutex* e notificação de tarefa para cada problema.
3. Analisar um conjunto de tarefas periódicas: **utilização**, limite de Liu e Layland e **tempo de resposta**.
4. Dimensionar uma fila (profundidade) e aplicar a lei de Little.
5. Reconhecer e evitar **condição de corrida**, **inversão de prioridade** e **impasse** (*deadlock*).
6. Explicar o papel do *watchdog* e do tamanho de pilha de cada tarefa.

Critério: 70% dos problemas A e B e o projeto passando todos os testes no PC.

## Pré-requisitos e diagnóstico

Módulos 3, 4 e 5.

1. O que é uma variável global compartilhada e qual o risco de dois fluxos alterarem a mesma?
2. Calcule ⌈7/3⌉ e ⌊7/3⌋.
3. Qual a diferença entre uma interrupção e uma chamada de função comum?
4. Quanto vale 1 − 1/√2?
5. O que é uma fila (FIFO)?

## Leituras-fonte

- {{ref:freertos|tarefas, estados, escalonador}}
- {{ref:freertos_queue|filas}}
- {{ref:wiki_rm|escalonamento por taxa monotônica e o limite de utilização}}

## Derivação guiada

**Premissas:** tarefas periódicas independentes, tempo de execução no pior caso C conhecido, período T igual ao prazo, troca de contexto de custo desprezível, um processador. **[modelo]**

### D1. O limite de utilização (Liu e Layland, n = 2)

**Passos demonstrados.** Na política de **taxa monotônica** a tarefa de menor período tem maior prioridade. A utilização é U = Σ Cᵢ/Tᵢ. Para duas tarefas com T₁ < T₂ < 2T₁, o pior caso (instante crítico) acontece quando as duas disparam juntas. Para a tarefa 2 cumprir o prazo, em T₂ ela precisa de C₂ de CPU mais duas execuções da tarefa 1 (⌈T₂/T₁⌉ = 2): C₂ + 2C₁ ≤ T₂.

**Lacunas:**
- (a) Mostre que o pior caso para a utilização é C₁ = T₂ − T₁ e C₂ = 2T₁ − T₂ (o conjunto mais "apertado" que ainda cabe).
- (b) Escreva U em função de r = T₂/T₁: U(r) = r + 2/r − 2 para 1 < r < 2.
- (c) Derive em r, iguale a zero e obtenha r = √2 e U_min = 2(√2 − 1) ≈ 0,828.
- (d) Generalize, sem provar, para n tarefas: U ≤ n(2^(1/n) − 1) e mostre o limite quando n → ∞ (ln 2 ≈ 0,693).
- (e) Por que esse limite é **suficiente, não necessário**? Dê um exemplo de conjunto com U = 1 que é escalonável.

### D2. Tempo de resposta

**Passos demonstrados.** O tempo de resposta Rᵢ da tarefa i no pior caso é o menor ponto fixo de

```text
Rᵢ = Cᵢ + Σ_{j de maior prioridade} ⌈Rᵢ / Tⱼ⌉ · Cⱼ
```

Itera-se a partir de R⁰ = Cᵢ até a igualdade. A tarefa cumpre o prazo se Rᵢ ≤ Tᵢ.

**Lacunas:**
- (a) Explique por que o termo ⌈Rᵢ/Tⱼ⌉ conta as ativações da tarefa j (maior prioridade) durante Rᵢ.
- (b) Calcule R₁, R₂ e R₃ para (C, T) = (5, 20), (10, 50), (20, 100) em ms.
- (c) Mostre que a iteração converge (a sequência é crescente e limitada se U < 1).

### D3. Filas e a lei de Little

**Passos demonstrados.** Uma fila entre produtor e consumidor absorve **rajadas**. Se o produtor gera λ mensagens/s durante b segundos e o consumidor atende μ mensagens/s, o acúmulo máximo é (λ − μ)·b (se λ > μ). A **lei de Little** relaciona o número médio de itens no sistema L, a taxa de chegada λ e o tempo médio no sistema W: L = λ·W.

**Lacunas:**
- (a) Dimensione a fila para uma rajada de 40 mensagens em 100 ms atendida a 100 mensagens/s.
- (b) Explique a lei de Little pelo argumento da área (soma dos tempos de permanência dividida pelo tempo total).
- (c) Com λ = 50 mensagens/s e W = 0,2 s, calcule L. O que isso diz sobre a profundidade mínima da fila?
- (d) O que a tarefa produtora deve fazer quando a fila enche? Compare **bloquear**, **descartar o mais novo** e **descartar o mais antigo** para um fluxo de leituras de sensor e para um fluxo de comandos.

### D4. Condição de corrida, inversão e impasse

**Passos demonstrados.** `contador++` não é atômico: compila em *ler, somar, escrever*. Duas tarefas podem ler o mesmo valor 5, somar 1 e escrever 6, perdendo um incremento. Um *mutex* garante exclusão mútua nessa região crítica. **Inversão de prioridade:** uma tarefa de baixa prioridade L segura um *mutex* de que a de alta prioridade H precisa; uma de prioridade média M preempta L e atrasa H por um tempo sem limite. A **herança de prioridade** eleva L à prioridade de H enquanto o segura.

**Lacunas:**
- (a) Escreva um entrelaçamento de duas tarefas que perde um incremento, e prove que o valor final é ≤ 2k para k incrementos por tarefa.
- (b) Em um cenário em que L segura o *mutex* por 10 ms e M executa 50 ms, calcule o bloqueio de H **sem** e **com** herança.
- (c) Enuncie as quatro condições de Coffman do impasse e mostre que uma **ordem global de aquisição** de *mutexes* quebra uma delas.
- (d) Por que *mutexes* não podem ser usados em rotinas de interrupção, e o que se usa no lugar?

### D5. Custo da troca de contexto e *tick*

**Lacunas:**
- (a) Com *tick* de 1 kHz e troca de contexto de 10 µs, qual a fração mínima da CPU gasta só com trocas se houver uma troca por *tick*?
- (b) Por que *ticks* mais frequentes melhoram a resolução de `vTaskDelay`, mas aumentam o consumo?
- (c) Explique a diferença entre `vTaskDelay` e `vTaskDelayUntil` para uma tarefa periódica e mostre a deriva (*drift*) de um laço com `vTaskDelay`.

## Perguntas de reflexão

1. Por que um microcontrolador de um núcleo pode "fazer duas coisas ao mesmo tempo"? O que é ilusão e o que é real?
2. Autoexplicação: por que o instante crítico é o pior caso para a tarefa de menor prioridade?
3. Por que atribuir prioridades pelo período (menor período, maior prioridade) é razoável?
4. Quando uma fila é melhor que uma variável global protegida por *mutex*?
5. Por que chamar `delay` dentro de uma tarefa de alta prioridade não bloqueia o sistema, mas um laço ocupado (*busy wait*) bloqueia?
6. Autoexplicação: por que a herança de prioridade resolve a inversão sem eliminar o bloqueio?
7. Em um ESP32 de dois núcleos, o que muda para a corrida de dados (cache, ordenação de memória)?
8. Como o *watchdog* detecta uma tarefa travada e o que ele **não** detecta?

## Exemplo resolvido

**Tarefa:** três tarefas periódicas: leitura de sensor (C = 5 ms, T = 20 ms), rádio (C = 10 ms, T = 50 ms) e tela (C = 20 ms, T = 100 ms). É escalonável por taxa monotônica?

1. Utilização: 5/20 + 10/50 + 20/100 = 0,25 + 0,20 + 0,20 = **0,65**.
2. Limite para n = 3: 3(2^(1/3) − 1) = 0,780. Como 0,65 ≤ 0,780, o teste suficiente passa.
3. Tempos de resposta: R₁ = 5; R₂: 10 → 10 + ⌈10/20⌉·5 = 15 → 10 + ⌈15/20⌉·5 = 15; R₂ = 15. R₃: 20 → 20 + 5 + 10 = 35 → 20 + ⌈35/20⌉·5 + ⌈35/50⌉·10 = 40 → 20 + 10 + 10 = 40; R₃ = 40.
4. Todos cumprem: 5 ≤ 20, 15 ≤ 50, 40 ≤ 100.

**Comentário.** A margem sobra: a CPU fica 35% ociosa e pode dormir (módulo 4). Se a tela passasse para C = 60 ms, U subiria para 1,05 e o conjunto seria inviável.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule a utilização e o limite de Liu e Layland para (C, T) = (1, 4), (2, 6), (3, 12). Depois calcule os tempos de resposta. O conjunto é escalonável? O teste do limite concorda?
- **A2** [GUIADO] Dimensione uma fila para um produtor que gera 60 mensagens em 200 ms e um consumidor que atende 100 mensagens/s.
- **A3** [GUIADO] Aplique a lei de Little: λ = 30 mensagens/s, W = 0,5 s. Calcule L.
- **A4** [GUIADO] **Intercalado (módulo 3):** a corrida de um contador de 32 bits em um microcontrolador de 32 bits. A leitura de um `uint32_t` é atômica? E a de um `uint64_t`? Justifique pela largura do barramento.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Um conjunto (C, T) = (2, 4), (4, 8) tem U = 1. Mostre que é escalonável por taxa monotônica (tempos de resposta) e que, apesar disso, o teste do limite falha. Explique o que torna conjuntos **harmônicos** especiais.
- **B2** [EXPLORADOR] **Intercalado (módulo 4):** uma tarefa lê a UART a 115 200 baud e passa bytes a outra por fila. Dimensione a profundidade mínima para uma rajada de 128 bytes e uma tarefa consumidora que só roda a cada 20 ms. Calcule o tempo para encher a fila.
- **B3** [SEM CONSULTA] Descreva a sequência de eventos de uma inversão de prioridade com três tarefas e diga **o que** a herança muda.

**Nível C (desafio)**

- **C1** Projete as tarefas de um nó de rádio: recepção do rádio por interrupção, decodificação, tabela de mensagens com *mutex*, transmissão com *backoff* aleatório, comunicação BLE e tela. Atribua prioridades e núcleos, dimensione as filas, e mostre por teste de tempo de resposta que o rádio nunca perde pacote por sobrecarga da CPU.
- **C2** **Intercalado (módulo 1):** descreva como o `git bisect` e um teste de estresse com semente fixa localizam uma corrida rara. O que torna o defeito difícil de reproduzir e que técnica o torna determinístico (por exemplo, simulação de tempo no PC)?

## Simulador (especificação)

**Pergunta:** um conjunto de tarefas cumpre seus prazos com um dado escalonador?

**Modelo.** Simulação por eventos de tarefas periódicas (C, T, prioridade) em um processador, com preempção por prioridade fixa e relógio discreto (1 µs). Opções: taxa monotônica, prazo mais curto primeiro (EDF).

**Hipóteses:** sem custo de troca de contexto (parâmetro opcional); tarefas independentes; sem bloqueio (versão 1); *mutex* com herança (versão 2).

**Parâmetros:** n de 1 a 20; C e T em µs; horizonte de simulação ≥ MMC dos períodos.

**Saídas:** linha do tempo, tempo de resposta máximo observado, perdas de prazo, utilização.

**Testes de validação obrigatórios:**
1. O tempo de resposta máximo observado é igual ao previsto por D2 para conjuntos conhecidos.
2. U > 1 sempre perde algum prazo.
3. U ≤ n(2^(1/n) − 1) nunca perde prazo em taxa monotônica.
4. O conjunto harmônico (2,4), (4,8) cumpre todos os prazos.
5. Sem herança, o cenário L, M, H mostra bloqueio ≥ tempo de M; com herança, ≤ tempo da seção crítica de L.

**Experimentos:** preveja a primeira perda de prazo ao aumentar C da última tarefa; verifique. Compare taxa monotônica e EDF em U = 0,95.

**Limitações:** não modela interrupções reais, caches nem barramento compartilhado.

## Projeto

**Modo:** [EXPLORADOR] (use as dicas em escada se travar mais de 45 minutos).

**Objetivo:** escrever um **simulador de escalonador e de filas** no PC que reproduza os cálculos deste módulo, e depois portá-lo para um programa na placa com três tarefas reais (piscar, ler ADC e imprimir) com medição de tempo.

**Restrições:** sem bibliotecas de escalonamento prontas; só C++ padrão no PC; na placa, só as primitivas do FreeRTOS.

**Critérios de aceitação:**
1. Os 5 testes de validação do simulador passam.
2. Na placa, a tarefa de leitura mantém o período de 100 ms com jitter medido < 1 ms (use o temporizador interno).
3. A fila de 16 posições entre leitura e impressão **nunca** transborda em 10 min, ou o descarte é contado e informado.
4. Nenhuma corrida: um teste que incrementa um contador por duas tarefas 1 000 000 vezes cada termina em 2 000 000 com *mutex* e é menor sem ele.

**Marcos:** M1 simulador de escalonamento; M2 simulador de fila; M3 portar tarefas; M4 medir jitter; M5 corrida com e sem *mutex*.

**Riscos:** reinícios por *watchdog* se uma tarefa ocupar o núcleo; a pilha de uma tarefa subdimensionada corrompe memória (use a função de marca-d'água de pilha).

**Escada de dicas:** (1) o simulador é um laço sobre eventos ordenados por tempo; (2) a "próxima ativação" de cada tarefa é k·T; (3) a preempção decide quem executa entre dois eventos.

**Debrief:** onde o seu jitter real divergiu do simulado e por quê?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:zephyr|Zephyr RTOS}} | RTOS com árvore de dispositivos e muitos subsistemas prontos | outra filosofia: configuração por dados | [EXPLORADOR] reescreva as três tarefas em Zephyr e compare o tamanho do binário |
| Laço principal cooperativo (*super-loop*) | sem sistema operacional: cada função cede o controle | a simplicidade contra o determinismo de prioridades | [SEM CONSULTA] liste dois problemas de prazo que o *super-loop* não resolve |
| Programação orientada a eventos (máquinas de estado) | sem tarefas bloqueantes: reage a eventos | evitar pilhas por tarefa | [EXPLORADOR] reescreva o protocolo do projeto integrador como máquina de estados |

## Verificação sem consulta

**Quiz:**

1. Estados de uma tarefa.
2. Fórmula da utilização e do limite de Liu e Layland.
3. Fórmula do tempo de resposta.
4. Lei de Little.
5. O que é inversão de prioridade e a solução.
6. Quando usar fila, semáforo, *mutex*?
7. Quatro condições de Coffman.
8. Diferença entre `vTaskDelay` e `vTaskDelayUntil`.

**Tarefa de reconstrução:** sem consultar, resolva o exemplo resolvido com outros números (C = 4, 8, 15 e T = 20, 40, 80) e diga se é escalonável.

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
    A1: use U e, para ter certeza, tempo de resposta. A2: acúmulo = (λ − μ)·duração. B1: harmônico significa que cada período divide o seguinte.

!!! dica2 "Nível 2: estratégia"
    A1: itere R até convergir. A2: calcule λ da rajada. B2: taxa de bytes = baud/10.

!!! dica3 "Nível 3: primeiro passo"
    A1: R₁ = C₁; R₂ = C₂ + ⌈R₂/T₁⌉C₁ começando em C₂. B2: 128 bytes a 11 520 bytes/s duram 11,1 ms.

## Referências

- {{ref:freertos}}
- {{ref:freertos_queue}}
- {{ref:wiki_rm}}
- {{ref:zephyr}}
