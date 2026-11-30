# C++ para microcontroladores

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Escolher tipos de tamanho fixo e explicar a representação em **complemento de dois** e em **ponto flutuante IEEE 754** (32 bits).
2. Serializar e desserializar campos em `uint8_t[]` em ordem *little-endian*, com deslocamentos e máscaras, sem depender da arquitetura.
3. Manipular **bits** e mapas de bits (marcar, limpar, testar) e calcular o tamanho de um mapa.
4. Prever o `sizeof` de uma `struct` (alinhamento e preenchimento) e evitar `memcpy` de estruturas na rede.
5. Calcular um **CRC** por divisão polinomial em GF(2).
6. Explicar as regiões de memória de um programa embarcado (`.text`, `.data`, `.bss`, pilha, monte) e por que alocação dinâmica é perigosa em dispositivos que ficam ligados por meses.
7. Explicar o modelo do Arduino (`setup` e `loop`) e o caminho código → binário.

Critério: 70% dos problemas A e B e o projeto passando em todos os testes no PC, sem hardware.

## Pré-requisitos e diagnóstico

Pré-requisito: lógica de programação em qualquer linguagem; números binários e hexadecimais (apêndice A).

1. Converta 0xA5 para binário e para decimal.
2. Qual o maior inteiro sem sinal de 8 bits? E de 16?
3. O que é um ponteiro?
4. O que faz `x & 0x0F` sobre um byte?
5. Qual a diferença entre uma variável local e uma global quanto ao tempo de vida?

Se errar 1 ou 4, estude o apêndice A (binário e operações bit a bit).

## Leituras-fonte

- {{ref:cppref|tipos fundamentais, inteiros de largura fixa em `<cstdint>`, `constexpr`, `struct`}}
- {{ref:arduino|estrutura de programa, tipos de dados, operadores bit a bit}}
- {{ref:ieee754|formatos binary32}}
- {{ref:rfc3629|exemplo de especificação de formato de bytes}}

## Derivação guiada

**Premissas:** a máquina de destino é de 32 bits, *little-endian*, com `int` de 32 bits; os tipos de largura fixa de `<cstdint>` existem. **[convenção]**

### D1. Complemento de dois

Queremos representar inteiros com sinal em n bits de modo que a **adição** seja o mesmo circuito para positivos e negativos.

**Passos demonstrados.** Em aritmética módulo 2ⁿ, o oposto de x é o número y tal que x + y ≡ 0 (mod 2ⁿ), ou seja, y = 2ⁿ − x. Para n = 8 e x = 5: y = 256 − 5 = 251 = 0b11111011. Calculando por inversão de bits mais um: 5 = 0b00000101; invertido 0b11111010; mais 1 dá 0b11111011 ✓. A faixa de n bits é −2ⁿ⁻¹ … 2ⁿ⁻¹ − 1 (por exemplo −128 … 127).

**Lacunas:**
- (a) Mostre que "inverter e somar 1" produz 2ⁿ − x para qualquer x. (Dica: x + inverso(x) = 2ⁿ − 1.)
- (b) Por que existe um valor negativo a mais do que positivos? Qual é o resultado de −(−128) em 8 bits?
- (c) Mostre que a soma de dois inteiros com sinal calculada módulo 2ⁿ está correta se não houver estouro, e estabeleça a condição de estouro em termos do bit de sinal.

### D2. Ponto flutuante IEEE 754 (binary32)

**Passos demonstrados.** Um número normal é (−1)ˢ · 1,m · 2^(e−127), com 1 bit de sinal s, 8 bits de expoente e (com viés 127) e 23 bits de mantissa m. Para −12,375: sinal 1; 12,375 = 1100,011₂ = 1,100011₂ · 2³; expoente 3 + 127 = 130 = 0b10000010; mantissa = 100011 seguido de zeros. Concatenando: 1 | 10000010 | 10001100000000000000000 = 0xC1460000.

**Lacunas:**
- (a) Mostre que 0,1 não tem representação binária finita e que o valor mais próximo em binary32 é 0x3DCCCCCD ≈ 0,100000001490116.
- (b) Qual o menor inteiro positivo que **não** é representável exatamente em binary32? Justifique com o número de bits de mantissa (24 contando o bit implícito).
- (c) Por que comparar floats com `==` é perigoso? Escreva o critério de comparação com tolerância relativa.

### D3. Ordem dos bytes (endianness) e serialização

**Passos demonstrados.** Um `uint32_t` v = 0x12345678 ocupa quatro bytes. Em *little-endian* o byte menos significativo vem primeiro: `78 56 34 12`. Para escrever sem depender da máquina, use deslocamentos:

