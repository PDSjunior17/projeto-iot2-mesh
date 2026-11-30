# Gabarito do módulo 9: Criptografia

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare. Os valores numéricos e os vetores abaixo foram **recalculados por programa** na construção do livro.

## Derivação guiada

**D1.**
(a) p = 2²⁵⁵ − 19 ⇒ 2²⁵⁵ = p + 19 ≡ 19 (mod p).
(b) x = a·b < p² < 2⁵¹⁰. Escreva x = q·2²⁵⁵ + r com q < 2²⁵⁵; então x ≡ 19q + r < 20·2²⁵⁵ < 2²⁶⁰. Repita: x′ = q′·2²⁵⁵ + r′ com q′ < 32; x′ ≡ 19q′ + r′ < 2²⁵⁵ + 19·31, que exige no máximo uma subtração de p.
(c) Resultado: o grupo multiplicativo de Z_p para p primo é cíclico, de ordem p − 1. Exemplo p = 7, g = 3: potências 3, 2, 6, 4, 5, 1 percorrem todos os 6 elementos.
(d) Desvios e acessos à memória dependentes do segredo vazam informação por **tempo e cache**; operações em tempo constante evitam o vazamento.

**D2.**
(a) p = 47, g = 5 (ordem 46, gerador): A = 5¹² mod 47 = **18**; B = 5³¹ mod 47 = **39**; Bᵃ = 39¹² mod 47 = **14**; Aᵇ = 18³¹ mod 47 = **14**.
(b) Logaritmo discreto: dado gˣ, achar x. Com p pequeno testa-se x = 1, 2, … em ≤ p passos. A melhor busca genérica em um grupo de ordem n custa ≈ √n; para uma curva de ordem ≈ 2²⁵² isso é ≈ 2¹²⁶ operações. Em grupos multiplicativos módulo p existem ataques melhores (subexponenciais), por isso eles precisam de primos muito maiores.
(c) Mallory intercepta A e B, troca-os pelos seus próprios valores e estabelece uma chave com cada lado, repassando as mensagens. DH não autentica quem está do outro lado: é preciso autenticar as chaves públicas (assinatura, QR em pessoa).
(d) Chaves efêmeras são geradas por sessão e destruídas; o vazamento de uma chave de longo prazo não revela sessões passadas: **sigilo futuro**.

**D3.**
(a) Os pontos de baixa ordem (ordem dividindo 8) formam um pequeno subgrupo. Se k é múltiplo de 8, k·P é o elemento neutro para esses pontos, e o resultado não depende de k mod ordem pequena: nada vaza sobre bits do segredo.
(b) Com o bit 254 fixo em 1 e o 255 em 0, a escada sempre executa o mesmo número de iterações com o primeiro passo trivial, sem ramificação pelo comprimento do escalar.
(c) Base: m = 0: (R₀, R₁) = (O, P). Passo: se o bit é 0, o novo par é (2R₀, R₀ + R₁) = (2mP, (2m + 1)P), com m′ = 2m; se é 1, é (R₀ + R₁, 2R₁) = ((2m + 1)P, (2m + 2)P), com m′ = 2m + 1. Após todos os bits, m = k e R₀ = kP.
(d) Vetores (RFC 7748 §6.1), em hexadecimal:
- privada de Alice: `77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a`; pública: `8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a`;
- privada de Bob: `5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb`; pública: `de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f`;
- segredo: `4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742`.
(e) A chave pública é só um número; sem canal confiável nada a liga a uma pessoa. A ligação vem de verificação em pessoa (QR), de assinaturas ou de uma infraestrutura de certificados.

**D4.**
(a) Resultado: a = `0xea2a92f4`, b = `0xcb1cf8ce`, c = `0x4581472e`, d = `0x5881c4bb`.
(b) Soma, XOR e rotação executam em tempo constante em qualquer CPU, sem tabelas indexadas pelo segredo (como as S-boxes do AES por software, sujeitas a ataques de *cache*).
(c) Sem a soma final, o bloco seria uma **permutação** do estado e dele se recuperaria a chave invertendo as rodadas. A soma torna a função de uma via.
(d) C₁ = P₁ ⊕ K e C₂ = P₂ ⊕ K ⇒ C₁ ⊕ C₂ = P₁ ⊕ P₂: o fluxo cancela e vaza a relação entre os textos.

