# Dart e Flutter: aplicativos para celular

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Escrever Dart com tipos, segurança contra nulos, `async`/`await`, `Future`, `Stream` e *isolates*, e prever a **ordem de execução** de um programa assíncrono (laço de eventos).
2. Explicar a árvore de *widgets*, o papel de `build`, `setState` e chaves, e por que reconstruir é barato.
3. Calcular o **orçamento de quadro** (16,7 ms a 60 Hz) e decidir quando mover trabalho para outro *isolate*.
4. Estimar o uso de memória de estruturas de dados (`List<int>` contra `Uint8List`) e projetar leituras e escritas em **fluxo** para arquivos grandes.
5. Estruturar o acesso a **BLE** como uma máquina de estados (varredura, conexão, MTU, serviço, notificações, reconexão) e tratar permissões do Android.
6. Escrever testes de unidade, de *widget* e de imagem de referência, e gerar um APK de lançamento.

Critério: 70% dos problemas A e B; projeto com testes passando e o aplicativo funcionando em um aparelho.

## Pré-requisitos e diagnóstico

Módulos 3, 8, 10 e 13.

1. O que é uma função de ordem superior? Dê um exemplo.
2. Qual a diferença entre `int` de 64 bits e um byte sem sinal?
3. O que é uma chamada **assíncrona**?
4. Quanto tempo tem um quadro a 60 quadros por segundo?
5. O que é uma permissão de execução em Android?

## Leituras-fonte

- {{ref:dart|a linguagem: tipos, nulos, coleções}}, {{ref:dart_async|programação assíncrona}}, {{ref:dart_isolates|concorrência e *isolates*}}
- {{ref:flutter|*widgets*}}, {{ref:flutter_arch|visão da arquitetura}}, {{ref:flutter_perf|desempenho}}, {{ref:flutter_test|testes}}
- {{ref:fbp|biblioteca BLE}}, {{ref:android_ble|BLE no Android}}

## Derivação guiada

**Premissas:** um único fio de execução da interface; o sistema desenha a 60 Hz (ou 120 Hz); a memória do aparelho é limitada e o coletor de lixo pode pausar. **[modelo]**

### D1. O laço de eventos

**Passos demonstrados.** Um *isolate* tem uma fila de **microtarefas** e uma fila de **eventos**. O laço executa o código principal; depois esvazia **todas** as microtarefas; depois toma **um** evento (temporizador, E/S, `Future` agendado) e repete (esvaziando as microtarefas a cada evento). `await` suspende a função e agenda o retorno na fila.

```dart
void main() {
  print('1');
  Future(() => print('2'));              // fila de eventos
  Future.microtask(() => print('3'));    // fila de microtarefas
  scheduleMicrotask(() => print('4'));
  print('5');
}
```

Saída: `1`, `5`, `3`, `4`, `2`: o código síncrono vem primeiro, depois as microtarefas, depois o evento.

**Lacunas:**
- (a) Preveja a saída de uma variação com `await Future(() {})` no meio e com um `Future.delayed(Duration.zero, …)`.
- (b) Por que um laço `while(true)` sem `await` trava a interface e os `Future` nunca completam?
- (c) Explique `async` como uma máquina de estados gerada pelo compilador.
- (d) Qual a diferença entre `Future` (um valor futuro) e `Stream` (vários valores ao longo do tempo)? Dê um exemplo de cada em um aplicativo de BLE.

### D2. Árvore de *widgets*

**Passos demonstrados.** A interface é uma árvore **imutável** de descrições (*widgets*) que o *framework* compara com a árvore anterior para atualizar os elementos e os objetos de renderização. A comparação em cada nível usa o **tipo** e a **chave**: se são iguais, reaproveita; senão, recria. `build` é uma **função pura** do estado: dado o mesmo estado, a mesma árvore.

**Lacunas:**
- (a) Mostre que, sem chaves, remover o primeiro item de uma lista de itens com estado faz o estado "escorregar" para o item errado; como a chave resolve?
- (b) Compare o custo de reconstruir a lista inteira (O(n)) com `ListView.builder` (O(visíveis)). Calcule para 10 000 itens com 12 visíveis.
- (c) Quando `setState` é chamado, o que é reexecutado e o que não é? Por que dividir a tela em *widgets* pequenos reduz o trabalho?
- (d) Por que `build` não deve fazer E/S nem trabalho pesado?