```cpp
out[0] = (v >> 0)  & 0xFF;
out[1] = (v >> 8)  & 0xFF;
out[2] = (v >> 16) & 0xFF;
out[3] = (v >> 24) & 0xFF;
```

Para ler: `v = in[0] | (in[1] << 8) | (in[2] << 16) | ((uint32_t)in[3] << 24)`.

**Lacunas:**
- (a) Escreva o equivalente *big-endian* para 16 bits e verifique com 1000 = 0x03E8.
- (b) Por que `in[3] << 24` exige o *cast* para `uint32_t`? O que ocorre se `in[3]` é 0x80 e o tipo é `int` com sinal? (relacione com D1)
- (c) Por que enviar `memcpy(&struct, rede, sizeof)` é um erro de portabilidade? Cite dois motivos (endianness e preenchimento).

### D4. Alinhamento e `sizeof` de estruturas

**Passos demonstrados.** Cada tipo é colocado em um endereço múltiplo do seu alinhamento. Em `struct { uint8_t a; uint32_t b; uint16_t c; }`: `a` em 0; `b` precisa de múltiplo de 4, vai para 4 (3 bytes de preenchimento); `c` em 8; o tamanho total é arredondado ao maior alinhamento (4), logo **12**.

**Lacunas:**
- (a) Reordene os campos para minimizar o tamanho e calcule o novo `sizeof`.
- (b) O que `__attribute__((packed))` faz, e por que acessos desalinhados podem ser lentos ou causar falha em algumas CPUs?
- (c) Explique por que o formato da rede deve ser definido **campo a campo em bytes**, não por `struct`.

### D5. CRC como divisão polinomial em GF(2)

Um CRC trata os bits da mensagem como coeficientes de um polinômio M(x) com coeficientes em {0, 1}, onde somar e subtrair são ambos XOR.

**Passos demonstrados.** Seja o gerador G(x) de grau r. Acrescentamos r zeros à mensagem (multiplicamos por xʳ) e calculamos o resto R(x) = (M(x)·xʳ) mod G(x). O transmitido é M(x)·xʳ + R(x), que é divisível por G(x). O receptor divide e confere se o resto é zero. Para CRC-8 com G(x) = x⁸ + x² + x + 1 (0x07), "123456789" em ASCII resulta em 0xF4.

**Lacunas:**
- (a) Calcule à mão o CRC de 3 bits com G(x) = x³ + x + 1 (0b1011) para a mensagem 0b1101.
- (b) Mostre que um CRC com termo constante 1 detecta **qualquer erro de um bit** e que, se G(x) tem grau r, detecta qualquer rajada de erros de comprimento ≤ r.
- (c) Por que um CRC **não** protege contra um atacante? (compare com o módulo 9)

### D6. Memória de um programa embarcado

Um programa compilado tem: `.text` (código, em flash), `.rodata` (constantes, em flash), `.data` (variáveis globais com valor inicial, copiadas da flash para a RAM na partida), `.bss` (globais zeradas, só ocupam RAM), a **pilha** (variáveis locais e retornos, cresce a cada chamada) e o **monte** (`malloc`/`new`).

**Lacunas:**
- (a) Quantos bytes de RAM ocupam `int a[1000] = {0};` e `const int b[1000] = {...};` em um microcontrolador que mantém constantes na flash?
- (b) Descreva a **fragmentação do monte** com um exemplo: aloca A (100), B (100), C (100), libera B, tenta alocar 150. Por que falha mesmo com 100 livres + o resto do espaço?
- (c) Por que um dispositivo que roda por meses deve evitar `malloc` em laço ou, ao menos, usar alocação em tamanho fixo?

## Perguntas de reflexão

1. Por que o complemento de dois permite o mesmo somador para sinal e sem sinal?
2. Autoexplicação: no D2, por que o expoente tem viés em vez de complemento de dois?
3. Qual o risco de `int x = 40000;` em uma plataforma de `int` de 16 bits, e por que `uint32_t` evita a dúvida?
4. Por que mapas de bits economizam memória e tempo, e qual o custo em legibilidade?
5. Por que o estouro de inteiro **com sinal** é comportamento indefinido em C++, e o sem sinal não?
6. Por que o formato na rede deve ser independente do compilador?
7. Autoexplicação: por que o CRC detecta erros de um bit? E por que o CRC-32 não serve como proteção contra alteração maliciosa?
8. O que é RAII e que tipo de vazamento ele evita? Quando ele atrapalha em tempo real?

## Exemplo resolvido

**Tarefa:** escrever e ler um cabeçalho de 7 bytes com campos `tipo` (1 byte), `origem` (4 bytes, LE) e `tamanho` (2 bytes, LE), e provar que a ida e a volta preservam os valores.

