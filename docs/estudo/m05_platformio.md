# PlatformIO: compilar, gravar e testar

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Explicar o caminho **código-fonte → binário na flash** (pré-processador, compilador, ligador, imagem, gravador).
2. Escrever um `platformio.ini` com mais de um ambiente (placa e PC), dependências com versão e *flags* de compilação.
3. Estruturar um projeto em *núcleo independente de hardware* e camada de hardware, e testar o núcleo **no PC**.
4. Calcular o uso da flash e da RAM, o tempo de gravação e checar uma **tabela de partições** (endereços e alinhamentos).
5. Raciocinar sobre o grafo de dependências de uma compilação incremental (ordenação topológica).
6. Fixar versões para que o projeto seja **reproduzível**.

Critério: 70% dos problemas A e B e o projeto passando todos os testes no PC.

## Pré-requisitos e diagnóstico

Módulos 1 a 4.

1. O que é um arquivo `.gitignore` e que pastas de um projeto compilado costumam entrar nele?
2. Qual a diferença entre compilar e ligar?
3. Quanto tempo leva enviar 1 MiB por UART a 921 600 baud (10 bits por byte)?
4. O que é um ponteiro de função? (aparece nos testes)
5. O que significa dizer que um laço é O(n)?

## Leituras-fonte

- {{ref:platformio|`platformio.ini`: seções `env`, `platform`, `board`, `framework`, `build_flags`, `lib_deps`}}
- {{ref:pio_test|testes unitários e o ambiente `native`}}
- {{ref:espidf_part|tabelas de partições}} e {{ref:esptool|gravador esptool}}
- {{ref:semver|versionamento semântico}}

## Derivação guiada

**Premissas:** o compilador cruzado (*cross compiler*) roda no PC e produz código para a CPU da placa; o ambiente de testes `native` compila para a CPU do PC. **[fato]**

### D1. O caminho do código ao chip

**Passos demonstrados.**
1. *Pré-processador:* expande `#include` e `#define` e produz uma unidade de tradução.
2. *Compilador:* transforma cada unidade em um arquivo-objeto (`.o`) com código de máquina e símbolos ainda não resolvidos.
3. *Ligador:* junta objetos e bibliotecas, resolve símbolos e posiciona seções (`.text`, `.rodata`, `.data`, `.bss`) segundo um *script* de ligação (endereços da placa), gerando um ELF.
4. *Conversão:* o ELF vira uma imagem binária no formato esperado pelo bootloader.
5. *Gravação:* o `esptool` fala com o bootloader da ROM pela serial, apaga setores e grava a imagem.

**Lacunas:**
- (a) Qual a diferença entre `.data` e `.bss` no arquivo e na RAM? Quais ocupam espaço na flash?
- (b) O que acontece se uma função é declarada em um cabeçalho mas nunca definida? Em qual etapa o erro aparece?
- (c) Calcule o tempo para gravar uma imagem de 1 310 720 bytes a 921 600 baud, sem compressão (10 bits por byte). Por que o tempo real costuma ser menor?

### D2. Grafo de dependências e compilação incremental

**Passos demonstrados.** Cada arquivo gerado depende de outros: `main.o` depende de `main.cpp` e `util.h`; `util.o` de `util.cpp` e `util.h`; `firmware.elf` de `main.o`, `util.o` e bibliotecas; `firmware.bin` de `firmware.elf`. O grafo é **acíclico dirigido** (DAG). Uma ordem válida de construção é uma **ordenação topológica**: toda aresta u → v tem u antes de v.

**Algoritmo de Kahn:** (1) calcule o grau de entrada de cada nó; (2) coloque numa fila os nós de grau 0; (3) retire um nó, emita-o e decremente o grau dos seus sucessores; (4) repita. Se sobrarem nós, há um **ciclo**.

**Lacunas:**
- (a) Aplique Kahn ao grafo acima e escreva uma ordem.
- (b) Se só `util.h` mudou, quais alvos são reconstruídos? E se só `main.cpp`?
- (c) Prove que um grafo com ciclo não tem ordenação topológica.
- (d) Por que decidir "mudou?" por **hash do conteúdo** (como o Git) é mais robusto que por hora de modificação? Relacione com o módulo 1.

### D3. Versões e reprodutibilidade

**Passos demonstrados.** O versionamento semântico usa MAJOR.MINOR.PATCH: incrementa-se MAJOR em mudanças incompatíveis, MINOR em recursos compatíveis, PATCH em correções. Uma restrição `^1.4.2` aceita versões ≥ 1.4.2 e < 2.0.0.

**Lacunas:**
- (a) Quais versões satisfazem `^1.4.2`, `~1.4.2` e `1.4.2` exata?
- (b) Por que fixar a versão da plataforma e das bibliotecas é essencial para o **mesmo** código gerar o **mesmo** binário daqui a seis meses?
- (c) Qual a diferença entre dependência **direta** e **transitiva**, e por que a transitiva também precisa de fixação?

### D4. Partições da flash

