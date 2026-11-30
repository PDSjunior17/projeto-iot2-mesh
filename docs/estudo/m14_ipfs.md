# IPFS e armazenamento endereçado por conteúdo

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Contrastar endereçamento por **local** (URL) e por **conteúdo** (hash), e dizer que garantias o segundo dá.
2. Montar um **multihash** e um **CID v0** à mão, converter para base 58 e explicar por que todo CID v0 começa com `Qm` e tem 46 caracteres.
3. Calcular a estrutura de um arquivo no IPFS: pedaços, nós do grafo, profundidade e sobrecarga.
4. Explicar a **árvore de Merkle**, as provas de inclusão e o custo de verificar um pedaço.
5. Explicar a métrica XOR do Kademlia e a busca em O(log N) passos.
6. Projetar um armazenamento de arquivos com **cifra no cliente**: o que o servidor vê, o que ele não vê, como é feito o *pin*, a retenção e a coleta de lixo, e o que se perde (deduplicação).

Critério: 70% dos problemas A e B; projeto com envio, recuperação por hash e prova de integridade.

## Pré-requisitos e diagnóstico

Módulos 1, 9 e 13.

1. Como o Git identifica um arquivo?
2. O que é uma árvore (estrutura de dados)?
3. O que é o XOR bit a bit e quanto vale 1011 ⊕ 0110?
4. Quantos bits tem um hash SHA-256 e quantos bytes?
5. O que é a conversão de um número entre bases?

## Leituras-fonte

- {{ref:ipfs|conceitos: endereçamento por conteúdo, CID, DAG}}
- {{ref:cid_spec|especificação de CID}}, {{ref:multihash|multihash}}
- {{ref:kubo_rpc|API RPC do kubo, o nó de referência}}
- {{ref:kademlia|artigo original do Kademlia}}
- {{ref:wiki_merkle|árvores de Merkle}}

## Derivação guiada

**Premissas:** a função de hash é resistente a colisão e a pré-imagem; os nós podem ser maliciosos, mas não quebram a função de hash. **[modelo]**

### D1. Endereçamento por conteúdo

**Passos demonstrados.** Em uma URL, o endereço diz **onde** está o arquivo; quem controla o servidor pode trocar o conteúdo e o endereço continua o mesmo. No IPFS o endereço é o **hash** do conteúdo: o mesmo conteúdo tem o mesmo endereço em qualquer lugar, e quem baixa pode **verificar** o que recebeu recomputando o hash, sem confiar em quem enviou.

**Lacunas:**
- (a) Mostre que, se o hash for resistente a colisão, dois arquivos diferentes não têm o mesmo endereço (a menos de uma probabilidade desprezível), e conclua que um servidor não pode entregar conteúdo diferente sob o mesmo endereço sem ser detectado.
- (b) O que o endereço **não** garante? (disponibilidade, autoria, confidencialidade, que o conteúdo seja "bom")
- (c) Por que o endereço de um arquivo editado muda, e como se resolve "o arquivo mais recente" (nomes mutáveis)?

### D2. Multihash, CID v0 e base 58

**Passos demonstrados.** Um **multihash** é `código ‖ tamanho ‖ digest`: para SHA-256 o código é 0x12, o tamanho 0x20 (32) e o digest 32 bytes: **34 bytes**. O **CID v0** é o multihash escrito em **base 58** (alfabeto sem 0, O, I, l). Conversão: trate os bytes como um inteiro grande n e divida repetidamente por 58, tomando os restos; cada byte `0x00` inicial vira o caractere `1`.

**Lacunas:**
- (a) O valor do multihash é aproximadamente 0x1220·2²⁵⁶ ≈ 2^268,18. Quantos caracteres de base 58 são necessários (log₂ 58 = 5,858)? Verifique que dá 46.
- (b) Mostre que a faixa de valores 0x1220·2²⁵⁶ a 0x1221·2²⁵⁶ − 1 sempre começa com "Qm" (calcule o primeiro e o último caractere de cada extremo).
- (c) Calcule à mão ou por programa o multihash do arquivo `hello\n` (a entrada do hash **não** é o texto, e sim o bloco do grafo; veja o gabarito) e confira com o CID `QmZULkCELmmk5XNfCgTnCyFgAVxBRBXyDHGGMVoLFLiXEN`.
- (d) Por que a base 58 e não a base 64? (evitar caracteres ambíguos; selecionar texto por duplo clique)