### D3. Orçamento de quadro e *isolates*

**Passos demonstrados.** A 60 Hz o sistema precisa de um quadro novo a cada 1/60 s = **16,67 ms** (8,33 ms a 120 Hz). Se uma função na thread da interface leva t ms, e t > 16,67 ms, perdem-se ⌈t/16,67⌉ − 1 quadros. Um *isolate* tem memória **própria** (não compartilha objetos), trocando mensagens (copiadas ou transferidas).

**Lacunas:**
- (a) Quantos quadros se perdem com uma tarefa de 100 ms a 60 Hz e a 120 Hz?
- (b) Cifrar um arquivo de 50 MB levou ≈ 15 s em uma implementação puramente em Dart (ordem de grandeza medida em bancada em PC). O que acontece com a interface se isso rodar na thread principal? Projete a solução com um *isolate* e uma barra de progresso.
- (c) Como mensagens entre *isolates* copiam dados? Estime o custo de copiar 50 MB e como transferir sem copiar (memória transferível).
- (d) Quando **não** vale a pena usar um *isolate*?

### D4. Memória: listas, bytes e fluxo

**Passos demonstrados.** Uma `List<int>` guarda, em cada posição, uma referência (ou um inteiro pequeno "etiquetado"), tipicamente 8 bytes por elemento em arquiteturas de 64 bits (4 bytes se o compilador usa compressão de ponteiros; confirme para a sua versão). Um `Uint8List` guarda 1 byte por elemento, contíguo. Concatenar com `[...a, ...b]` cria uma lista de `int`.

**Lacunas:**
- (a) Calcule a memória de um arquivo de 200 MB como `Uint8List` e como `List<int>` com 8 bytes por elemento. Explique por que o segundo pode **derrubar** o aplicativo.
- (b) Escreva a forma correta de concatenar dois `Uint8List` sem criar a lista de `int`.
- (c) Compare ler o arquivo todo na memória com ler em blocos de 1 MiB (fluxo), em termos de pico de memória e de tempo.
- (d) Que partes de um aplicativo que envia 200 MB (leitura, cifra, envio HTTP, escrita no disco) podem ser feitas em fluxo, e qual precisa de memória do tamanho do arquivo (cifra autenticada de uma só vez)?

### D5. BLE como máquina de estados

**Passos demonstrados.** Estados: desligado → varrendo → conectando → descobrindo serviços → negociando MTU → pronto → desconectado. Cada transição pode falhar. No Android é preciso permissões de busca e conexão (e, em versões antigas, de localização); o sistema pode fornecer um MTU menor que o pedido; uma desconexão no meio de uma operação deve ser tratada.

**Lacunas:**
- (a) Desenhe a máquina de estados com as transições de erro e as ações de recuperação (reconexão com **recuo exponencial** e *jitter*, módulo 12).
- (b) Como garantir que um quadro de 128 bytes só é enviado se o MTU negociado for ≥ 131 (módulo 8)?
- (c) Por que o código da interface não deve conversar com a biblioteca BLE diretamente, e sim por uma camada de serviço com um *stream* de eventos?
- (d) Como testar a máquina sem hardware (um BLE falso que injeta falhas)?

### D6. Estado, testes e empacotamento

**Passos demonstrados.** Fluxo de dados unidirecional: eventos da interface → atualização do estado → nova árvore. Testes: de unidade (funções puras), de *widget* (a árvore sem tela), de imagem de referência (*golden*) e de integração. O APK de lançamento é assinado, minimizado e declara permissões no manifesto.

**Lacunas:**
- (a) Desenhe a pirâmide de testes para o aplicativo e diga o que cada nível pega.
- (b) Por que testes de imagem de referência quebram com mudanças de fonte e como evitar falsos positivos?
- (c) Que permissões o aplicativo declara (Bluetooth, internet, armazenamento) e como pedir cada uma?
- (d) Salvar arquivos em uma pasta pública (como Downloads) usa APIs diferentes por versão do Android: como isolar isso atrás de uma interface e de um canal de plataforma?