**Passos demonstrados.** A flash é dividida em regiões: bootloader, tabela de partições (no endereço 0x8000), *nvs* (pares chave-valor), *otadata*, uma ou duas partições de aplicativo e um sistema de arquivos. O tamanho de cada partição é múltiplo do setor de apagamento (4 KiB), e as partições de aplicativo devem começar em múltiplos de 64 KiB (0x10000). **[fato]** (confirme na documentação de partições). O endereço do bootloader depende do chip.

**Lacunas:**
- (a) Para uma flash de 8 MiB (0x800000), monte uma tabela com *nvs* 20 KiB, *otadata* 8 KiB, dois aplicativos de 3 MiB e o resto para arquivos. Calcule offset e tamanho de cada uma em hexadecimal.
- (b) Verifique o alinhamento e que a soma fecha em 0x800000.
- (c) Se o binário tem 1 232 456 bytes e a partição de aplicativo 0x300000, calcule a ocupação em %.

## Perguntas de reflexão

1. Por que separar o núcleo do hardware permite testar no PC, e que custo de projeto isso impõe?
2. Autoexplicação: por que a ordenação topológica não é única, e isso importa para o resultado do binário?
3. Por que um ambiente `native` não valida temporização nem periféricos? Dê dois exemplos de defeitos que ele **não** encontra.
4. Por que dependências sem versão fixa quebram projetos "que funcionavam"?
5. Qual o risco de editar um arquivo da pasta de bibliotecas baixadas em vez da sua cópia local?
6. Para que servem duas partições de aplicativo (OTA)?
7. Autoexplicação: por que o `.gitignore` deve incluir a pasta de compilação, mas **não** o `platformio.ini`?
8. O que mudaria se você trocasse a placa mantendo o código? O que o `platformio.ini` isola?

## Exemplo resolvido

**Tarefa:** um projeto com um ambiente para a placa e outro para testes no PC.

```ini
[env:placa]
platform = espressif32@<versão fixa>
board = <identificador da placa>        ; confira com: pio boards <termo>
framework = arduino
monitor_speed = 115200
build_flags = -Wall -Wextra -DVERSAO_PROTOCOLO=1
lib_deps =
    <biblioteca>@<versão fixa>

[env:native]
platform = native
test_framework = unity
build_flags = -std=c++17 -Wall -Wextra -fsanitize=address,undefined
```

Estrutura: `src/` (aplicação), `include/`, `lib/nucleo/` (código puro, sem `Arduino.h`), `test/` (testes), `data/` (arquivos para o sistema de arquivos).

Comandos: `pio run -e placa` compila; `pio run -e placa -t upload` grava; `pio device monitor` abre a serial; `pio test -e native` roda os testes no PC.

**Comentário.** O ambiente `native` só enxerga `lib/nucleo`, que não inclui nada da placa. As *flags* `-fsanitize` transformam defeitos de memória em erros imediatos nos testes (módulo 3).

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Aplique Kahn ao grafo do D2 e liste duas ordenações válidas; diga o que reconstrói quando só `util.h` muda.
- **A2** [GUIADO] Calcule o tempo de gravação de 1 310 720 bytes a 115 200 e a 921 600 baud (sem compressão) e a economia de tempo.
- **A3** [GUIADO] Monte a tabela de partições do D4 e confira alinhamentos e soma.
- **A4** [GUIADO] **Intercalado (módulo 3):** escreva, em linguagem natural, três casos de teste para uma função que lê um `uint32_t` *little-endian* de um vetor (incluindo o byte mais significativo ≥ 0x80), para rodar no `native`.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Reorganize um projeto hipotético com 3 000 linhas misturando `digitalWrite` com lógica de protocolo, de modo que o protocolo seja testável no PC. Descreva as interfaces (funções ou classes abstratas) que isolam o hardware.
- **B2** [EXPLORADOR] **Intercalado (módulo 1):** o repositório contém a pasta `.pio/` com 400 MB de compilação. Decida o que entra no `.gitignore`, remova do histórico sem perder o código e escreva a regra para o futuro.
- **B3** [SEM CONSULTA] Dado um grafo com 6 alvos e 7 arestas, escreva uma ordem topológica e mostre, com o algoritmo de Kahn, como detectar se uma aresta nova cria ciclo.

**Nível C (desafio)**

- **C1** Defina uma política de versões para um projeto de firmware: o que fixar, como atualizar, como saber que uma atualização não quebrou nada, e quando criar uma *tag*.
- **C2** **Intercalado (módulo 4):** mostre que, para uma gravação em 921 600 baud com 5% de erro de relógio entre o PC e a placa, a UART ainda funciona (reveja D4 do módulo 4) e calcule quanto isso muda o tempo total.

## Simulador (especificação)

**Pergunta:** como um sistema de compilação decide o que reconstruir?

**Modelo.** Um grafo de alvos com dependências e "conteúdo" (strings), um sistema que calcula o hash do conteúdo de cada fonte e reconstrói só o necessário. Regras: alvo derivado = função determinística (por exemplo, concatenar os conteúdos e aplicar hash).

**Hipóteses:** tempo de cada alvo constante e conhecido; sem concorrência (depois, com N trabalhadores).