### D3. Pedaços, grafo de Merkle e profundidade

**Passos demonstrados.** Um arquivo grande é dividido em **pedaços** (padrão: 256 KiB = 262 144 bytes). Cada pedaço vira um nó-folha com seu hash. Os hashes das folhas são agrupados em nós internos (cada nó guarda até um número máximo de *links*, padrão 174 no desenho balanceado, a confirmar na documentação) e assim por diante até a **raiz**, cujo hash é o CID do arquivo. Qualquer alteração em um pedaço altera todos os hashes até a raiz (como a corrente de commits do Git).

**Lacunas:**
- (a) Calcule o número de pedaços de um arquivo de 200 MiB e de um de 200 MiB + 16 bytes (cifrado). Calcule o número de nós internos e a profundidade com 174 *links* por nó.
- (b) A **prova de inclusão** de um pedaço entre n folhas em uma árvore binária de Merkle tem ⌈log₂ n⌉ hashes irmãos. Calcule o tamanho da prova para n = 801 com hashes de 32 bytes, e explique como o verificador usa a prova para confirmar que o pedaço pertence à raiz.
- (c) Estime a sobrecarga de armazenamento dos *links* (≈ 45 bytes por *link*) para 801 pedaços.
- (d) Que vantagem o pedaço traz para **baixar partes de um arquivo** e **retomar** uma transferência interrompida?

### D4. Descoberta: Kademlia

**Passos demonstrados.** Cada nó e cada conteúdo têm um identificador de 256 bits. A **distância** é d(x, y) = x ⊕ y, lida como inteiro. Propriedades: d(x, x) = 0; simetria; **desigualdade triangular** d(x, z) ≤ d(x, y) + d(y, z) (porque x ⊕ z = (x ⊕ y) ⊕ (y ⊕ z) e a ⊕ b ≤ a + b); **unidirecionalidade**: para um x e uma distância Δ, existe exatamente um y com d(x, y) = Δ. Cada nó guarda "baldes" de contatos por prefixo; uma busca converge em ≈ log₂ N passos.

**Lacunas:**
- (a) Prove a desigualdade triangular acima.
- (b) Explique por que a busca encurta a distância pelo menos pela metade a cada passo (cada passo corrige ao menos um bit do prefixo).
- (c) Calcule o número de passos para N = 10³, 10⁶ e 10⁹ nós.
- (d) Por que o nó **responsável** por um conteúdo é "o mais próximo em XOR", e que problema isso resolve (nenhum servidor central)?

### D5. Cifra no cliente e retenção

**Passos demonstrados.** Para guardar arquivos privados em um nó que você não controla totalmente: o cliente gera uma **semente aleatória**, cifra o arquivo com um AEAD (módulo 9), envia **só o cifrado** e guarda localmente (ou na mensagem ao destinatário) o CID e a semente. O servidor vê bytes cifrados, o tamanho (+16 bytes de tag) e o horário. O destinatário baixa pelo CID, **verifica o hash** e decifra; uma adulteração é detectada duas vezes: pelo hash e pela tag.

**Lacunas:**
- (a) Que informação o servidor tem? O que ele **não** consegue fazer?
- (b) Por que a semente aleatória por arquivo **elimina a deduplicação** (dois envios do mesmo arquivo geram CIDs diferentes) e qual o custo?
- (c) O que é *pin* e coleta de lixo? Como uma retenção de 30 dias é implementada (índice com data + `pin rm` + coleta)?
- (d) Quais as consequências de abrir a porta de rede do IPFS (4001) ao mundo para um conteúdo cifrado? E de um *gateway* público?
- (e) Compare a "referência" mínima que uma mensagem LoRa deve carregar (multihash de 34 bytes + semente de 32 + nome curto) com o CID textual de 46 caracteres: quantos bytes economiza? Reconstrua o CID v0 a partir do multihash.

## Perguntas de reflexão