Conferências: o bloco da RFC 8439 §2.3.2 (chave 00..1f, nonce `000000090000004a00000000`, contador 1) começa em `10f1e7e4 d13b5915 500fdd1f a32071c4`. HChaCha20 com chave 00..1f e nonce `000000090000004a0000000031415927` gera a subchave `82413b42 27b27bfe d30e4250 8a877d73 a0f9e4d5 8a74a853 c12ec413 26d3ecdc`.

**D5.**
(a) Para uma mensagem de n blocos, o valor da tag é um polinômio de grau ≤ n em r. Duas mensagens diferentes produzem polinômios diferentes, e a diferença é um polinômio não nulo de grau ≤ n, com **no máximo n raízes** no corpo. Para falsificar, o atacante precisa que r seja uma dessas raízes; como r é uniforme entre ≈ 2¹⁰⁶ valores, a probabilidade é ≤ n/2¹⁰⁶ por tentativa.
(b) Duas tags com a mesma (r, s) dão equações lineares em r e s: o atacante resolve e passa a forjar qualquer mensagem.
(c) Verificar antes evita processar dados forjados (e o uso de padding ou formatos como oráculos); o tempo constante impede descobrir a tag byte a byte pela diferença de tempo.
(d) A AAD autentica campos que precisam ficar legíveis (cabeçalho com roteamento, TTL, ids) sem cifrá-los, de modo que um nó intermediário os lê mas ninguém os altera sem invalidar a tag.

**D6.**
(a) p = 2⁻⁶⁴: n = 96 → log₂ q = (−64 + 97)/2 = **16,5** (≈ 92 700 mensagens); n = 192 → (−64 + 193)/2 = **64,5**.
(b) Um contador em memória volátil volta a zero em um reinício; reutiliza nonces e quebra a cifra. Com 192 bits, nonces aleatórios colidem com probabilidade desprezível sem estado persistente.
(c) 2^32,5 ≈ 6,0·10⁹; com 10⁶ mensagens/dia: ≈ **6 074 dias ≈ 16,6 anos**. Para risco de 2⁻³². Para o risco de 2⁻⁶⁴, só 92 700 mensagens: **muito relevante** para quem precisa de margem de segurança alta.

**D7.**
(a) BLAKE2b de 256 bits: colisão ≈ 2¹²⁸; pré-imagem ≈ 2²⁵⁶.
(b) Em hashes de Merkle-Damgård (como SHA-256), H(chave ‖ msg) permite **extensão de comprimento**: quem conhece o hash e o tamanho acrescenta dados sem a chave. O BLAKE2 tem modo com chave nativo e finalização que não permite a extensão.
(c) Exemplo: K_enc = H(segredo ‖ "enc"), K_mac = H(segredo ‖ "mac"). Usar a mesma chave em dois propósitos permite ataques entre protocolos (o que serve de oráculo em um uso vaza informação no outro).
(d) 8 letras: **37,6 bits**; 4 palavras: **51,7 bits**; 6 palavras: **77,5 bits**; 12 caracteres de 94: **78,7 bits**.
(e) Média = 2^(H−1)/taxa. 51,7 bits a 10³/s: **≈ 58 000 anos**. 37,6 bits a 10⁹/s: ≈ 3,3·10⁻⁶ ano ≈ **104 s**; a 10³/s: ≈ **3,3 anos**.
(f) O custo em memória encarece o paralelismo: GPUs e circuitos dedicados têm pouca memória por unidade de cálculo, e a vantagem sobre CPUs comuns diminui.

**D8.**
(a) Remetente: X25519(esk, rpk) = (esk·rsk)·G. Destinatário: X25519(rsk, epk) = (rsk·esk)·G: são iguais pela comutatividade.
(b) O hash com epk e rpk vincula a chave ao par de chaves (evita ataques de compartilhamento de chave desconhecido) e garante que chaves diferentes saiam para destinatários diferentes.
(c) Garante confidencialidade e integridade do cifrado e da AAD. Não autentica o remetente. Para autenticar: assinar com Ed25519 (chave do remetente) ou combinar um segredo estático-estático (X25519 entre as chaves de longo prazo) no hash.
(d) Defesa: identificador único de mensagem com janela de aceitação e descarte de repetidos; marcas de tempo cuidadosas.
(e) 128 − 18 − 72 = **38 bytes** de carga útil. Para mais, fragmentar (cada fragmento paga cabeçalho) ou usar arquivo externo cifrado (módulo 14).

