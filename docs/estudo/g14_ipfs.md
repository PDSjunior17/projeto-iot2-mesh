# Gabarito do módulo 14: IPFS

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare. Os CIDs e valores foram conferidos contra um nó kubo real e por programa.

## Derivação guiada

**D1.**
(a) Se H é resistente a colisão, achar duas entradas diferentes com o mesmo hash é computacionalmente inviável. Então o endereço (hash) determina o conteúdo: um servidor que entrega bytes cujo hash não bate com o endereço pedido é detectado pelo cliente ao recomputar o hash.
(b) Não garante disponibilidade (alguém precisa ter o arquivo), autoria, confidencialidade (quem sabe o CID lê), nem qualidade do conteúdo.
(c) Mudou um byte, mudou o hash. "O mais recente" exige um **nome mutável** (um ponteiro que aponta para o CID atual: DNS, IPNS ou uma mensagem assinada).

**D2.**
(a) log₂ de 0x1220·2²⁵⁶ = 268,18 bits; 268,18/5,858 = 45,78, logo **46** caracteres.
(b) O primeiro valor (0x1220·2²⁵⁶) vira `QmNL…` e o último (0x1221·2²⁵⁶ − 1) vira `QmfZ…`, ambos com 46 caracteres: toda a faixa começa com `Qm`.
(c) A entrada do hash é o bloco `0a 0c 08 02 12 06 68 65 6c 6c 6f 0a 18 06` (14 bytes: um nó dag-pb cujo dado é uma mensagem UnixFS tipo arquivo, com o conteúdo `hello\n` e tamanho 6). SHA-256 = `a568e404d8eadaec925ac3bc1b36259c0f6d70000d729cd918c46a836f497657`. Base 58 de `12 20 ‖ digest` = `QmZULkCELmmk5XNfCgTnCyFgAVxBRBXyDHGGMVoLFLiXEN` ✓.
(d) Evita caracteres que se confundem (0, O, I, l) e símbolos que atrapalham a seleção por duplo clique (+, /).

**D3.**
(a) 200 MiB = 209 715 200 bytes → **800** pedaços; 200 MiB + 16 bytes → **801** pedaços (o 801º tem 16 bytes). Nós internos: ⌈801/174⌉ = **5**, mais a raiz com 5 *links*: **2 níveis** acima das folhas.
(b) ⌈log₂ 801⌉ = 10 hashes irmãos → **320 bytes**. O verificador recalcula o hash do pedaço, combina com o irmão do nível 1, depois com o do nível 2, e assim até a raiz; se o resultado igualar o CID da raiz, o pedaço pertence ao arquivo.
(c) 801·45 ≈ 36 kB, ≈ **0,017%** de 200 MiB.
(d) Cada pedaço tem hash próprio: dá para baixar só o que falta, verificar cada pedaço isolado e retomar sem recomeçar.

**D4.**
(a) x ⊕ z = (x ⊕ y) ⊕ (y ⊕ z), e para inteiros não negativos a ⊕ b ≤ a + b (o XOR é a soma sem os "vai-um"). Logo d(x, z) ≤ d(x, y) + d(y, z).
(b) Cada passo contata um nó do balde correspondente ao primeiro bit em que o alvo difere; esse nó compartilha um bit a mais de prefixo com o alvo, e a distância cai pelo menos pela metade.
(c) ⌈log₂ N⌉: **10**, **20** e **30** passos.
(d) A "responsabilidade" por um conteúdo é determinística (os nós de menor distância), sem coordenador central.

**D5.**
(a) O servidor tem: bytes cifrados, tamanho (+ 16), horário, endereço de origem. Não consegue ler o conteúdo, nem forjar um conteúdo que passe na tag.
(b) A semente é aleatória por arquivo, então o mesmo arquivo cifrado duas vezes gera bytes (e CIDs) diferentes: perde-se a deduplicação e há mais espaço usado.
(c) *Pin* diz ao nó para manter o bloco; sem *pin*, a coleta de lixo pode apagá-lo. Retenção de 30 dias: um índice com a data de envio, uma rotina que remove o *pin* dos vencidos e executa a coleta.
(d) Abrir a 4001 deixa outros nós buscarem e replicarem seus blocos; o conteúdo está cifrado, mas aumenta tráfego e exposição; um *gateway* público serve qualquer CID que alguém peça, inclusive o seu.
(e) Multihash = 34 bytes contra 46 caracteres de texto: economia de 12 bytes por referência. O CID v0 se reconstrói com `base58(multihash)`.

