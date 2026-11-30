# Gabarito do módulo 15: Dart e Flutter

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) Programa:

```dart
Future<void> main() async {
  print('1');
  Future(() => print('2'));
  await Future(() => print('3'));
  print('4');
  Future.delayed(Duration.zero, () => print('5'));
  scheduleMicrotask(() => print('6'));
  print('7');
}
```

Saída: `1 2 3 4 7 6 5`. Explicação: o primeiro `Future` entra na fila de eventos; o `await` suspende `main` e o laço executa os eventos 2 e 3; ao retomar, imprime 4, agenda o temporizador (evento) 5 e a microtarefa 6, imprime 7 (síncrono), roda a microtarefa 6 e depois o evento 5.
(b) O laço de eventos só roda quando o código síncrono devolve o controle; um `while(true)` sem `await` nunca o devolve: nada mais executa, nem a interface.
(c) O compilador transforma a função em uma máquina de estados: cada `await` é um ponto de suspensão; a continuação é agendada quando o `Future` completa.
(d) `Future`: um valor futuro (por exemplo, o resultado de conectar). `Stream`: uma sequência (os valores de uma característica com notificações).

**D2.**
(a) Sem chaves, o *framework* casa elementos pela posição e pelo tipo. Remover o primeiro item faz o item 2 ocupar a posição do 1 e **herdar o estado do elemento antigo**; uma chave única por item faz o casamento por identidade.
(b) 10 000 contra 12 visíveis (mais alguns de margem): ≈ **830 vezes** menos *widgets* construídos.
(c) `setState` marca o *widget* como sujo; só a subárvore dele é reconstruída; *widgets* constantes são reaproveitados. Subárvores pequenas significam menos trabalho.
(d) `build` pode ser chamado a cada quadro de uma animação: deve ser rápido e sem efeitos colaterais.

**D3.**
(a) 100 ms: ⌈100/16,67⌉ − 1 = **5** quadros a 60 Hz; ⌈100/8,33⌉ − 1 = **11** a 120 Hz.
(b) Em 15 s, ≈ 899 quadros perdidos: a tela congela. Solução: `Isolate.run` (ou um *isolate* de longa duração) que processa em blocos e envia mensagens de progresso; a interface mostra o progresso e permite cancelar.
(c) Mensagens copiam os dados (com exceções); copiar 50 MB custa tens de milissegundos mais alocação. `TransferableTypedData` move os bytes sem copiar.
(d) Quando a tarefa é curta (milissegundos), pois criar o *isolate* e copiar dados custa mais do que o ganho.

**D4.**
(a) `Uint8List`: **200 MB**. `List<int>`: 200·10⁶ × 8 = **1,6 GB** (800 MB com 4 bytes por elemento). O sistema operacional encerra aplicativos que excedem a memória disponível, e um pico de 1,6 GB derruba o aplicativo.
(b) `final saida = Uint8List(a.length + b.length)..setRange(0, a.length, a)..setRange(a.length, saida.length, b);` ou `BytesBuilder`.
(c) Em fluxo o pico de memória é de ≈ 1 MiB (o bloco) contra 200 MB; o tempo é parecido (com algum custo de chamadas).
(d) Leitura, envio HTTP e escrita em disco cabem em fluxo. A cifra de uma só vez com AEAD precisa do arquivo inteiro (e do cifrado); para escapar disso o protocolo pode cifrar em **blocos** autenticados (o mesmo vale para o IPFS: um bloco cifrado por pedaço).

**D5.**
(a) Estados: desligado → varrendo → conectando → descobrindo serviços → negociando MTU → pronto; qualquer erro → desconectado → reconexão com atraso 1, 2, 4, … 30 s mais *jitter*; permissão negada → estado "sem permissão".
(b) Depois de conectar, peça MTU e leia o valor concedido; se < 131, informe o erro e não habilite o envio.
(c) Isola a biblioteca (troca fácil), centraliza o tratamento de erros e permite testar com um falso.
(d) Um BLE falso implementa a mesma interface e dispara falhas (queda, MTU baixo, tempo esgotado) em cada passo.

