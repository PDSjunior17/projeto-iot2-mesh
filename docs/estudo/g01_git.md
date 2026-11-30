# Gabarito do módulo 1: Git

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) A entrada é `blob 1000` (9 bytes de texto e espaço: "blob " tem 5, "1000" tem 4) + 1 byte `0x00` + 1000 bytes = **1 010 bytes**. Expressão do cabeçalho: `"blob " ‖ "1000" ‖ 0x00`.
(b) O tamanho no cabeçalho dá um **delimitador não ambíguo** entre cabeçalho e conteúdo e amarra o id ao tamanho. Sem ele, "blob" + conteúdo poderia ser lido de mais de uma forma e tipos diferentes poderiam colidir por construção (um *blob* e uma *tree* com os mesmos bytes). O prefixo com o tipo também impede que um blob seja confundido com um commit. **[convenção]**
(c) `printf 'blob 0\0' | sha1sum` dá `e69de29bb2d1d6434b8b29ae775ad8c2e48c5391`, igual a `git hash-object /dev/null`.

**D2.**
(a) Base (n = 0): alterar C₀ muda id(C₀) por hipótese de efeito avalanche. Passo indutivo: se id(Cₙ) mudou e Cₙ₊₁ contém id(Cₙ) como parte da entrada do seu hash, então, com a mesma lógica da base, id(Cₙ₊₁) muda. Logo vale para todo n.
(b) Em um commit com dois pais, ambos os ids entram na entrada do hash. Se **qualquer** dos ancestrais mudou, pelo menos um id de pai mudou, então o id do filho muda. Por indução sobre a distância ao ancestral alterado, vale para todo descendente em qualquer grafo acíclico.
(c) "Reescrever o histórico" é criar commits novos com ids novos. Quem já clonou tem os ids antigos e o remoto agora tem outros: a comparação falha e o Git recusa o envio sem `--force`.

**D3.**
(a) 1 + 2 + … + (n−1) = n(n−1)/2. Logo ln P ≈ −n(n−1)/(2N) ≈ −n²/(2N) para n grande.
(b) P(colisão) = 1 − P(sem colisão) = p. Então P(sem colisão) = 1 − p = e^(−n²/2N), logo n² = 2N · ln(1/(1−p)), ou n ≈ √(2N ln(1/(1−p))).
(c) Para p pequeno, ln(1/(1−p)) ≈ p, então n ≈ √(2Np).
(d) Calculado por programa:

| Bits | p | log₂ n |
|---|---|---|
| 160 | 0,5 | **80,24** |
| 160 | 10⁻¹⁸ | **50,60** |
| 256 | 0,5 | **128,24** |
| 256 | 10⁻¹⁸ | **98,60** |

Um repositório com 10⁹ objetos tem log₂ n ≈ 30, muito abaixo de 50,6: a colisão **acidental** não é o risco prático.

**D4.**
(a) f(B, X, Y): se X = Y, resultado X; se X = B, resultado Y; se Y = B, resultado X; caso contrário, **conflito**.
(b) Com duas vias você sabe que X e Y diferem, mas não **quem** alterou: não distingue "só eu mudei" de "só o outro mudou". A base resolve isso.

## Reflexão (respostas de referência)

1. Guardar instantâneos completos torna a troca de ramo uma leitura de uma *tree*, sem reaplicar uma cadeia de diferenças. O custo é espaço, reduzido por compressão e *packfiles* (que usam deltas por baixo). **[fato]**
2. Pela corrente de hashes: se os ids de commit são iguais, a entrada do hash é igual, inclusive os ids dos pais, e por indução todo o histórico é igual (supondo ausência de colisão).
3. Criar um ramo é gravar um arquivo de 41 bytes: o custo é desprezível; mil ramos são mil ponteiros. **[fato]**
4. `merge` preserva os commits e cria um novo com dois pais (histórico em losango). `rebase` recria os commits sobre outra base, com **ids novos**, e deixa o histórico linear.
5. O commit antigo continua no histórico e qualquer pessoa pode lê-lo. Só reescrever o histórico e trocar a senha resolve.
6. `.gitignore` só afeta arquivos **não rastreados**. Um arquivo já rastreado precisa de `git rm --cached`.
7. Para achar uma colisão por acaso são precisos cerca de 2⁸⁰ objetos; um atacante, porém, explora a **estrutura** da função e constrói duas entradas de propósito com muito menos trabalho. O modelo do aniversário assume saídas aleatórias; o ataque construído não segue esse modelo. **[fato]**
8. Com 256 bits o custo de colisão cresce e o espaço de ids fica maior, mas o Git ainda mistura repositórios SHA-1 e SHA-256 com cuidado; a migração é parcial. A garantia de integridade fica mais forte. **SEM_FONTE:** confira a situação atual na documentação do Git.