## Perguntas de reflexão

1. Por que o Dart tem uma única thread por *isolate* e como isso evita corridas de dados clássicas?
2. Autoexplicação: por que `await` não bloqueia a interface, mas um cálculo pesado síncrono bloqueia?
3. Por que um *widget* é imutável e barato, enquanto o elemento e o objeto de renderização são persistentes?
4. Por que usar `Uint8List` em vez de `List<int>` para bytes?
5. Autoexplicação: por que BLE e rede devem passar por uma camada de serviço testável?
6. Qual a vantagem de um canal de plataforma e quais seus custos (código em Kotlin, testes)?
7. O que perdemos ao usar um *framework* multiplataforma contra código nativo?
8. Por que o modo de lançamento é muito mais rápido que o de depuração?

## Exemplo resolvido

**Tarefa:** prever a saída e depois corrigir um bloqueio da interface.

```dart
Future<void> main() async {
  print('A');
  await Future(() => print('B'));
  print('C');
  Future.microtask(() => print('D'));
  print('E');
}
```

1. `A` sai imediatamente.
2. `await Future(…)` agenda um **evento**; a função suspende; o laço executa `B`.
3. `main` retoma: `C`, depois agenda a microtarefa e imprime `E`; ao terminar o código síncrono, as microtarefas rodam: `D`.
4. Saída: `A B C E D`.

Para o bloqueio: um laço `for` de 10⁸ iterações na thread da interface congela a tela por segundos. Mova-o para `Isolate.run(() => calcula(x))` e mostre um indicador de progresso enquanto espera o `Future`.

**Comentário.** Medir é essencial: use o *profiler* do Flutter para ver quadros que passam de 16 ms.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Preveja e confira a saída de 3 programas com `Future`, `microtask`, `await` e `Future.delayed(Duration.zero)`.
- **A2** [GUIADO] Calcule o orçamento de quadro a 60, 90 e 120 Hz, e quantos quadros se perdem com 40 ms, 100 ms e 1 s.
- **A3** [GUIADO] Calcule a memória de 200 MB como `Uint8List` e como `List<int>` (8 e 4 bytes por elemento).
- **A4** [GUIADO] **Intercalado (módulo 3):** escreva em Dart a leitura de um campo de 32 bits *little-endian* de um `Uint8List` e a escrita; compare com a versão em C++ e diga por que não precisa de máscaras de sinal.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Escreva uma classe de serviço BLE com um *stream* de eventos e uma máquina de estados; escreva um BLE **falso** que injeta falhas e teste todas as transições.
- **B2** [EXPLORADOR] **Intercalado (módulo 9):** cifre um arquivo de 20 MB (use uma biblioteca de criptografia revisada) em um *isolate*, reporte progresso e meça o tempo e o pico de memória com 1, 2 e 4 blocos.
- **B3** [SEM CONSULTA] Explique a diferença entre `Future.microtask`, `Timer.run` e `Future.delayed` na ordem de execução.

**Nível C (desafio)**

- **C1** Projete a arquitetura do aplicativo de mensagens: camadas (interface, estado, serviço BLE, armazenamento, rede, arquivos), fluxos de dados, tratamento de erros e testes por camada. Indique onde ficam o MTU, a fila de envio e a deduplicação.
- **C2** **Intercalado (módulo 14):** projete o envio de um arquivo de 200 MB com cifra e HTTP em fluxo, com progresso, cancelamento e retomada; diga o que cabe em fluxo e o que exige o arquivo inteiro.

## Simulador (especificação)

**Pergunta:** como o laço de eventos ordena tarefas e quando a interface perde quadros?

**Modelo.** Simulador de um *isolate*: filas de microtarefas e de eventos, relógio virtual, tarefas com duração; um "renderizador" que exige um quadro a cada 1/f segundos.

**Hipóteses:** uma thread; durações determinísticas; sem E/S real.

**Parâmetros:** frequência de quadros, durações, número e tipo de tarefas.

**Saídas:** ordem de execução, quadros perdidos, atraso máximo.

