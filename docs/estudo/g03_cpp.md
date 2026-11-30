# Gabarito do módulo 3: C++ para microcontroladores

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) A inversão bit a bit de x em n bits satisfaz x + inv(x) = 2ⁿ − 1 (todos os bits 1). Logo inv(x) + 1 = 2ⁿ − x, que é o oposto de x módulo 2ⁿ.
(b) Há 2ⁿ padrões; um deles é o zero, que fica entre os "não negativos". Sobram 2ⁿ⁻¹ padrões com o bit de sinal 1 (negativos) e 2ⁿ⁻¹ com o bit 0 (zero + 2ⁿ⁻¹ − 1 positivos). Por isso há um negativo a mais. −(−128) em 8 bits dá 256 − 128 = 128 ≡ 0b10000000, que é de novo **−128**.
(c) A soma módulo 2ⁿ de duas representações é a representação da soma verdadeira sempre que ela couber na faixa (porque x ≡ x + 2ⁿ). Há **estouro** quando os dois operandos têm o mesmo sinal e o resultado tem sinal diferente.

**D2.**
(a) 0,1 = 0,0001100110011…₂, com a sequência 0011 se repetindo sem fim; não termina, logo não cabe em 23 bits. A mantissa arredondada é 1,10011001100110011001101₂ · 2⁻⁴, que dá 0x3DCCCCCD e o valor 0,100000001490116…
(b) Com 24 bits de precisão (23 + o implícito), todos os inteiros até 2²⁴ = 16 777 216 são exatos. O primeiro que não é representável é **2²⁴ + 1 = 16 777 217**.
(c) Operações arredondam, então o resultado difere do valor ideal. Compare com |a − b| ≤ ε · max(|a|, |b|), em que ε é a tolerância relativa.

**D3.**
(a) `out[0] = (v >> 8) & 0xFF; out[1] = v & 0xFF;`. Para 1000 = 0x03E8 sai `03 E8`.
(b) `in[3]` é promovido para `int`. `0x80 << 24` = 0x80000000 não cabe em um `int` com sinal: o resultado é **comportamento indefinido** (antes do C++20) ou ao menos negativo. O *cast* para `uint32_t` mantém aritmética sem sinal.
(c) A estrutura depende da ordem de bytes da máquina e do **preenchimento** do compilador; duas plataformas podem gerar formatos diferentes. Também há risco de acesso desalinhado.

**D4.**
(a) Ordene do maior para o menor alinhamento: `uint32_t b` em 0, `uint16_t c` em 4, `uint8_t a` em 6; total 7, arredondado a 4 → **8**.
(b) `packed` remove o preenchimento e coloca os campos em sequência; um `uint32_t` em endereço ímpar é um acesso desalinhado, que algumas CPUs tratam lentamente ou rejeitam com exceção. Use `memcpy` para ler campos desalinhados.
(c) Para o formato ser o mesmo em todas as plataformas e linguagens (firmware C++, aplicativo Dart), independente de compilador.

**D5.**
(a) Mensagem 1101, acrescenta 000: 1101000. Divisão por 1011: 1101 ⊕ 1011 = 0110; desce 0: 1100 ⊕ 1011 = 0111; desce 0: 1110 ⊕ 1011 = 0101; desce 0: 1010 ⊕ 1011 = 0001. **Resto 001.**
(b) Erro de um bit: E(x) = xⁱ. G(x) com termo constante 1 não tem x como fator, logo não divide xⁱ: o resto é diferente de zero. Rajada de comprimento ≤ r: E(x) = xⁱ·B(x) com grau de B menor que r e B(0) = 1; como G(0) = 1 e deg G = r > deg B, G não divide B nem xⁱ; logo não divide E.
(c) O CRC é linear e **público** (sem segredo). Quem altera a mensagem recalcula e anexa o CRC novo, ou ajusta bits livres até o CRC bater.

**D6.**
(a) `int a[1000] = {0};` é `.bss`: **4 000 bytes de RAM**. `const int b[1000]` fica em `.rodata` na flash e usa praticamente 0 byte de RAM (plataforma-dependente).
(b) Monte de 400 bytes: A, B, C ocupam 300 e restam 100 livres no fim. Liberando B temos mais 100 livres, separados: total livre 200 (maior que 150) mas o **maior bloco contíguo** é 100: a alocação de 150 falha.
(c) Em execução longa, a fragmentação cresce de forma imprevisível, e não há compactação em C++; usar *pools* de tamanho fixo ou alocar tudo na partida elimina o risco.