## Problemas

**A1.** `printf 'blob 10\0Rede LoRa\n' | sha1sum` → `f3ae6bdf5628fb2ada0beb181df5cfd7b36413bb`. Conferência: `printf 'Rede LoRa\n' | git hash-object --stdin` dá o mesmo valor.

**A2.** O commit lista `tree`, `parent`, `author`, `committer` e a mensagem. Entre dois commits que mudam só um arquivo, o id da *tree* raiz muda, mas os ids dos *blobs* dos arquivos intactos se repetem: o Git reutiliza objetos.

**A3.** `git reflog` mostra `HEAD@{1}`; `git reset --hard HEAD@{1}` (ou `git branch recuperado <id>`) recupera o commit. Ele ainda existe até a coleta de lixo.

**B1.** Rota com `git filter-repo --path .env --invert-paths`. Explicação: o arquivo continua em clones, em *forks* e em caches, então o segredo deve ser **considerado comprometido** e trocado. Prevenção: `.gitignore`, *hook* `pre-commit`, varredura de segredos. A resposta completa deve citar o risco e a troca da senha.

**B2.** Com 64 candidatos, cada teste divide o intervalo ao meio: **⌈log₂ 64⌉ = 6** testes no máximo. Em geral, **⌈log₂ n⌉**.

**B3.** log₂ n ≈ (1 + 128 + log₂ ln 2)/2 ≈ (129 − 0,53)/2 ≈ **64,2** para p = 0,5. Para p = 10⁻¹⁸: log₂(10⁻¹⁸) ≈ −59,8, então log₂ n ≈ (129 − 59,8)/2 ≈ **34,6**, ou cerca de 2,6·10¹⁰ objetos. Para 10⁻¹⁸ com 10⁹ objetos (2³⁰) isso **não** é suficiente em 128 bits; precisa-se de 160 bits ou mais.

**C1.** Resposta aberta. Uma resposta boa tem: pasta de vetores de teste versionada e compartilhada; `.gitignore` para `.env`, chaves, `build/`, `node_modules/`, `.dart_tool/`; *hook* de segredos; nomes de ramos por tarefa; *tags* de versão do protocolo; justificativa de risco por regra (ex.: "vetores únicos evitam divergência de formato entre firmware e app").

**C2.** O conjunto tem 2n objetos distintos; o número de pares é ≈ (2n)²/2, logo P ≈ (2n)²/(2N). Para 10⁶ repositórios com 2³⁰ objetos distintos cada, n_total ≈ 2⁵⁰: P ≈ 2¹⁰⁰/2¹⁶¹ = **2⁻⁶¹**, desprezível para SHA-1 contra acidente. Lembre que conteúdo **idêntico** compartilha o mesmo id legitimamente; colisão é conteúdo **diferente** com o mesmo id.

## Quiz

1. `SHA-1("blob " ‖ tamanho ‖ 0x00 ‖ conteúdo)`.
2. id da *tree*, ids dos pais, autor, data, mensagem.
3. Porque o id do pai entra no hash do filho (corrente).
4. Um ponteiro para um commit.
5. n ≈ √(2N ln(1/(1−p))) ≈ √(2Np).
6. `reset --hard` move o ramo e descarta o trabalho; `revert` cria um commit novo que desfaz outro, preservando o histórico.
7. Porque `.gitignore` só vale para arquivos não rastreados.
8. ⌈log₂ 1000⌉ = **10**.

**Reconstrução.** Critério: `git cat-file -p <merge>` mostra duas linhas `parent`.
