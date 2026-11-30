# Matemática de apoio

Este apêndice reúne as ferramentas matemáticas usadas nos módulos. Cada seção traz a ideia, a fórmula e um exemplo curto.

## Logaritmos e decibéis

O logaritmo na base b de x, log_b x, é o expoente y tal que bʸ = x. Propriedades: log(ab) = log a + log b; log(aᵇ) = b·log a; log_b x = ln x / ln b. Valores úteis: log₁₀ 2 ≈ 0,301; log₂ 10 ≈ 3,32; ln 2 ≈ 0,693.

O **decibel** mede razão de potências: dB = 10·log₁₀(P₂/P₁). Razão de amplitudes (tensões): 20·log₁₀(V₂/V₁), porque a potência é proporcional ao quadrado da amplitude. **dBm** é dB relativo a 1 mW: 0 dBm = 1 mW; 10 dBm = 10 mW; 20 dBm = 100 mW; 22 dBm ≈ 158 mW. Somar dB multiplica razões: +3 dB ≈ ×2; +10 dB = ×10; +6 dB ≈ ×4 em potência (×2 em amplitude).

## Aritmética modular

a ≡ b (mod n) significa que n divide a − b. Soma e produto respeitam a congruência. O **inverso** de a módulo n existe se mdc(a, n) = 1 e satisfaz a·a⁻¹ ≡ 1. O **algoritmo de Euclides estendido** calcula x e y com a·x + n·y = mdc. O **pequeno teorema de Fermat**: se p é primo e p ∤ a, a^(p−1) ≡ 1 (mod p); logo a⁻¹ ≡ a^(p−2). **Exponenciação rápida**: aᵏ mod n em ≈ log₂ k multiplicações, elevando ao quadrado repetidamente. Exemplo: 3⁻¹ mod 11 = 3⁹ mod 11 = 4.

## Números complexos, Euler e a DFT

Um número complexo z = a + jb (j² = −1) tem módulo |z| = √(a² + b²) e fase arg z. A **fórmula de Euler**: e^(jθ) = cos θ + j·sen θ; logo |e^(jθ)| = 1 e e^(jπ) = −1. O produto soma fases: e^(jα)·e^(jβ) = e^(j(α+β)); o conjugado inverte a fase: (e^(jθ))* = e^(−jθ).

A **transformada discreta de Fourier** de N amostras x[n] é X[m] = Σₙ x[n]·e^(−j2πnm/N). Para x[n] = e^(j2πnk/N): X[m] = N se m = k e 0 caso contrário, por causa da soma geométrica das raízes da unidade: Σₙ e^(j2πnd/N) = 0 para d inteiro não múltiplo de N. A FFT calcula a DFT em O(N log N).

## Probabilidade

**Poisson:** chegadas independentes à taxa λ: a probabilidade de k chegadas em um intervalo de duração t é e^(−λt)(λt)ᵏ/k!; de zero chegadas, e^(−λt).
**Aniversário:** para n itens escolhidos ao acaso entre N possibilidades, P(sem repetição) ≈ e^(−n²/2N); logo a probabilidade de repetição p ≈ n²/(2N) para p pequeno, e n ≈ √(2N·ln(1/(1−p))).
**Probabilidade de eventos independentes:** P(A e B) = P(A)·P(B). **Esperança:** E[X] = Σ x·P(x); linearidade E[X + Y] = E[X] + E[Y].

## Equações diferenciais de primeira ordem

dy/dt = −y/τ tem solução y(t) = y₀e^(−t/τ). Já dy/dt = (y∞ − y)/τ tem solução y(t) = y∞ + (y₀ − y∞)e^(−t/τ). Separação de variáveis: ∫ dy/(y∞ − y) = ∫ dt/τ. Na carga de um capacitor com y(0) = 0: y = y∞(1 − e^(−t/τ)); 63,2% em t = τ; 90% em 2,303τ.

## Polinômios em GF(2) e CRC

GF(2) tem dois elementos, 0 e 1, com soma = XOR e produto = E. Um polinômio com coeficientes em GF(2) é uma sequência de bits. A **divisão** é a divisão longa com XOR. O CRC é o resto da divisão de M(x)·xʳ pelo gerador G(x) de grau r.

## Mínimos quadrados

Para pares (xᵢ, yᵢ), a reta ŷ = a + bx que minimiza Σ(yᵢ − a − bxᵢ)² tem b = (nΣxy − ΣxΣy)/(nΣx² − (Σx)²) e a = ȳ − b·x̄. A soma dos resíduos é zero.

## Somas úteis

1 + 2 + … + n = n(n+1)/2; 1 + r + … + rⁿ⁻¹ = (rⁿ − 1)/(r − 1); 2⁰ + 2¹ + … + 2ⁿ⁻¹ = 2ⁿ − 1. Aproximação: ln(1 − x) ≈ −x para x pequeno.

## Exercícios do apêndice

1. [GUIADO] Calcule 10·log₁₀(250) e converta 17 dBm em mW.
2. [GUIADO] Calcule 7⁻¹ mod 40 por Euclides estendido e confira.
3. [GUIADO] Mostre que Σₙ₌₀^(N−1) e^(j2πn/N) = 0 para N = 4 listando os quatro termos.
4. [EXPLORADOR] Derive a aproximação do aniversário a partir do produto (1 − 1/N)(1 − 2/N)…(1 − (n−1)/N).
5. [SEM CONSULTA] Resolva dy/dt = (5 − y)/2 com y(0) = 1 e calcule y(2).

Respostas: 1) ≈ 23,98 dB e ≈ 50 mW; 2) 7·23 = 161 = 4·40 + 1, logo 23; 3) 1 + j − 1 − j = 0; 4) veja o módulo 1 (D3); 5) y(t) = 5 − 4e^(−t/2); y(2) = 5 − 4/e ≈ 3,53.