```cpp
#include <cstdint>
struct Cab { uint8_t tipo; uint32_t origem; uint16_t tamanho; };

void escrever(const Cab& c, uint8_t* o) {
  o[0] = c.tipo;
  for (int i = 0; i < 4; ++i) o[1 + i] = (c.origem >> (8 * i)) & 0xFF;
  o[5] = c.tamanho & 0xFF;
  o[6] = (c.tamanho >> 8) & 0xFF;
}
Cab ler(const uint8_t* i) {
  Cab c;
  c.tipo = i[0];
  c.origem = (uint32_t)i[1] | ((uint32_t)i[2] << 8) | ((uint32_t)i[3] << 16) | ((uint32_t)i[4] << 24);
  c.tamanho = (uint16_t)(i[5] | (i[6] << 8));
  return c;
}
```

**Comentário.** O cabeçalho ocupa 7 bytes na rede, mas `sizeof(Cab)` é 12 (D4): é por isso que não se copia a estrutura inteira. Os *casts* para `uint32_t` evitam o deslocamento de um `int` com sinal. Teste com `origem = 0x12345678` e confira que o fio contém `78 56 34 12`.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Converta −5 e 200 para 8 bits em complemento de dois (quando couber) e some −5 + 200 em 8 bits sem sinal. Qual o valor e o que isso diz sobre o estouro?
- **A2** [GUIADO] Escreva em bytes *little-endian* o campo `uint32_t 0xA1B2C3D4` e em *big-endian* o campo `uint16_t 1000`.
- **A3** [GUIADO] Para um mapa de 256 blocos recebidos, quantos bytes são necessários? Escreva as expressões para marcar, testar e limpar o bloco `k`.
- **A4** [GUIADO] **Intercalado (módulo 2):** um ADC de 12 bits (0 a 4095) lê a tensão de um divisor com referência de 3 300 mV. Escreva `mv = leitura * 3300 / 4095` com `uint16_t` e mostre o estouro para `leitura = 4095`. Corrija usando `uint32_t` e discuta o arredondamento.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Calcule o CRC-16/CCITT-FALSE (polinômio 0x1021, inicial 0xFFFF) de "123456789" por **programa** seu e compare com o valor de referência 0x29B1. Depois reimplemente com uma tabela de 256 entradas e compare a velocidade.
- **B2** [EXPLORADOR] **Intercalado (módulo 1):** o arquivo de testes de um serializador falha para `tamanho = 0x8000` em apenas um commit de 30. Use `git bisect run` com um *script* para localizar o commit e explique o tipo de defeito provável.
- **B3** [SEM CONSULTA] Calcule o `sizeof` de `struct { uint16_t a; uint8_t b; uint32_t c; uint8_t d; }` em uma máquina de 32 bits e depois reordene para o menor tamanho.

**Nível C (desafio)**

- **C1** Projete um formato de pacote de **128 bytes** com cabeçalho de campos de tamanho fixo, tipo, TTL, identificador de mensagem, índice e total de blocos, CRC e carga útil. Calcule a carga útil máxima e o desperdício de cabeçalho em %. Justifique cada campo.
- **C2** **Intercalado (módulo 2):** a corrente média de um nó depende do tempo em que o laço principal fica ocupado. Se uma função leva 40 ms e roda a cada 100 ms com 20 mA ativos e 2 mA ociosos, calcule a corrente média, e proponha uma reorganização que reduza o tempo ativo sem mudar o resultado.

## Simulador (especificação)

**Pergunta:** como o monte se fragmenta e como a pilha e o monte crescem durante a execução?

**Modelo.** Uma memória de N bytes dividida em regiões: `.data`, `.bss`, monte (crescendo para cima), pilha (crescendo para baixo). Um alocador de **primeiro encaixe** com lista de blocos livres e fusão de vizinhos. Eventos: `aloca(n)`, `libera(p)`, `chama(n_bytes_locais)`, `retorna()`.

**Hipóteses:** sem cache; sem alinhamento (ou alinhamento a 4, escolha e declare); pilha e monte colidem quando se encontram.

**Parâmetros:** N de 1 KB a 512 KB; distribuição de tamanhos de alocação; taxa de liberação.

**Saídas:** bytes livres, maior bloco livre, **índice de fragmentação** = 1 − (maior bloco livre / bytes livres), colisão pilha-monte.

**Testes de validação obrigatórios:**
1. Alocar e liberar tudo devolve um único bloco livre de tamanho N − regiões fixas.
2. A soma de blocos usados + livres + regiões fixas = N (invariante).
3. O cenário A-B-C, libera B, aloca 150 falha com 100 livres isolados + resto menor.
4. Sem liberações, nenhuma fragmentação.
5. Comparação com alocador de tamanho fixo: fragmentação nula.

