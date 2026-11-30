# Criptografia: chaves, curvas, cifras autenticadas

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Definir confidencialidade, integridade, autenticidade e **modelo de ameaça**, e dizer o que a criptografia não esconde.
2. Fazer aritmética modular, achar inversos e aplicar o pequeno teorema de Fermat; explicar por que o primo 2²⁵⁵ − 19 permite redução rápida.
3. Derivar a troca de chaves de **Diffie-Hellman**, calcular um exemplo pequeno e explicar o **X25519** (curva de Montgomery, escada, *clamping*).
4. Executar à mão o **quarto de rodada** da ChaCha20 e descrever o bloco, o gerador de fluxo, o **Poly1305** e o AEAD da RFC 8439.
5. Explicar o **XChaCha20**, por que ele permite nonces aleatórios e calcular o risco de colisão de nonces (limite do aniversário).
6. Escolher e justificar **BLAKE2** e **Argon2id**, calcular a entropia de senhas e o tempo de ataque.
7. Desenhar um protocolo de **mensagem selada** (chave efêmera, hash de contexto, AEAD) e listar suas propriedades e limites.

Critério: 70% dos problemas A e B; reproduzir os vetores de teste da RFC por programa seu.

## Pré-requisitos e diagnóstico

Módulos 1 e 3; aritmética modular (apêndice A).

1. Calcule 7·8 mod 13 e 2¹⁰ mod 11.
2. O que é um número primo?
3. O que XOR faz com um bit e com o mesmo bit duas vezes?
4. O que é uma função de mão única?
5. Escreva 0x11111111 + 0x01020304 mod 2³² em hexadecimal.

## Leituras-fonte

- {{ref:rfc7748|X25519: seções 4.1, 5 e 6.1}}
- {{ref:rfc8439|ChaCha20, Poly1305 e AEAD: seções 2.1 a 2.8}}
- {{ref:xchacha|XChaCha20 e HChaCha20}}
- {{ref:rfc7693|BLAKE2}}, {{ref:rfc9106|Argon2}}, {{ref:rfc5869|HKDF}}, {{ref:rfc8032|Ed25519}}
- {{ref:monocypher|manual de uma biblioteca compacta, apropriada para microcontroladores}}
- {{ref:wiki_curve25519|resumo da curva}}

## Derivação guiada

**Premissas:** o adversário controla a rede (lê, grava, injeta, repete e reordena mensagens) mas não tem as chaves privadas nem acesso físico aos dispositivos; os geradores de números aleatórios são seguros. **[modelo]**

### D1. Aritmética modular e o primo 2²⁵⁵ − 19

**Passos demonstrados.** Em Z_p (p primo), todo a ≠ 0 tem inverso a⁻¹ tal que a·a⁻¹ ≡ 1. Pelo pequeno teorema de Fermat, a^(p−1) ≡ 1 (mod p), logo a⁻¹ ≡ a^(p−2). Exemplo: p = 19, a = 5: 5¹⁷ mod 19 = 4, e de fato 5·4 = 20 ≡ 1.

Como 2²⁵⁵ ≡ 19 (mod p) para p = 2²⁵⁵ − 19, um número x = q·2²⁵⁵ + r (r < 2²⁵⁵) satisfaz x ≡ 19q + r (mod p): a **redução** vira uma multiplicação por 19 e uma soma.

**Lacunas:**
- (a) Prove que 2²⁵⁵ ≡ 19 (mod p).
- (b) Use a redução para limitar o tamanho de x = a·b, com a, b < p, em duas etapas.
- (c) Mostre que o grupo multiplicativo de Z_p é cíclico de ordem p − 1 (sem prova completa: enuncie o resultado e dê um exemplo com p = 7 e gerador 3).
- (d) Por que operações **em tempo constante** (sem desvios dependentes do segredo) são essenciais em implementações?

### D2. Diffie-Hellman