**Testes de validação obrigatórios:**
1. O programa do D1 produz `1 5 3 4 2`; o do exemplo resolvido, `A B C E D`.
2. Uma tarefa de 100 ms a 60 Hz perde 5 quadros.
3. Mover a tarefa para outro isolate (fila separada) elimina a perda.
4. A soma dos tempos é conservada (tempo total = soma das durações + ociosidade).
5. Microtarefas sempre rodam antes do próximo evento.

**Experimentos:** preveja os quadros perdidos de cinco tarefas de 20 ms em sequência; simule.

**Limitações:** não modela o coletor de lixo nem a *GPU*.

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** um aplicativo mínimo que conecta a um dispositivo BLE, envia e recebe quadros de 128 bytes e mostra o estado da conexão.

**Restrições:** Flutter; sem copiar aplicativos prontos; camada de serviço separada da interface; testes de unidade e de *widget*; permissões corretas; dispositivo BLE falso para testes.

**Critérios de aceitação:**
1. Os testes passam sem hardware (BLE falso com falhas).
2. No aparelho, 100 quadros de 128 bytes trafegam sem perda (compare hash), e a tela mostra o estado em ≤ 200 ms.
3. A desconexão é detectada, a reconexão automática acontece e uma mensagem em andamento não é corrompida.
4. A interface não perde mais de 1% dos quadros (*profiler*) durante o envio.
5. O APK de lançamento instala em um aparelho limpo e pede as permissões necessárias.

**Marcos:** M1 camada de serviço e falso; M2 interface de estado; M3 envio e recepção; M4 recuperação de falhas; M5 APK.

**Limite de tempo por bloqueio:** 45 minutos.

**Escada de dicas:** (1) comece pelo falso e pelos testes; (2) uma máquina de estados explícita evita estados impossíveis; (3) use o *profiler* antes de otimizar.

**Riscos e segurança:** não registre chaves nem tokens; peça só as permissões necessárias.

**Debrief:** que erro só apareceu no aparelho real? Quanto do código foi testável sem ele?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:kotlin|Android nativo com Kotlin}} | código nativo, acesso direto às APIs e à pilha BLE | desempenho e acesso total contra uma base de código por plataforma | [EXPLORADOR] liste o que no seu aplicativo precisou de código nativo mesmo em Flutter |
| {{ref:rn|React Native}} | JavaScript com componentes nativos | outro modelo de renderização e ecossistema | [SEM CONSULTA] compare como cada um atualiza a interface |
| Aplicativo web com Web Bluetooth | roda no navegador e usa BLE | distribuição sem loja, mas com suporte limitado de navegadores | [EXPLORADOR] verifique o suporte nos navegadores que você usa |
| Meshtastic | aplicativos móveis oficiais para a malha LoRa | como outro projeto expôs a malha a um aplicativo | [EXPLORADOR] compare as telas e o fluxo de conexão |

## Verificação sem consulta

**Quiz:**

1. Ordem entre código síncrono, microtarefas e eventos.
2. Duração de um quadro a 60 Hz.
3. Diferença entre `Future` e `Stream`.
4. Por que `Uint8List` e não `List<int>`?
5. O que `build` deve e não deve fazer?
6. Para que servem as chaves?
7. Quando usar um *isolate*?
8. Que testes um aplicativo precisa?

**Tarefa de reconstrução:** sem consultar, desenhe a máquina de estados do BLE do aplicativo e liste três falhas e a recuperação de cada uma.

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
    A1: síncrono, depois microtarefas, depois um evento. A3: tamanho × bytes por elemento. B1: depende de uma interface, não da biblioteca.

!!! dica2 "Nível 2: estratégia"
    A2: quadros perdidos = ⌈t/T⌉ − 1. B2: divida em blocos e meça o pico de memória. C2: separe o que o AEAD exige inteiro e o que cabe em fluxo.

!!! dica3 "Nível 3: primeiro passo"
    A3: 200 · 10⁶ · 8 bytes. A2: T = 1/60 s = 16,67 ms.

## Referências

- {{ref:dart}}
- {{ref:dart_async}}
- {{ref:dart_isolates}}
- {{ref:flutter}}
- {{ref:flutter_arch}}
- {{ref:flutter_perf}}
- {{ref:flutter_test}}
- {{ref:fbp}}
- {{ref:android_ble}}
- {{ref:kotlin}}
- {{ref:rn}}