**D6.**
(a) Base: muitos testes de unidade (funções puras, protocolos). Meio: testes de *widget* (telas). Topo: poucos testes de imagem de referência e de integração (aparelho real).
(b) As imagens dependem de fontes e da renderização da plataforma; use fonte fixa nos testes e tolerância; regenere conscientemente.
(c) `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT` (e a de localização em versões antigas), `INTERNET`, e acesso a arquivos conforme a versão; peça em tempo de execução. Confira a documentação do Android da versão-alvo.
(d) Defina uma interface `SalvadorDeArquivos` com implementações por plataforma; no Android, o canal de plataforma chama código nativo (MediaStore) que grava em Downloads.

## Reflexão (referência)

1. Cada *isolate* tem sua memória; sem memória compartilhada não há corrida de dados clássica; a comunicação é por mensagens.
2. `await` devolve o controle ao laço; o cálculo síncrono o segura.
3. A descrição é barata de criar e descartar; o elemento e o objeto de renderização são caros e por isso reaproveitados.
4. Um byte por elemento e memória contígua.
5. Permite trocar a biblioteca e testar sem hardware.
6. Dá acesso a APIs da plataforma; custa código por plataforma e testes.
7. Perde acesso imediato a APIs novas e um pouco de desempenho; ganha uma base de código única.
8. O modo de lançamento compila antecipadamente e sem verificações de depuração.

## Problemas

**A1.** Use o D1 e o exemplo resolvido: `1 5 3 4 2`; `A B C E D`; `1 2 3 4 7 6 5`.

**A2.**

| Frequência | Quadro | 40 ms | 100 ms | 1 s |
|---|---|---|---|---|
| 60 Hz | 16,67 ms | 2 | 5 | 59 |
| 90 Hz | 11,11 ms | 3 | 8 | 89 |
| 120 Hz | 8,33 ms | 4 | 11 | 119 |

**A3.** 200 MB como `Uint8List`; 1,6 GB (8 B) ou 800 MB (4 B) como `List<int>`.

**A4.** Dart: `ByteData.sublistView(buf).getUint32(i, Endian.little)` e `setUint32(i, v, Endian.little)`. O `int` do Dart é de 64 bits e `getUint32` devolve um valor sem sinal: não há extensão de sinal a mascarar (diferente do C++ com `int` de 32 bits).

**B1.** Resposta aberta; critérios: interface `ServicoBle`; falso com falhas injetáveis; testes para cada transição e para o recuo.

**B2.** Resposta aberta; esperado: o tempo cai ligeiramente com blocos maiores (menos *overhead*) e o pico de memória sobe com eles; a interface continua fluida.

**B3.** `microtask`: fila de microtarefas, antes de qualquer evento; `Timer.run` e `Future.delayed(Duration.zero)`: fila de eventos (temporizador), em ordem de agendamento, depois das microtarefas.

**C1.** Resposta aberta; um bom desenho: interface → estado (fluxo unidirecional) → serviço BLE → protocolo → armazenamento local (arquivo) e rede (HTTP); MTU e fila de envio no serviço BLE; deduplicação na camada de protocolo; testes por camada.

**C2.** Leitura e envio em fluxo; cifra em blocos autenticados (cada bloco com seu nonce e tag) para manter a memória baixa; progresso por bytes enviados; cancelamento fecha a conexão; retomada pelo índice do último bloco confirmado. A cifra de um só bloco exige o arquivo inteiro na memória.

## Quiz

1. Código síncrono, depois todas as microtarefas, depois um evento por vez.
2. 16,67 ms.
3. `Future` entrega um valor; `Stream` entrega vários.
4. Um byte por elemento e memória contígua.
5. `build` deve ser puro, rápido e sem E/S.
6. Para identificar itens e preservar estado.
7. Para trabalho pesado (dezenas de ms ou mais) que travaria a interface.
8. Unidade, *widget*, imagem de referência e integração.

**Reconstrução.** Estados: desligado, varrendo, conectando, descobrindo, MTU, pronto, desconectado. Falhas: permissão negada (peça novamente), MTU baixo (erro claro), queda de conexão (reconexão com recuo e *jitter*).