## Reflexão (referência)

1. Na web o endereço aponta para um servidor que pode mudar ou sumir; por conteúdo, qualquer cópia serve, mas alguém precisa tê-la (disponibilidade).
2. A prova de inclusão traz os hashes irmãos no caminho até a raiz; basta conhecer a raiz.
3. O IPFS não obriga ninguém a guardar nada; sem *pin* o conteúdo some.
4. Cifrar antes muda os bytes e, portanto, o hash; o servidor só vê o cifrado.
5. Ambos endereçam objetos pelo hash em um grafo; o Git guarda histórico de versões e o IPFS distribui conteúdo e pedaços.
6. O CID é a única "senha" de leitura: quem o conhece lê.
7. O tamanho aproximado do arquivo e se dois arquivos são idênticos.
8. HTTP é mais simples e dá controle de acesso e nomes; perde verificação por conteúdo e portabilidade entre servidores.

## Problemas

**A1.** `QmatYkNGZnELf8cAGdyJpUca2PyY4szai3RHyyWofNY1pY` (46 caracteres, prefixo `Qm`). Não é um CID resolvível de um arquivo, porque a entrada do hash foi o texto "abc" e não o bloco do grafo.

**A2.** 1 MiB: 4 pedaços; 100 MiB: 400 pedaços e ⌈400/174⌉ = 3 nós no nível 1; 1 GiB: 4 096 pedaços e 24 nós no nível 1. Profundidade acima das folhas: 1, 2 e 2.

**A3.** d(x, y) = 1010 ⊕ 0110 = 1100 = 12; d(y, z) = 0110 ⊕ 0011 = 0101 = 5; d(x, z) = 1010 ⊕ 0011 = 1001 = 9. 12 + 5 = 17 ≥ 9 ✓.

**A4.** 3 000 = 51·58 + 42; 51 → `t`, 42 → `j` (alfabeto base 58 sem 0, O, I, l): **`tj`**. Função: converta os bytes em um inteiro; divida por 58 guardando restos; prefixe um `1` para cada byte inicial igual a zero.

**B1.** Resultado conferido no D2(c).

**B2.** Resposta aberta; critérios: semente aleatória, AEAD (módulo 9), envio só do cifrado, o hash conferido e a tag conferida; teste negativo com um byte alterado no servidor.

**B3.** Folhas 0 a 7, pedaço 5 (índice a partir de 0): hashes necessários: folha 4 (irmão), hash(6, 7) e hash(0, 1, 2, 3) — **3 hashes** = log₂ 8.

**C1.** Resposta aberta; ponto-chave: reservar espaço para envios em andamento; um arquivo de 3 GiB × 5 simultâneos = 15 GiB de 16 GiB; limite global de envios simultâneos e cota por usuário; recusar quando livre < reserva.

**C2.** IPFS: verificação de integridade por hash e retomada por pedaço; custo: um serviço a mais (nó) e a coleta de lixo. HTTP simples: menos peças, mas confia no servidor. O túnel não muda a integridade (o aplicativo verifica a tag).

## Quiz

1. Local diz onde; conteúdo diz o quê (hash).
2. `12 20 ‖ digest de 32 bytes` (34 bytes).
3. Porque a faixa de valores com prefixo `12 20` escrita em base 58 começa com `Qm`.
4. ⌈n/262 144⌉.
5. ⌈log₂ n⌉ hashes.
6. XOR; ≈ log₂ N passos.
7. Bytes cifrados, tamanho, horário e origem.
8. *Pin* mantém o bloco; a coleta de lixo apaga os não fixados.

**Reconstrução.** Baixe os bytes; recalcule o hash e compare com o CID; decifre e confira a tag. Para um pedaço, peça os hashes irmãos até a raiz, recompute e compare com a raiz.