1. Por que "links quebrados" são comuns na web e menos prováveis com endereços por conteúdo? Que problema novo aparece (disponibilidade)?
2. Autoexplicação: por que a árvore de Merkle permite verificar um pedaço sem ter o arquivo inteiro?
3. Por que o IPFS não é, por si só, um armazenamento "permanente"?
4. Autoexplicação: por que cifrar **antes** de endereçar muda o CID e protege o conteúdo?
5. Em que se parece o IPFS com o Git (módulo 1) e em que diferem?
6. Por que o conteúdo de um CID público pode ser lido por qualquer um que saiba o CID?
7. Que informação um CID vaza (tamanho do arquivo, igualdade com outro arquivo)?
8. Quais as vantagens e desvantagens de usar um servidor de arquivos comum (HTTP) para a mesma tarefa?

## Exemplo resolvido

**Tarefa:** conferir o CID de um arquivo pequeno e a estrutura de um arquivo de 1 MiB.

1. `hello\n` é um arquivo de 6 bytes. O bloco do grafo (dag-pb com a mensagem UnixFS) tem 14 bytes: `0a 0c 08 02 12 06 68 65 6c 6c 6f 0a 18 06`.
2. SHA-256 desse bloco: `a568e404…7657`. Multihash: `12 20` seguido do digest.
3. Em base 58: `QmZULkCELmmk5XNfCgTnCyFgAVxBRBXyDHGGMVoLFLiXEN`, o mesmo que o `ipfs add` produz.
4. Um arquivo de 1 MiB tem ⌈1 048 576/262 144⌉ = 4 pedaços e um nó raiz com 4 *links*.

**Comentário.** O CID é do **bloco do grafo** (que carrega o conteúdo mais metadados), não do SHA-256 do arquivo puro. Por isso `sha256sum` do arquivo não dá o CID.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule base 58 do multihash `12 20 ‖ SHA-256("abc")` e confira o prefixo e o comprimento.
- **A2** [GUIADO] Calcule o número de pedaços e a profundidade de arquivos de 1 MiB, 100 MiB e 1 GiB com pedaços de 256 KiB e 174 *links* por nó.
- **A3** [GUIADO] Calcule d(x, y) para x = 1010, y = 0110 e z = 0011, e confira a desigualdade triangular.
- **A4** [GUIADO] **Intercalado (módulo 3):** converta o inteiro 3 000 para base 58 à mão, usando restos sucessivos, e escreva a função geral com tratamento dos bytes iniciais iguais a zero.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Implemente a conversão base 58 e o multihash, e reproduza o CID do `hello\n` construindo o bloco do grafo à mão.
- **B2** [EXPLORADOR] **Intercalado (módulo 9):** implemente o envio com cifra no cliente: gera semente, cifra, envia, recebe o identificador, e na recepção verifica o hash e decifra; mostre que alterar um byte no servidor é detectado.
- **B3** [SEM CONSULTA] Calcule a prova de inclusão para o pedaço 5 entre 8 folhas e mostre os hashes necessários.

**Nível C (desafio)**

- **C1** Projete a retenção de um servidor de arquivos de 16 GiB de disco: tamanho máximo por arquivo, cota por usuário, retenção de 30 dias, coleta de lixo, e o que acontece com o espaço quando um envio simultâneo de 5 arquivos de 3 GiB chega.
- **C2** **Intercalado (módulo 13):** compare o IPFS com um servidor HTTP simples sob o mesmo túnel: o que muda no desempenho (primeiro byte, retomada), na integridade e no custo operacional?

## Simulador (especificação)

**Pergunta:** como o endereçamento por conteúdo e a busca por XOR se comportam em redes de N nós?

**Modelo.** (1) Um armazém de blocos endereçados por hash, com pedaços e raiz de Merkle e provas de inclusão; (2) uma rede Kademlia em memória com N nós, tabelas por prefixo e buscas iterativas.

**Hipóteses:** nós honestos (versão 1); sem latência (versão 1).

**Parâmetros:** N de 10 a 10⁵, tamanho de pedaço, k de cada balde.

**Saídas:** CID, estrutura do grafo, número de saltos da busca, taxa de sucesso.

**Testes de validação obrigatórios:**
1. O CID do `hello\n` é `QmZULkCELmmk5XNfCgTnCyFgAVxBRBXyDHGGMVoLFLiXEN`.
2. Alterar um byte de um pedaço muda o CID da raiz.
3. A prova de inclusão de qualquer pedaço valida; uma prova adulterada falha.
4. A média de saltos da busca cresce como log₂ N (ajuste uma reta de saltos contra log₂ N).
5. Remover metade dos nós não impede a busca se os baldes estão cheios (k ≥ 8).