**Parâmetros:** número de alvos (10 a 10⁴), densidade de arestas, tempo por alvo.

**Saídas:** ordem de construção, alvos reconstruídos, tempo total (serial e paralelo).

**Testes de validação obrigatórios:**
1. Toda aresta u → v tem u antes de v na ordem.
2. Sem mudança, nenhuma reconstrução.
3. Mudar um fonte reconstrói exatamente os descendentes dele.
4. Um ciclo é detectado e relatado.
5. Com 1 trabalhador o tempo é a soma; com infinitos é o caminho crítico.

**Experimentos:** preveja quantos alvos reconstruir quando um cabeçalho muito usado muda; medir. Compare tempo serial e paralelo com 4 trabalhadores.

**Limitações:** sem o custo real de compiladores, de E/S e de cache de disco.

## Projeto

**Modo:** [GUIADO] nos marcos 1 a 3, [EXPLORADOR] nos marcos 4 e 5.

**Objetivo:** criar um projeto com núcleo puro (CRC, mapa de bits, serialização do módulo 3), testes unitários rodando no PC e um programa para a placa que usa o mesmo núcleo.

**Restrições:** `platformio.ini` com dois ambientes e versões fixas; núcleo sem `#include <Arduino.h>`; pelo menos 10 testes; sem copiar o código do módulo 3 do gabarito.

**Critérios de aceitação:**
1. `pio test -e native` passa com 10 testes ou mais, sem avisos do compilador.
2. `pio run -e placa` compila e informa uso de flash e RAM; anote os valores.
3. Uma mudança proposital no núcleo (injetar um defeito) é detectada por pelo menos um teste (teste de mutação).
4. A gravação na placa funciona e a serial mostra uma mensagem de versão.
5. O `.gitignore` exclui os artefatos e o repositório clona e compila do zero.

**Marcos testáveis:** M1 estrutura; M2 testes do núcleo; M3 compilação para a placa; M4 teste de mutação; M5 clone limpo.

**Riscos e segurança:** a gravação pode falhar se a porta estiver ocupada; confira permissões de porta serial (apêndice D). Não grave sem antena se o programa ligar o rádio.

**Rubrica:** 0 a 2 por critério.

**Retrospectiva:** quanto tempo levou o primeiro clone limpo? Que dependência quebrou?

**Extensão "troque uma peça sem consulta":** adicione um terceiro ambiente para outra placa mudando só o `platformio.ini`.

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:arduino_cli|Arduino CLI e IDE}} | gerencia bibliotecas e placas, com menos controle sobre as flags e sem ambientes múltiplos nativos | simplicidade contra controle | [EXPLORADOR] compile o mesmo código nas duas ferramentas e compare tempo e tamanho |
| {{ref:espidf_build|ESP-IDF (CMake)}} | build oficial da Espressif baseado em CMake e componentes | acesso total ao SDK, em troca de maior complexidade | [EXPLORADOR] converta uma biblioteca do projeto em um componente |
| {{ref:zephyr|Zephyr RTOS (west)}} | sistema operacional com descrição de hardware em árvore de dispositivos | como abstrair hardware com uma árvore declarativa | [SEM CONSULTA] explique qual problema da camada de hardware a árvore de dispositivos resolve |
| {{ref:cmake|CMake}} | gerador de sistemas de construção genérico | o DAG do D2 em uma ferramenta universal | [EXPLORADOR] escreva um CMakeLists para o núcleo e rode os testes |

## Verificação sem consulta

**Quiz:**

1. Liste as cinco etapas do código ao chip.
2. O que o ligador faz?
3. Algoritmo de Kahn em quatro linhas.
4. O que `^1.4.2` aceita?
5. Onde fica a tabela de partições e qual o alinhamento de um aplicativo?
6. Que defeitos o ambiente `native` não encontra?
7. Fórmula do tempo de gravação por UART.
8. Para que serve fixar a versão da plataforma?

**Tarefa de reconstrução:** sem consultar, escreva um `platformio.ini` com os dois ambientes, um teste de uma função pura e o comando para executá-lo.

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
    A1: nós sem dependências primeiro. A3: some o tamanho de cada partição ao offset. B1: dependa de uma **interface**, não do hardware. B2: histórico e `.gitignore` são coisas diferentes.

!!! dica2 "Nível 2: estratégia"
    A1: escreva a tabela de graus de entrada. A3: offsets em hexadecimal; cada novo offset = anterior + tamanho. B2: use a ferramenta de reescrita de histórico do módulo 1.

!!! dica3 "Nível 3: primeiro passo"
    A1: graus de entrada: main.cpp 0, util.cpp 0, util.h 0, main.o 2, util.o 2, elf 2, bin 1. A2: 1 310 720·10/baud.

## Referências

- {{ref:platformio}}
- {{ref:pio_test}}
- {{ref:espidf_part}}
- {{ref:esptool}}
- {{ref:semver}}
- {{ref:unity|biblioteca de testes usada pelo PlatformIO}}
- {{ref:arduino_cli}}
- {{ref:espidf_build}}
- {{ref:zephyr}}
- {{ref:cmake}}