**Passos demonstrados.** Alice escolhe a, Bob escolhe b, ambos conhecem g e p. Alice envia A = gᵃ mod p, Bob envia B = gᵇ mod p. Alice calcula Bᵃ = gᵇᵃ; Bob calcula Aᵇ = gᵃᵇ; como ab = ba, os dois chegam ao mesmo segredo. Exemplo: p = 23, g = 5, a = 6, b = 15: A = 8, B = 19; Bᵃ = 19⁶ mod 23 = 2; Aᵇ = 8¹⁵ mod 23 = 2.

**Lacunas:**
- (a) Calcule A, B e o segredo para p = 47, g = 5 (confirme que 5 é gerador), a = 12, b = 31.
- (b) Defina o problema do logaritmo discreto e explique por que, com p pequeno, um atacante o resolve por busca exaustiva em p passos; qual o custo para p ≈ 2²⁵⁵ (dica: a melhor busca genérica custa √ordem do grupo).
- (c) Mostre um ataque de **homem no meio** e diga por que DH sozinho não autentica.
- (d) O que muda se as chaves forem **efêmeras** (novas a cada mensagem)? Defina *sigilo futuro* (*forward secrecy*).

### D3. A curva e o X25519

**Passos demonstrados.** A curva de Montgomery é B·y² = x³ + A·x² + x sobre Z_p, com A = 486662 e B = 1. Pontos somados e dobrados formam um grupo. A função X25519 usa apenas a coordenada x e calcula o múltiplo escalar k·P. O ponto base tem x = 9. A chave pública é X25519(k, 9). O segredo compartilhado é X25519(k_a, pública_b) = X25519(k_b, pública_a). **[fato]** (RFC 7748)

A **escada de Montgomery** mantém dois pontos (R₀, R₁) = (m·P, (m+1)·P), cuja diferença é sempre P, e processa os bits de k do mais alto ao mais baixo: bit 0 → (R₀, R₁) ← (2R₀, R₀ + R₁); bit 1 → (R₀, R₁) ← (R₀ + R₁, 2R₁). A sequência de operações é a mesma para qualquer bit (apenas a troca condicional), o que facilita o tempo constante.

***Clamping*:** antes de usar k, zera-se os 3 bits menos significativos (torna k múltiplo de 8, o **cofactor** da curva), zera-se o bit 255 e liga-se o bit 254 (fixa o comprimento para a escada).

**Lacunas:**
- (a) Mostre que o múltiplo de 8 evita que um ponto de baixa ordem (pequeno subgrupo) deixe vazar bits do segredo.
- (b) Por que fixar o bit 254 em 1 ajuda a tempo constante?
- (c) Demonstre a correção da escada por indução em m: se (R₀, R₁) = (mP, (m+1)P) antes do bit, qual o par depois?
- (d) Reproduza o vetor da RFC 7748 (§6.1) por programa seu (veja o gabarito para os valores de conferência).
- (e) Por que a **chave pública** não identifica o dono, e como se liga uma chave a uma pessoa (confiança, QR em pessoa)?

### D4. ChaCha20

**Passos demonstrados.** O estado é uma matriz 4 × 4 de palavras de 32 bits: 4 constantes ("expand 32-byte k"), 8 palavras de chave, 1 de contador, 3 de nonce. O *quarto de rodada* QR(a, b, c, d) usa só **soma módulo 2³², XOR e rotação**:

```text
a += b; d ^= a; d <<<= 16;
c += d; b ^= c; b <<<= 12;
a += b; d ^= a; d <<<=  8;
c += d; b ^= c; b <<<=  7;
```

Uma rodada dupla aplica o QR às 4 colunas e às 4 diagonais; são 10 rodadas duplas (20 rodadas). O bloco de saída é o estado final somado ao inicial. O fluxo de chaves é a sequência de blocos com o contador crescente; a cifra é `texto XOR fluxo`.