## Reflexão (referência)

1. A soma módulo 2ⁿ é a mesma operação binária; só a interpretação dos bits muda.
2. Com viés, a ordem numérica coincide com a ordem dos padrões de bits, o que permite comparar floats positivos como inteiros e simplifica o hardware. **[fato]**
3. Com `int` de 16 bits o valor 40 000 não cabe (máximo 32 767). Tipos de largura fixa tornam a faixa explícita.
4. Um bit por posição usa 1/8 do espaço de um byte por flag e permite operações em palavra; custa clareza e exige funções auxiliares.
5. Porque o compilador pode assumir que o estouro com sinal não acontece e otimizar com base nisso; o sem sinal é definido como módulo 2ⁿ. **[fato]**
6. Para que firmware, aplicativo e testes leiam os mesmos bytes, independente do compilador.
7. Um bit invertido altera o resto da divisão (D5). O CRC-32 não resiste a ataque porque é linear e público.
8. RAII amarra a liberação de um recurso ao fim do escopo do objeto, evitando vazamentos. Em tempo real ele pode esconder alocações e atrasos de destrutores.

## Problemas

**A1.** −5 = 0xFB (251 sem sinal); 200 = 0xC8 só cabe sem sinal. Somando 251 + 200 = 451 ≡ 195 (módulo 256), com *carry-out*: o resultado 195 é o valor correto de −5 + 200. A adição sem sinal e a com sinal usam o mesmo somador; o estouro depende de **como interpretar** o resultado.

**A2.** 0xA1B2C3D4 em LE: `D4 C3 B2 A1`. 1000 em BE: `03 E8`.

**A3.** 256/8 = **32 bytes**. Marcar: `m[k>>3] |= 1 << (k & 7)`. Testar: `(m[k>>3] >> (k & 7)) & 1`. Limpar: `m[k>>3] &= ~(1 << (k & 7))`.

**A4.** 4095·3300 = 13 513 500; módulo 65 536 = **13 084**; dividido por 4095 dá 3 mV, resultado errado. Correção: `(uint32_t)leitura * 3300u / 4095u` = 3 300. Para arredondar: `((uint32_t)leitura * 3300u + 2047u) / 4095u`.

**B1.** Valor esperado 0x29B1. Com a tabela, cada byte processa 1 acesso à tabela em vez de 8 iterações, tipicamente várias vezes mais rápido (meça).

**B2.** Defeito provável: extensão de sinal ao combinar `i[6] << 8` quando `i[6]` é um `char` com sinal ou quando o tipo intermediário é `int16_t`: 0x80 vira negativo. O `git bisect run` aponta o commit que mudou o tipo ou o *cast*.

**B3.** a(0..1), b(2), padding(3), c(4..7), d(8), padding(9..11): **12 bytes**. Reordenando: c, a, b, d → **8 bytes**.

**C1.** Exemplo: tipo (1), TTL (1), origem (4), destino (4), id da mensagem (4), índice (1), total (1), CRC (2) = 18 bytes de cabeçalho → carga útil de 110 bytes; desperdício 18/128 = **14,1%**. Respostas diferentes valem se a soma fecha em 128 e cada campo é justificado.

**C2.** Corrente média = 0,4·20 + 0,6·2 = **9,2 mA**. Reorganização: mover a espera para uma interrupção de temporizador e usar *light sleep*; reduzir o tempo ativo com cálculo mais eficiente (CRC por tabela); agrupar tarefas para dormir por períodos longos.

## Quiz

1. Inverta os bits e some 1.
2. 1 bit de sinal, 8 de expoente (viés 127), 23 de mantissa com bit implícito.
3. As quatro linhas do D3.
4. Preenchimento por alinhamento.
5. Resto de divisão de polinômios com coeficientes em {0, 1}, em que somar e subtrair são XOR.
6. `.data` e `.bss` na RAM; pilha na RAM, crescendo a cada chamada.
7. Livres existem mas não são contíguos.
8. O produto passa de 65 535 e dá volta (módulo 65 536).

**Reconstrução.** Leitura de 24 bits: `(uint32_t)b[0] | ((uint32_t)b[1] << 8) | ((uint32_t)b[2] << 16)`. Teste do bit k: `(m[k >> 3] >> (k & 7)) & 1`.