**Experimentos:** preveja os saltos para N = 10 000; simule. Corrompa um pedaço e detecte.

**Limitações:** sem NAT, sem atrasos e sem nós maliciosos (versão 1).

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** montar um servidor de arquivos com um nó IPFS e uma API, e um cliente que cifra, envia, baixa e verifica.

**Restrições:** só o serviço da API exposto; token obrigatório; limite de tamanho; retenção; o cliente nunca envia arquivo em claro.

**Critérios de aceitação:**
1. Um arquivo de 50 MB sobe, e o cliente recebe a referência (multihash e semente) com no máximo 34 + 32 bytes.
2. O download pelo CID devolve exatamente os bytes cifrados; a verificação do hash e a decifra funcionam.
3. Alterar um byte no disco do servidor é detectado pelo cliente.
4. A coleta de lixo remove arquivos fora da retenção e libera espaço (meça).
5. Um relatório lista o que o servidor vê e o que não vê.

**Marcos:** M1 nó e API; M2 envio; M3 download e verificação; M4 retenção; M5 relatório.

**Limite de tempo por bloqueio:** 45 minutos.

**Escada de dicas:** (1) o nó expõe uma API de controle: não a exponha; (2) o *pin* impede a coleta; (3) o CID v0 se reconstrói do multihash.

**Riscos e segurança:** disco cheio, uploads abusivos; proteja a API com token e limite.

**Debrief:** que parte da cifra ou do hash você não conseguiria trocar sem refazer o protocolo?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:bittorrent|BitTorrent}} | endereçamento do conjunto de pedaços por um hash (infohash) e troca entre pares | uma rede de distribuição mais antiga, com o mesmo princípio de hash por pedaço | [EXPLORADOR] compare como cada sistema verifica os pedaços |
| {{ref:minio|MinIO (armazenamento de objetos compatível com S3)}} | endereçamento por **nome** (balde e chave), com controle de acesso por política | quando o nome e o controle de acesso importam mais que o hash | [EXPLORADOR] liste o que você ganha e perde ao trocar o IPFS por um servidor S3 |
| {{ref:syncthing|Syncthing}} | sincroniza pastas entre dispositivos por blocos com *hash*, sem servidor central | outro uso de blocos por hash, com identidade por dispositivo | [SEM CONSULTA] explique por que não serve para o envio assíncrono a um destinatário offline |
| Git (módulo 1) | objetos endereçados por hash em um grafo | o mesmo princípio aplicado a código | [SEM CONSULTA] identifique as diferenças de formato de id e de estrutura |

## Verificação sem consulta

**Quiz:**

1. Diferença entre endereço por local e por conteúdo.
2. Formato do multihash SHA-256.
3. Por que CIDs v0 começam com `Qm`?
4. Número de pedaços de um arquivo de n bytes.
5. Tamanho da prova de inclusão.
6. Métrica do Kademlia e custo de busca.
7. O que o servidor vê com cifra no cliente?
8. O que é *pin* e coleta de lixo?

**Tarefa de reconstrução:** sem consultar, explique como verificar que um arquivo baixado é o esperado a partir do CID e como obter a prova de que um pedaço pertence ao arquivo.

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
    A1: base 58 é conversão de base de um inteiro grande. A2: pedaços = ⌈tamanho/256 KiB⌉. B1: o hash é do bloco do grafo, não do arquivo puro. C1: o disco não pode estar sempre lotado.

!!! dica2 "Nível 2: estratégia"
    A2: profundidade = ⌈log₁₇₄ pedaços⌉. B3: o irmão de cada nó no caminho até a raiz. C1: some o espaço reservado com os envios em andamento.

!!! dica3 "Nível 3: primeiro passo"
    A1: bytes = `12 20` + SHA-256("abc"). A2: 1 MiB → 4 pedaços.

## Referências

- {{ref:ipfs}}
- {{ref:cid_spec}}
- {{ref:multihash}}
- {{ref:kubo_rpc}}
- {{ref:kademlia}}
- {{ref:wiki_merkle}}
- {{ref:bittorrent}}
- {{ref:minio}}
- {{ref:syncthing}}
