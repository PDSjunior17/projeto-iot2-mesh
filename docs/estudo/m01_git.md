# Git: versionamento e controle de histórico

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Explicar o que é um objeto Git (*blob*, *tree*, *commit*) e **calcular à mão** o identificador de um *blob*.
2. Demonstrar por que alterar um commit antigo muda os identificadores de todos os descendentes.
3. Estimar a probabilidade de colisão de hashes com a aproximação do aniversário.
4. Criar um repositório, ramificar, mesclar, resolver conflito, reordenar histórico com *rebase*, desfazer erros com `reflog` e achar um defeito com `bisect`.
5. Evitar o erro mais caro em projetos com credenciais: **segredo commitado**.

Critério: resolver os problemas A e B com pelo menos 70% de acerto e executar o projeto sem consultar o gabarito.

## Pré-requisitos e diagnóstico

Pré-requisito: usar um terminal Linux (`cd`, `ls`, `cat`). Se falhar nas perguntas 1 e 2, leia o apêndice F (linha de comando).

Responda sem consultar:

1. O que `cd ..` faz?
2. O que o caractere `>` faz em `echo oi > a.txt`?
3. O que é uma função de hash criptográfica? Cite uma propriedade.
4. Quantos valores diferentes cabem em 160 bits?
5. Qual a diferença entre um arquivo e uma pasta, do ponto de vista do sistema operacional?

## Leituras-fonte

- {{ref:progit|capítulo 10, "Git Objects"}}
- {{ref:gitdocs|`git help tutorial`; `git help everyday`}}
- Para a probabilidade: {{ref:wiki_birthday|seção "Approximations"}}

## Derivação guiada

**Premissas:** uma função de hash H é determinística (mesma entrada, mesma saída) e, na prática, trata entradas diferentes como saídas independentes e uniformes. **[modelo]**

### D1. O identificador de um objeto (conteúdo endereça objeto)

O Git guarda cada versão de um arquivo como um objeto cujo nome é o hash do seu conteúdo precedido de um cabeçalho: **[fato]**

```text
id(blob) = SHA-1( "blob " ‖ tamanho_em_decimal ‖ 0x00 ‖ conteúdo )
```

**Passos demonstrados.** O arquivo `hello\n` tem 6 bytes (h, e, l, l, o, quebra de linha). A entrada do hash é, em bytes: `62 6c 6f 62 20 36 00 68 65 6c 6c 6f 0a`. Aplicando SHA-1 a esses 13 bytes obtém-se `ce013625030ba8dba906f756967f9e9ca394464a`. Dois arquivos com o mesmo conteúdo, em pastas e nomes diferentes, têm o **mesmo** id: o nome do arquivo não entra na conta; ele vive no objeto *tree*.

**Lacunas para você:**
- (a) Quantos bytes tem a entrada do hash para um arquivo de 1 000 bytes? Escreva a expressão do cabeçalho.
- (b) Por que o cabeçalho inclui o tamanho? O que aconteceria sem ele, quanto à resistência a ataques de extensão ou ambiguidade?
- (c) Calcule com `printf` e `sha1sum` o id de um arquivo vazio e compare com `git hash-object`.

### D2. O histórico é uma corrente (propriedade de Merkle)

Um objeto *commit* contém: o id da *tree* raiz, os ids dos pais, autor, data e mensagem. Logo o id do commit **depende dos ids dos pais**.

**Passos demonstrados.** Seja C₀ o primeiro commit (sem pai) e C₁ seu filho. id(C₁) = H(… ‖ id(C₀) ‖ …). Se mudarmos qualquer byte de C₀ (mensagem, autor, conteúdo), id(C₀) muda (hash com efeito avalanche). Como id(C₀) é entrada de C₁, id(C₁) também muda.

**Lacunas:**
- (a) Prove por **indução** em n que alterar C₀ muda id(Cₙ) para todo n ≥ 0 numa cadeia linear. Qual é o passo base? Qual é o passo indutivo?
- (b) E se o histórico tiver um *merge* com dois pais? Mostre que o resultado continua valendo para todo descendente.
- (c) Consequência prática: o que significa "reescrever o histórico" e por que quem já clonou percebe?