**Lacunas:**
- (a) Calcule à mão (ou por programa) QR(0x11111111, 0x01020304, 0x9b8d6f43, 0x01234567) e confira com o vetor da RFC 8439 (§2.1.1).
- (b) Por que as operações ARX (soma, rotação, XOR) são rápidas e resistentes a ataques de temporização em microcontroladores sem hardware de AES?
- (c) Por que somar o estado inicial ao final é indispensável? (Sem a soma, a função de bloco seria uma permutação invertível.)
- (d) Mostre que reutilizar (chave, nonce) com dois textos revela C₁ ⊕ C₂ = P₁ ⊕ P₂.

### D5. Poly1305 e o AEAD

**Passos demonstrados.** O Poly1305 é um MAC de uso único: divide a mensagem em blocos de 16 bytes, acrescenta um bit 1 a cada bloco, e avalia um polinômio em r módulo o primo 2¹³⁰ − 5:

```text
tag = ( ((c₁·rⁿ + c₂·rⁿ⁻¹ + … + cₙ·r) mod (2¹³⁰ − 5)) + s ) mod 2¹²⁸
```

em que (r, s) são a chave de uso único e r passa por um *clamping* (alguns bits zerados). No AEAD da RFC 8439: o bloco de contador 0 da ChaCha20 gera a chave Poly1305; a cifra usa contador a partir de 1; a tag cobre `AAD preenchido a 16 ‖ cifrado preenchido a 16 ‖ comprimento da AAD (8 bytes LE) ‖ comprimento do cifrado (8 bytes LE)`.

**Lacunas:**
- (a) Mostre que o polinômio da diferença de duas mensagens diferentes (de ≤ n blocos) tem no máximo n raízes em r; conclua que a probabilidade de uma falsificação por tentativa é ≤ n/2¹⁰⁶ (r tem cerca de 106 bits livres após o *clamping*).
- (b) Por que a chave (r, s) **só pode ser usada uma vez**?
- (c) Por que a verificação da tag deve ocorrer **antes** de decifrar e em **tempo constante**?
- (d) Qual o papel da AAD (dados autenticados mas não cifrados) em um protocolo de pacotes (cabeçalho em claro, carga cifrada)?

### D6. XChaCha20 e nonces aleatórios

**Passos demonstrados.** O ChaCha20 tem nonce de 96 bits. Com nonces **aleatórios** e uma mesma chave, a probabilidade de uma repetição entre q mensagens é, pelo limite do aniversário, p ≈ q²/2^(n+1). Para n = 96 e p = 2⁻³², q ≈ 2^32,5; para n = 192, q ≈ 2^80,5. O XChaCha20 estende o nonce para 192 bits: calcula uma subchave K′ = HChaCha20(K, nonce[0:16]) (as 20 rodadas **sem** soma final, tomando as palavras 0 a 3 e 12 a 15) e usa o ChaCha20 com K′ e o nonce de 12 bytes formado por 4 bytes zero seguidos de nonce[16:24].

**Lacunas:**
- (a) Calcule log₂ q para n = 96 e n = 192 com p = 2⁻⁶⁴.
- (b) Por que, em um dispositivo sem relógio nem contador persistente confiável, nonces aleatórios de 192 bits são mais seguros que um contador que pode reiniciar?
- (c) Com 10⁶ mensagens por dia, em quantos dias você chega a q = 2^32,5 com n = 96? Isso é relevante?

### D7. Hash, KDF e senhas

**Lacunas:**
- (a) Para um hash de n bits, resistência a colisão é ~2^(n/2) (aniversário) e a pré-imagem ~2ⁿ. Quais os valores para BLAKE2b de 256 bits?
- (b) Um MAC por hash com chave (BLAKE2b com chave) é seguro? Por que a ordem `H(chave ‖ msg)` é perigosa em hashes de Merkle-Damgård com extensão de comprimento e não o é no BLAKE2?
- (c) **Separação de domínio:** derive duas chaves de um segredo com rótulos de contexto diferentes; por que reusar a mesma chave em dois usos é perigoso?
- (d) Entropia: calcule os bits de 8 letras minúsculas aleatórias, de 4 e 6 palavras de uma lista de 7 776 (Diceware) e de 12 caracteres de 94 símbolos.
- (e) Com uma função de derivação lenta (Argon2id) que permite 1 000 tentativas por segundo, quanto tempo leva, em média, para quebrar 51,7 bits? E 37,6 bits a 10⁹ tentativas/s (hash rápido)?
- (f) Por que o Argon2 usa **memória** como custo (*memory-hard*)? Qual a vantagem contra GPUs e circuitos dedicados?