**Experimentos:** preveja o índice de fragmentação para 10 mil alocações aleatórias de 8 a 256 bytes com liberação aleatória; depois simule; troque primeiro encaixe por melhor encaixe e compare.

**Limitações:** não modela fragmentação interna por alinhamento, nem o alocador real do ESP32.

## Projeto

**Modo:** [GUIADO] nos marcos 1 a 3, [EXPLORADOR] nos marcos 4 e 5.

**Objetivo:** escrever uma biblioteca **sem dependência de hardware** que serializa e desserializa um pacote de rede, calcula CRC, manipula um mapa de bits e é testada no PC.

**Restrições:** C++17; sem `malloc`/`new` nos módulos principais; sem `memcpy` de estruturas; toda ordem de bytes definida por deslocamentos; sem consultar o gabarito para o marco 5.

**Critérios de aceitação mensuráveis:**
1. Ida e volta de 10 000 pacotes aleatórios preservam todos os campos.
2. Um vetor de teste fixo (hexadecimal) produz exatamente os bytes esperados (escreva o vetor à mão primeiro).
3. O CRC de "123456789" é 0xF4 (CRC-8, 0x07) e 0x29B1 (CRC-16, 0x1021, inicial 0xFFFF).
4. Qualquer alteração de um bit no pacote faz o CRC falhar (teste exaustivo nos 128 bytes × 8 bits).
5. O mapa de bits de 256 posições ocupa 32 bytes e marca/limpa/conta corretamente.

**Marcos testáveis:** M1 campos e vetor fixo; M2 CRC; M3 mapa de bits; M4 teste de propriedades (aleatório); M5 teste de mutação (um bit).

**Riscos:** nenhum físico. O principal é o comportamento indefinido: compile com `-Wall -Wextra -fsanitize=undefined,address`.

**Rubrica:** 0 a 2 por critério.

**Retrospectiva:** que erro de tipo apareceu? Que *warning* ensinou algo? Quanto tempo no marco 5?

**Extensão "troque uma peça sem consulta":** mude o formato para *big-endian* e adapte os testes.

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| Serialização por esquema (por exemplo, Protocol Buffers, CBOR) | descreve o formato em um esquema e gera o código | o custo de bytes de cada campo, a evolução do formato e a ausência de campos opcionais | [EXPLORADOR] represente o seu cabeçalho de 7 bytes em um formato de esquema e compare o tamanho |
| Rust para embarcados | tipos e propriedade verificados na compilação, sem estouro silencioso em modo de depuração | como a linguagem elimina classes de defeito de D6 | [EXPLORADOR] compare como cada linguagem trata o estouro de A4 |
| MicroPython | linguagem interpretada em microcontroladores | produtividade contra memória e velocidade | [SEM CONSULTA] estime se o seu serializador cabe na RAM de um microcontrolador de 512 KB em MicroPython |

Detalhes dessas ferramentas são `SEM_FONTE` neste livro: confira nas páginas oficiais antes de afirmar.

## Verificação sem consulta

**Quiz:**

1. Como se obtém −x em complemento de dois?
2. Qual a decomposição de um binary32?
3. Escreva as quatro linhas que gravam um `uint32_t` em LE.
4. Por que `sizeof(struct)` pode ser maior que a soma dos campos?
5. O que é CRC e o que significa dizer que a divisão é em GF(2)?
6. Onde ficam `.data`, `.bss` e a pilha?
7. O que é fragmentação do monte?
8. Qual o risco de `uint16_t * 3300`?

**Tarefa de reconstrução:** sem consultar, escreva a função que lê um campo de 24 bits em LE de um vetor de bytes e a que testa o bit `k` de um mapa.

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
    A1: aritmética módulo 256. A4: o produto passa de 65 535. B2: busca binária no histórico. C1: some os bytes de cada campo e subtraia de 128.

!!! dica2 "Nível 2: estratégia"
    A3: 256 bits dividido por 8. A4: promova um operando a 32 bits antes de multiplicar. B3: ordene campos do maior para o menor alinhamento.

!!! dica3 "Nível 3: primeiro passo"
    A3: o byte é k/8 e o bit é k%8. A4: `(uint32_t)leitura * 3300u / 4095u`. B2: `git bisect start; git bisect bad; git bisect good <commit>; git bisect run ./teste.sh`.

## Referências

- {{ref:cppref}}
- {{ref:arduino}}
- {{ref:ieee754}}
- {{ref:rfc3629|exemplo de formato de bytes}}