### D3. Probabilidade de colisão (aniversário)

Queremos a probabilidade de, entre n objetos, dois terem o mesmo hash de b bits. Seja N = 2ᵇ.

**Passos demonstrados.** Para n objetos com ids uniformes, a probabilidade de **nenhuma** colisão é o produto

```text
P(sem colisão) = (1 − 1/N)(1 − 2/N) … (1 − (n−1)/N)
```

Para x pequeno, ln(1 − x) ≈ −x. Então

```text
ln P ≈ −(1 + 2 + … + (n−1)) / N
```

**Lacunas:**
- (a) Use a soma dos n−1 primeiros inteiros para chegar a ln P ≈ −n(n−1)/(2N) ≈ −n²/(2N).
- (b) Isole n para uma probabilidade de colisão p: obtenha n ≈ √(2N · ln(1/(1−p))).
- (c) Para p pequeno, mostre que n ≈ √(2N·p).
- (d) Calcule log₂ n para N = 2¹⁶⁰ com p = 0,5 e com p = 10⁻¹⁸. Repita com N = 2²⁵⁶. Compare com o número de objetos de um repositório gigantesco (da ordem de 10⁹, ou seja, cerca de 2³⁰).

### D4. Mesclagem de três vias

Dados a base B (ancestral comum) e duas versões X (sua) e Y (do outro), o Git decide linha a linha: se só um lado mudou em relação a B, vale a mudança; se os dois mudaram a mesma região de modos diferentes, há **conflito**.

**Lacunas:**
- (a) Escreva a regra como uma função de três entradas por região: f(B, X, Y). Preencha a tabela-verdade para "igual" e "diferente".
- (b) Por que duas vias (só X e Y) não bastam para saber quem mudou?

## Perguntas de reflexão

Responda por escrito.

1. Por que o Git guarda o **conteúdo inteiro** de cada versão e não só as diferenças? Que vantagem isso traz para trocar de ramo?
2. Autoexplicação: por que o passo "id do commit depende do id do pai" implica que dois repositórios com o mesmo id de commit têm o mesmo histórico inteiro?
3. Um ramo (*branch*) é só um ponteiro de 40 caracteres para um commit. O que isso diz sobre o custo de criar mil ramos?
4. Qual a diferença entre `merge` e `rebase` quanto à forma do histórico e aos ids dos commits?
5. Por que apagar um arquivo com senha num commit novo **não** remove a senha do repositório?
6. Por que o arquivo `.gitignore` não protege um arquivo já rastreado?
7. Autoexplicação: no D3, por que a colisão acidental de SHA-1 não é o problema prático, mas colisões **construídas** são?
8. O que muda para a segurança do histórico se o Git usar SHA-256 em vez de SHA-1?

## Exemplo resolvido

**Tarefa:** criar um repositório, fazer dois ramos que editam a mesma linha, mesclar e resolver o conflito.

```bash
mkdir demo && cd demo && git init -b main
printf 'cor = azul\n' > config.txt
git add config.txt && git commit -m "config inicial"
git switch -c ramo-a
printf 'cor = verde\n' > config.txt && git commit -am "verde"
git switch main && git switch -c ramo-b
printf 'cor = vermelha\n' > config.txt && git commit -am "vermelha"
git merge ramo-a        # CONFLITO em config.txt
```

O arquivo fica assim, com marcadores:

```text
<<<<<<< HEAD
cor = vermelha
=======
cor = verde
>>>>>>> ramo-a
```