### D8. Mensagem selada (projeto de protocolo)

**Passos demonstrados.** Para enviar a um destinatário com chave pública rpk, sem segredo pré-compartilhado: (1) gerar um par efêmero (esk, epk); (2) segredo = X25519(esk, rpk); (3) chave = BLAKE2b(segredo ‖ epk ‖ rpk ‖ rótulo); (4) nonce aleatório de 24 bytes; (5) cifrado = AEAD(chave, nonce, texto, AAD = cabeçalho); (6) enviar epk ‖ nonce ‖ cifrado ‖ tag. O destinatário refaz o segredo com X25519(rsk, epk). Sobrecarga: 32 + 24 + 16 = 72 bytes.

**Lacunas:**
- (a) Mostre que ambos obtêm a mesma chave.
- (b) Por que incluir epk e rpk no hash ("vincular" as chaves ao segredo)?
- (c) O que o protocolo garante: confidencialidade, integridade do cifrado e do cabeçalho. O que **não** garante: autenticidade do remetente (qualquer um pode selar para rpk). Como acrescentar autenticação (assinatura Ed25519 ou segredo estático-estático)?
- (d) *Replay*: um atacante repete uma mensagem válida. Como a aplicação se defende (identificador único, janela de tempo)?
- (e) Com pacotes de 128 bytes, quanto sobra de carga útil depois da sobrecarga de 72 bytes mais um cabeçalho de 18 bytes? Quando fragmentar e quando usar um arquivo externo?

## Perguntas de reflexão

1. Por que "segurança por obscuridade" não vale para algoritmos e por que os algoritmos públicos são preferíveis?
2. Autoexplicação: por que cifrar sem autenticar (só XOR com fluxo) permite ao atacante alterar a mensagem de forma previsível?
3. Qual a diferença entre uma chave pública, uma chave privada, um segredo compartilhado e uma chave de sessão?
4. Por que o gerador de números aleatórios é a peça mais frágil de um dispositivo embarcado?
5. Autoexplicação: por que o nonce não precisa ser secreto, mas precisa ser único?
6. O que o sigilo futuro protege e contra qual evento (vazamento de chave de longo prazo)?
7. Por que a criptografia ponta a ponta não esconde **quem** fala com **quem**, **quando** e **quanto**?
8. Por que não se implementa criptografia "na mão" em produção, e que papel tem a implementação por você nos exercícios?

## Exemplo resolvido

**Tarefa:** trocar uma chave por DH com números pequenos e cifrar um byte com uma chave derivada.

1. p = 23, g = 5. Alice: a = 6 → A = 5⁶ mod 23 = 8. Bob: b = 15 → B = 5¹⁵ mod 23 = 19.
2. Alice: 19⁶ mod 23 = 2. Bob: 8¹⁵ mod 23 = 2. Segredo = 2.
3. Chave de 8 bits (ilustrativa) = (segredo × 37) mod 256 = 74.
4. Mensagem 0x41 ("A") cifrada por XOR com 74 = 0x4A: 0x41 ⊕ 0x4A = 0x0B. Decifrando: 0x0B ⊕ 0x4A = 0x41.