## Reflexão (referência)

1. A segurança deve depender só da chave. Algoritmos públicos recebem revisão de muitos especialistas; os secretos costumam falhar.
2. Sem autenticação, o atacante troca bits do cifrado e altera bits do texto no mesmo lugar (maleabilidade).
3. Pública: compartilhável, identifica o par. Privada: segredo local. Segredo compartilhado: resultado do DH. Chave de sessão: derivada do segredo com contexto.
4. Sem entropia boa, as chaves são previsíveis; dispositivos pequenos têm poucas fontes de aleatoriedade.
5. O nonce evita repetir o fluxo; só o par (chave, nonce) precisa ser único, não secreto.
6. Protege sessões passadas contra o vazamento futuro de uma chave de longo prazo.
7. Meta-dados (tamanho, instante, endereços) continuam visíveis.
8. Erros sutis (tempo, aleatoriedade) são fáceis e graves; implementar ensina o mecanismo, a produção deve usar bibliotecas revisadas.

## Problemas

**A1.** 3⁻¹ mod 11 = 3⁹ mod 11 = **4** (3·4 = 12 ≡ 1). 17⁻¹ mod 3120 = **2 753** (17·2 753 = 46 801 = 15·3 120 + 1).

**A2.** A = 18, B = 39, segredo = 14 dos dois lados.

**A3.** Resultado de D4(a).

**A4.** Rotação: `uint32_t rotl(uint32_t x, unsigned n){ n &= 31; return n ? (x << n) | (x >> (32 - n)) : x; }` (evita `x >> 32`). Comparação: acumular `diff |= a[i] ^ b[i]` em todo o vetor e testar `diff == 0` no fim, sem retorno antecipado.

**B1.** Implementação conferida pelos vetores do D3(d).

**B2.** Vetores do D4.

**B3.** n = 96, p = 2⁻⁶⁴: q ≈ 2^16,5 ≈ **92 700** mensagens. n = 192: q ≈ 2^64,5.

**C1.** Exemplo: cabeçalho em claro (AAD) de 18 bytes + epk 32 + nonce 24 + cifrado + tag 16 = 128: carga útil = 128 − 18 − 72 = **38 bytes**. Tempo no ar (SF10, BW 500 kHz, 128 bytes): 307,7 ms. Com chaves estáticas e contador por par: dispensa epk e nonce de 24 bytes (usa nonce de 12 derivado do contador), economiza ≈ 44 bytes (carga útil ≈ 82 bytes), mas precisa de estado persistente e perde o sigilo futuro.

**C2.** Os vetores ficam em uma pasta compartilhada do repositório; testes nos dois lados leem os mesmos arquivos. Se uma divergência aparece, `git bisect run` aponta o commit que mudou a codificação ou a ordem dos bytes.

## Quiz

1. a^(p−1) ≡ 1 (mod p); a⁻¹ = a^(p−2).
2. Cada um eleva a chave pública do outro à sua exponente; gᵃᵇ = gᵇᵃ.
3. Zera os 3 bits baixos, zera o bit 255 e liga o 254.
4. As 12 operações do D4.
5. tag = Poly1305(chave de bloco 0; pad(AAD) ‖ pad(cifrado) ‖ len(AAD) ‖ len(cifrado)).
6. p ≈ q²/2^(n+1): q ≈ 2^((log₂ p + n + 1)/2): 2^32,5 e 2^80,5 para p = 2⁻³².
7. H = comprimento · log₂ (tamanho do alfabeto).
8. Efêmero, X25519, hash com contexto, nonce de 24 bytes, AEAD; sobrecarga 72 bytes.

**Reconstrução.** Envio: gerar (esk, epk); s = X25519(esk, rpk); k = BLAKE2b(s ‖ epk ‖ rpk ‖ rótulo); nonce aleatório de 24 bytes; c = AEAD(k, nonce, texto, AAD); enviar epk ‖ nonce ‖ c ‖ tag. Recepção: s = X25519(rsk, epk); mesma chave; verifica e decifra. Texto de 40 bytes → cifrado de 40 + 16 = **56 bytes** e pacote total de 32 + 24 + 56 = **112 bytes** (mais o cabeçalho).