**Comentário.** A base B é "azul". Os dois lados mudaram a mesma linha para valores diferentes: f(B, X, Y) com X ≠ Y e ambos ≠ B é conflito. Resolve-se editando o arquivo para o valor desejado, removendo os marcadores, e executando `git add config.txt && git commit`. O commit resultante tem **dois pais**. Para conferir: `git log --graph --oneline` mostra o losango.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule, **sem Git**, o id do blob do arquivo `Rede LoRa\n` e confira com `git hash-object`.
- **A2** [GUIADO] Em um repositório novo, faça três commits e liste, com `git cat-file -p`, o conteúdo do último commit e da *tree* a que ele aponta. Identifique quais ids se repetem entre commits.
- **A3** [GUIADO] Use `git reflog` para recuperar um commit que você descartou com `git reset --hard HEAD~1`.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Um arquivo `.env` com senha foi commitado há 20 commits. Remova-o de **todo** o histórico, explique por que é preciso trocar a senha mesmo assim e como impedir que volte.
- **B2** [EXPLORADOR] Há um defeito introduzido em algum dos 64 commits entre `v1` e `v2`. Use `git bisect` e calcule o número **máximo** de passos de teste. Generalize para n commits.
- **B3** [SEM CONSULTA] Sem calculadora, estime log₂ n de colisão com 50% para um hash de 128 bits e explique o que sobra de segurança se você precisa de 10⁻¹⁸ de risco.

**Nível C (desafio)**

- **C1** Projete as regras de um repositório para um projeto com firmware, aplicativo e servidor que compartilham um protocolo: onde ficam os vetores de teste, como evitar que segredos entrem, quais arquivos gerados ficam fora, como nomear ramos e *tags*. Justifique cada regra por um risco concreto.
- **C2** Mostre, com a expressão de D3, que a probabilidade de colisão **entre repositórios** (união de dois conjuntos de n objetos) cresce como (2n)²/2N, e discuta se isso importa para um servidor que hospeda um milhão de repositórios.

## Simulador (especificação)

**Pergunta:** como o Git transforma conteúdo em identificadores e histórico em grafo?

**Modelo.** Um armazém de objetos (mapa id → bytes) com três tipos: *blob*, *tree* (lista ordenada de nome, modo, id) e *commit* (tree, pais, autor, data, mensagem). Operações: `adicionar(conteudo)`, `criar_tree(entradas)`, `commit(tree, pais, msg)`, `ramo(nome, commit)`, `mesclar(a, b)` (três vias em linhas).

**Hipóteses explícitas:** só arquivos de texto; sem permissões; um único autor; SHA-1 da biblioteca padrão; sem compressão.

**Parâmetros:** número de commits (1 a 10⁴), tamanho dos arquivos (0 a 10⁶ bytes).

**Saídas:** ids, grafo (lista de pais), resultado da mesclagem com conflitos marcados.

**Testes de validação obrigatórios:**
1. O id do blob vazio é `e69de29bb2d1d6434b8b29ae775ad8c2e48c5391`.
2. O id de `hello\n` bate com o do `git hash-object` real.
3. Duplicar um arquivo não aumenta o número de objetos.
4. Alterar um byte do primeiro commit muda todos os ids descendentes (invariante de D2).
5. Mesclar um ramo com ele mesmo devolve o mesmo commit.

**Experimentos:** preveja quantos objetos novos um commit que muda 1 de 100 arquivos cria (resposta: 1 *blob* + as *trees* no caminho + 1 *commit*); depois meça. Varie o tamanho e compare com a previsão.

**Limitações:** não modela compressão em *packfiles*, deltas, nem protocolos de rede.

## Projeto

**Modo:** [GUIADO] nos marcos 1 a 3, [EXPLORADOR] nos marcos 4 e 5.

**Objetivo:** montar o repositório do seu futuro projeto com disciplina de segredos e de histórico.

**Restrições:** apenas Git e um editor; sem interface gráfica; sem tutorial aberto ao fazer o marco 5.

**Critérios de aceitação:**
1. `git log --graph` mostra ao menos um *merge* com conflito resolvido.
2. Existe `.gitignore` cobrindo `.env`, chaves, binários gerados e pastas de dependências; `git status` não lista nenhum arquivo secreto.
3. Um *hook* `pre-commit` recusa commits que contenham o texto `BEGIN PRIVATE KEY` ou a palavra `password=` (escreva você o teste).
4. Um `bisect` automatizado (`git bisect run`) encontra um defeito plantado em até ⌈log₂ n⌉ passos.
5. Um segredo plantado de propósito é removido de todo o histórico e o procedimento está documentado.

**Marcos testáveis:** M1 repositório com 10 commits; M2 dois ramos mesclados; M3 `.gitignore` e hook; M4 `bisect run`; M5 remoção do segredo.