**Comentário.** Isto é só um brinquedo para mostrar o mecanismo: p = 23 se quebra em 22 passos e o "XOR com um byte" se quebra em 256 tentativas. Os parâmetros reais são 255 bits e chaves de 256 bits.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule 3⁻¹ mod 11 pelo teorema de Fermat e verifique. Depois calcule 17⁻¹ mod 3120 pelo algoritmo de Euclides estendido.
- **A2** [GUIADO] DH com p = 47, g = 5, a = 12, b = 31: calcule A, B e o segredo dos dois lados.
- **A3** [GUIADO] Execute à mão (ou por programa) QR(0x11111111, 0x01020304, 0x9b8d6f43, 0x01234567) e confira.
- **A4** [GUIADO] **Intercalado (módulo 3):** escreva em C++ a rotação à esquerda de 32 bits **sem** comportamento indefinido para n = 0, e uma comparação de dois buffers em tempo constante.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Implemente o X25519 (escada) em Python ou C++ usando inteiros de precisão arbitrária e reproduza o vetor da RFC 7748 §6.1. Depois compare com uma biblioteca.
- **B2** [EXPLORADOR] Implemente o ChaCha20 e o HChaCha20 e reproduza o bloco da RFC 8439 §2.3.2 e a subchave do rascunho do XChaCha20. Implemente o AEAD e confira o vetor completo da RFC 8439 §2.8.2.
- **B3** [SEM CONSULTA] Calcule em quantas mensagens um nonce aleatório de 96 bits atinge risco de repetição de 2⁻⁶⁴; e para 192 bits.

**Nível C (desafio)**

- **C1** **Intercalado (módulo 7):** projete o formato de um pacote LoRa de 128 bytes que carrega uma mensagem selada: campos em claro (AAD), epk, nonce, cifrado, tag. Calcule a carga útil e o tempo no ar (SF10, BW 500 kHz). Compare com um desenho que usa **chaves estáticas** e um contador por par (menos bytes, mais estado).
- **C2** **Intercalado (módulo 1):** descreva como versionar um conjunto de **vetores de teste** de criptografia compartilhado entre firmware (C++) e aplicativo (Dart) e como o `git bisect` encontraria uma divergência.

## Simulador (especificação)

**Pergunta:** como as primitivas se comportam sob ataque (reuso de nonce, adulteração, repetição)?

**Modelo.** Uma biblioteca de teste com: DH em grupo pequeno, X25519, ChaCha20, Poly1305, AEAD, XChaCha20, BLAKE2b e uma "caixa selada". Um adversário simulado que pode: alterar bits, repetir mensagens, reutilizar nonces e observar tamanhos.

**Hipóteses:** primitivas implementadas corretamente (versão 1); verificação em tempo não constante (versão 1, para ver o efeito).

**Parâmetros:** tamanho das mensagens, número de mensagens, política de nonce (contador, aleatório, fixo).

**Saídas:** taxa de adulterações detectadas, XOR dos cifrados com nonce reutilizado, colisões de nonces observadas.

**Testes de validação obrigatórios:**
1. Todos os vetores públicos das RFC 7748, 8439 e do XChaCha20 passam.
2. Alterar qualquer bit do cifrado, da AAD, do nonce ou da tag faz a decifragem falhar (teste exaustivo em mensagens curtas).
3. Com nonce reutilizado, o XOR dos cifrados é igual ao XOR dos textos.
4. A frequência de colisões de nonces aleatórios de 24 bits (versão reduzida de teste) concorda com o limite do aniversário.
5. A mensagem selada decifra apenas com a chave privada correta.

**Experimentos:** preveja quantos nonces de 24 bits até a primeira colisão; depois simule. Troque o nonce por contador reiniciado e mostre o ataque.

**Limitações:** não mede canais laterais (tempo, consumo) nem a qualidade do gerador aleatório real.

## Projeto

**Modo:** [EXPLORADOR] (use a escada de dicas se travar mais de 45 minutos).

**Objetivo:** implementar, sem bibliotecas de criptografia, a "caixa selada" do D8 (X25519, ChaCha20-Poly1305 ou XChaCha20, BLAKE2b) em uma linguagem à sua escolha, e verificá-la contra uma biblioteca estabelecida.

**Restrições:** sem copiar código de terceiros; nenhuma biblioteca de criptografia **dentro** da implementação (só nos testes de comparação); sem desvios dependentes de segredo na comparação de tags.

**Critérios de aceitação:**
1. Todos os vetores públicos passam.
2. A caixa selada interopera com uma biblioteca estabelecida (você sela, a biblioteca abre, e o inverso).
3. O desempenho em PC: pelo menos 1 000 mensagens de 100 bytes por segundo.
4. Um relatório de uma página lista os riscos da sua implementação (tempo constante, aleatoriedade, canais laterais) e o que falta para ir à produção.

**Marcos:** M1 aritmética modular e X25519; M2 ChaCha20 e HChaCha20; M3 Poly1305 e AEAD; M4 BLAKE2b e caixa selada; M5 interoperabilidade.

**Riscos e segurança:** **não use a sua implementação em produção.** Use bibliotecas revisadas. Nunca registre chaves privadas em logs.

**Escada de dicas:** (1) construa tudo a partir dos vetores, um de cada vez; (2) para o Poly1305, use inteiros grandes e depois otimize; (3) a RFC traz o passo a passo dos exemplos.

**Debrief:** que parte foi mais difícil de acertar? Que erro seu o vetor de teste revelou?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:signal|Signal (protocolos X3DH e Double Ratchet)}} | chaves de sessão renovadas a cada mensagem, com sigilo futuro e recuperação | o que a "catraca" acrescenta ao seu esquema de mensagem selada | [EXPLORADOR] liste as garantias que a catraca dá e que a caixa selada não dá |
| {{ref:noise|Noise Protocol Framework}} | catálogo de padrões de troca de chaves (autenticada ou não) | formalizar suas escolhas como um padrão (por exemplo, "N" para remetente anônimo) | [SEM CONSULTA] identifique qual padrão Noise corresponde à sua mensagem selada |
| Cifra de arquivo com chave pública (por exemplo, ferramentas como o *age*) | cifra arquivos para um destinatário com X25519 e AEAD | o mesmo desenho aplicado a arquivos grandes, em blocos | [EXPLORADOR] compare como cada ferramenta lida com arquivos maiores que a memória |
| {{ref:reticulum|Reticulum}} | identidades criptográficas como endereços de rede | usar a chave pública como identificador | [EXPLORADOR] compare com o seu uso de IDs curtos e tabelas de chaves |

Detalhes desses sistemas mudam com versões: confirme nas páginas oficiais antes de afirmar.

## Verificação sem consulta

**Quiz:**

1. Enuncie o teorema de Fermat e a fórmula do inverso.
2. Passos do DH e por que ambos chegam ao mesmo segredo.
3. O que faz o *clamping* do X25519?
4. Escreva as 12 operações do quarto de rodada.
5. Estrutura da tag do AEAD da RFC 8439.
6. Fórmula de colisão de nonces e valores para 96 e 192 bits.
7. Entropia de senha aleatória: fórmula.
8. Passos da mensagem selada e sua sobrecarga.

**Tarefa de reconstrução:** sem consultar, escreva o pseudocódigo da caixa selada (envio e recepção) e calcule o tamanho do cifrado de um texto de 40 bytes.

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
    A1: inverso por potência (Fermat) ou por Euclides. B1: a escada processa bit a bit com troca condicional. B3: limite do aniversário. C1: some os bytes de sobrecarga.

!!! dica2 "Nível 2: estratégia"
    A2: exponenciação modular com quadrados repetidos. B2: valide cada função isolada contra o seu vetor antes de combinar. C1: carga = 128 − cabeçalho − 72.

!!! dica3 "Nível 3: primeiro passo"
    A2: A = 5¹² mod 47 e B = 5³¹ mod 47. B3: log₂ q = (log₂ p + n + 1)/2.

## Referências

- {{ref:rfc7748}}
- {{ref:rfc8439}}
- {{ref:xchacha}}
- {{ref:rfc7693}}
- {{ref:rfc9106}}
- {{ref:rfc5869}}
- {{ref:rfc8032}}
- {{ref:monocypher}}
- {{ref:wiki_curve25519}}
- {{ref:signal}}
- {{ref:noise}}
- {{ref:reticulum}}