**Riscos e segurança:** faça tudo num repositório de teste, **nunca** com segredos reais. Reescrever histórico exige cópia de segurança do repositório antes.

**Rubrica de autoavaliação:** 0 a 2 pontos por critério (0 não fez, 1 fez com ajuda, 2 fez sem consulta).

**Retrospectiva:** o que travou? Quanto tempo cada marco levou? Que comando você ainda não domina?

**Extensão "troque uma peça sem consulta":** refaça o marco 2 com `rebase` em vez de `merge` e descreva a diferença no grafo.

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:mercurial|Mercurial}} | histórico igualmente distribuído, mas com comandos mais uniformes e sem índice (*staging area*) | uma interface diferente sobre o mesmo modelo de grafo de revisões | [EXPLORADOR] repita o exemplo resolvido em Mercurial e liste o que mudou |
| {{ref:fossil|Fossil}} | repositório num único arquivo SQLite, com tíquetes e *wiki* no mesmo lugar | o controle de versão como banco de dados | [EXPLORADOR] descreva como fica a recuperação de um arquivo em cada modelo |
| {{ref:pijul|Pijul}} | modela **mudanças** (*patches*) e não instantâneos; mesclar é comutativo | outra teoria de mesclagem, sem a noção de "base" | [SEM CONSULTA] explique por que D4 precisa de uma base e o modelo de *patches* tenta dispensá-la |
| Controle de versão centralizado (Subversion) | um servidor guarda o histórico; cada cópia de trabalho não tem o histórico | o que se perde e o que se ganha sem repositório local completo | [EXPLORADOR] liste três tarefas que o Git faz offline e o modelo centralizado não |

As comparações sobre Subversion e sobre detalhes dos projetos acima são `SEM_FONTE` neste livro além do que as páginas oficiais citadas descrevem: confira antes de afirmar.

## Verificação sem consulta

**Quiz** (responda em 10 minutos, sem ver o texto):

1. Escreva a fórmula do id de um *blob*.
2. O que entra no id de um commit?
3. Por que mudar um commit antigo muda os descendentes?
4. O que é um ramo?
5. Fórmula aproximada de n para colisão com probabilidade p e N possibilidades.
6. Qual a diferença entre `git reset --hard` e `git revert`?
7. Por que `.gitignore` não protege arquivo já rastreado?
8. Quantos passos no máximo para achar um defeito em 1 000 commits com `bisect`?

**Tarefa de reconstrução:** com o terminal limpo e sem consultar, crie um repositório, gere um conflito entre dois ramos, resolva, e demonstre com `git cat-file` que o commit de *merge* tem dois pais.

## Registro

| Campo | Valor |
|---|---|
| Nível A: acertos / total | |
| Nível B: acertos / total | |
| Nível C: acertos / total | |
| Diagnóstico: acertos / 5 | |
| Tempo gasto (horas) | |
| Bloqueios principais | |
| Dívida cognitiva (o que você usou sem entender) | |

Lembre-se do checklist de verificação humana da apresentação.

## Dicas em três níveis

O gabarito está em `livro_de_estudo_gabarito.pdf`. Antes dele, use as dicas:

!!! dica1 "Nível 1: conceito"
    A1: o id depende de um cabeçalho e do conteúdo. B1: o histórico é imutável por construção, então "apagar" é reescrever. B2: cada teste elimina metade dos candidatos.

!!! dica2 "Nível 2: estratégia"
    A1: monte os bytes com `printf` e passe por `sha1sum`. B1: existe a ferramenta `git filter-repo` e também a rota manual com `git filter-branch`; compare os custos. B2: busca binária.

!!! dica3 "Nível 3: primeiro passo"
    A1: `printf 'blob 10\0Rede LoRa\n' | sha1sum` (confira que 10 é o tamanho). B2: marque `git bisect start`, `git bisect bad`, `git bisect good v1`.

## Referências

- {{ref:progit|capítulos 2, 3, 7 e 10}}
- {{ref:gitdocs|`gittutorial`, `giteveryday`, `git-bisect`, `git-reflog`}}
- {{ref:wiki_birthday|aproximação usada em D3}}
- {{ref:mercurial}}
- {{ref:fossil}}
- {{ref:pijul}}
