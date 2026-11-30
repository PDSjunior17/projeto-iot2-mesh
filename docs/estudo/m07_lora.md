# LoRa: rádio de longo alcance, do chirp ao tempo no ar

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Trabalhar em **dB e dBm** e calcular o **piso de ruído térmico** e a **sensibilidade** de um receptor.
2. Derivar, com números complexos, por que a modulação por *chirps* (CSS) transmite SF bits por símbolo e como o receptor os recupera com **dechirp e FFT**.
3. Calcular **taxa de bits**, **tempo de símbolo** e **tempo no ar** (*time on air*) de um pacote para qualquer SF, BW e CR.
4. Fazer o **orçamento de enlace** (*link budget*) e estimar o alcance com perda no espaço livre e com o modelo logarítmico.
5. Estimar a taxa de colisões de uma rede com acesso aleatório (ALOHA) e o efeito de um atraso aleatório antes de transmitir.
6. Explicar o papel do SX1262 (SPI, BUSY, DIO1, IRQ) e as regras de uso do rádio (antena, faixa, potência).

Critério: 70% dos problemas A e B, e o projeto com medições coerentes com o modelo.

## Pré-requisitos e diagnóstico

Módulos 2, 3, 4 e 6; números complexos e logaritmos (apêndice A).

1. Converta 22 dBm em mW e 0,5 mW em dBm.
2. Quanto vale e^(jθ) em θ = π? Qual o módulo de e^(jθ)?
3. Quantos símbolos distintos tem um alfabeto de 10 bits por símbolo?
4. O que a FFT calcula?
5. O que é uma condição de corrida de transmissões (colisão)?

Se errar 2 ou 4, leia o apêndice A (números complexos e DFT).

## Leituras-fonte

- {{ref:lora_basics|visão técnica de LoRa e LoRaWAN}}
- {{ref:sx1262|folha de dados do SX1262: sensibilidade, tempo no ar, comandos SPI}}
- {{ref:wiki_lora|resumo da modulação}}
- {{ref:wiki_friis|equação de Friis}}
- {{ref:wiki_aloha|ALOHA}}

## Derivação guiada

**Premissas:** ruído gaussiano branco; canal de propagação como perda determinística mais desvanecimento descrito por margem; relógio do transmissor e do receptor estáveis; um único transmissor ativo (sem colisão), salvo quando dito. **[modelo]**

### D1. Decibéis, ruído térmico e sensibilidade

**Passos demonstrados.**
1. dB é 10·log₁₀ da razão de potências; dBm é a potência em relação a 1 mW: P(dBm) = 10·log₁₀(P/1 mW). Somar dB equivale a multiplicar razões.
2. O ruído térmico em um resistor a temperatura T, em largura de banda B, tem potência N = k·T·B (k = 1,380649·10⁻²³ J/K). Para T = 290 K, kT = 4,0·10⁻²¹ W/Hz = −173,98 dBm/Hz ≈ **−174 dBm/Hz**. **[fato]**
3. Para B = 500 kHz: N = −174 + 10·log₁₀(5·10⁵) = −174 + 56,99 = **−117 dBm**.

A **sensibilidade** é a menor potência recebida com que o receptor decodifica: S = −174 + 10·log₁₀(BW) + NF + SNR_min, em que NF é a figura de ruído do receptor e SNR_min é a relação sinal-ruído mínima do SF.

**Lacunas:**
- (a) Mostre que somar 3 dB dobra a potência e que +10 dB multiplica por 10.
- (b) Calcule o piso de ruído para BW = 125 kHz e a diferença em dB para 500 kHz. O que isso diz sobre usar BW menor?
- (c) A tabela de SNR_min por SF é, para SF7 a SF12: −7,5; −10; −12,5; −15; −17,5; −20 dB. Calcule a sensibilidade para SF10 e BW = 500 kHz com NF = 6 dB.
- (d) Por que um receptor LoRa decodifica sinais **abaixo** do ruído (SNR negativo)? (veja D2)

### D2. A modulação CSS: *chirps* e a transformada de Fourier

**Passos demonstrados.** Seja N = 2^SF o número de amostras por símbolo (uma amostra por 1/BW segundo). O *upchirp* base em banda base é

```text
u[n] = exp( jπ n² / N ),   n = 0, 1, …, N−1
```

A frequência instantânea (derivada da fase dividida por 2π) cresce linearmente: n/N ciclos por amostra, varrendo de 0 a 1 ciclo/amostra, ou seja, toda a banda BW. O símbolo de valor k ∈ {0, …, N−1} é o chirp base **deslocado circularmente** de k amostras: uₖ[n] = u[(n + k) mod N].

*Passo 1: a forma fechada.* Para n + k < N,

```text
uₖ[n] = exp( jπ (n+k)² / N ) = exp( jπ n²/N ) · exp( j2π n k / N ) · exp( jπ k²/N )
```

pois (n+k)² = n² + 2nk + k².

**Lacunas:**
- (a) Mostre que a mesma expressão vale para n + k ≥ N (quando o índice dá a volta), usando N par.
- (b) *Dechirp:* multiplique uₖ[n] pelo conjugado do chirp base, u*[n] = exp(−jπ n²/N), e mostre que o resultado é um **tom** exp(j2π nk/N) vezes uma constante de módulo 1.
- (c) A DFT de um tom exp(j2π nk/N) em N pontos tem módulo N na posição k e zero nas demais (ortogonalidade das exponenciais). Conclua que o índice do pico da FFT dá k, ou seja, **SF bits** por símbolo.
- (d) Ganho de processamento: com ruído branco de variância σ² por amostra e sinal de amplitude A, calcule a relação sinal-ruído no pico da FFT (potência do pico / potência do ruído em um *bin*) e mostre que melhora em N (10·log₁₀ N dB). Relacione com o fato de a sensibilidade melhorar ≈ 2,5 dB por SF.
- (e) Por que símbolos diferentes são ortogonais, e por que a mesma banda pode ser usada por SFs diferentes com pouca interferência mútua?

**Consequências (a derivar nos exercícios):**
- Tempo de símbolo Tₛ = N/BW = 2^SF/BW.
- Taxa de símbolos Rₛ = BW/2^SF; taxa de bits Rᵦ = SF · BW/2^SF · CR, com CR = 4/(4 + c), c = 1, …, 4.

### D3. Tempo no ar

**Passos demonstrados.** O pacote é: preâmbulo (n_pre símbolos mais 4,25 símbolos de sincronização), cabeçalho opcional, carga útil e CRC opcional. O número de símbolos da carga útil (convenção do fabricante) **[convenção]** é

```text
n_carga = 8 + max( ⌈ (8·PL − 4·SF + 28 + 16·CRC − 20·IH) / (4·(SF − 2·DE)) ⌉ · (c + 4), 0 )
```

em que PL é a carga em bytes, CRC = 1 se há CRC, IH = 1 se o cabeçalho é implícito (0 se explícito), DE = 1 se a otimização de baixa taxa está ligada (obrigatória quando Tₛ > 16 ms), e c é o índice de CR (1 para 4/5).

O tempo total é T_ar = (n_pre + 4,25 + n_carga) · Tₛ.

*Exemplo:* SF7, BW 125 kHz, PL = 10, CRC ligado, cabeçalho explícito, preâmbulo 8, CR 4/5. Tₛ = 128/125 000 = 1,024 ms. Numerador = 80 − 28 + 28 + 16 = 96; denominador = 28; ⌈96/28⌉ = 4; 4·5 = 20; n_carga = 28. T_ar = (8 + 4,25 + 28)·1,024 = **41,2 ms**.

**Lacunas:**
- (a) Calcule o tempo no ar de um pacote de **128 bytes** com SF10, BW 500 kHz, CR 4/5, preâmbulo 8, CRC ligado, cabeçalho explícito. Verifique que dá ≈ 308 ms.
- (b) Explique de onde vem o fator (c + 4): cada grupo de 4 bits de dados vira 4 + c bits codificados; os bits são intercalados em blocos de SF palavras, e cada bloco gera 4 + c símbolos.
- (c) Mostre que dobrar a banda reduz o tempo no ar pela metade (para o mesmo SF) e que subir um SF multiplica o tempo por um fator **um pouco menor que 2** (porque cada símbolo passa a carregar mais bits). Calcule a razão entre SF10 e SF9 para 128 bytes, BW 500 kHz.
- (d) Calcule a taxa de bits efetiva do enlace do item (a) e compare com a fórmula de Rᵦ.
- (e) Qual a quantidade máxima de pacotes de 128 bytes por hora se houvesse um limite de 1% de ocupação? (Esse é o limite de ocupação em outras regiões; veja o apêndice E.)

### D4. Orçamento de enlace e alcance

**Passos demonstrados.** A equação de Friis dá a razão de potências no espaço livre: P_r/P_t = G_t · G_r · (λ/(4πd))². Em dB, com d em km e f em MHz:

```text
FSPL(dB) = 20·log₁₀(d) + 20·log₁₀(f) + 32,44
```

pois 20·log₁₀(4π·10³·10⁶/c) = 32,44, com c = 299 792 458 m/s.

O enlace funciona se P_t + G_t + G_r − L − margem ≥ S.

**Lacunas:**
- (a) Deduza a constante 32,44 a partir de Friis.
- (b) Com P_t = 14 dBm, G_t = G_r = 2 dBi, S = −126 dBm (SF10, BW 500 kHz), margem de desvanecimento 10 dB, calcule a perda máxima admissível e o alcance no espaço livre a 917 MHz. Por que o número é irrealista na prática?
- (c) Use o **modelo logarítmico** PL(d) = PL(d₀) + 10·n·log₁₀(d/d₀) com d₀ = 1 m (calcule PL(d₀) por Friis) e n = 2,7; 3; 3,5 e estime o alcance.
- (d) Por que antenas dentro de uma sala, cabos longos e *plugues* ruins podem custar 10 dB ou mais, e o que isso faz com o alcance?
- (e) Cada 6 dB de ganho dobra o alcance no espaço livre. Mostre por quê.

### D5. Acesso aleatório e colisões

**Passos demonstrados (ALOHA puro).** Suponha chegadas de pacotes de Poisson, com G = número médio de tentativas por duração de pacote. Um pacote só tem sucesso se **nenhum outro** começar no intervalo de duração 2T ao seu redor (período vulnerável). A probabilidade de zero chegadas em 2T é e^(−2G). A vazão é S = G·e^(−2G).

**Lacunas:**
- (a) Derive S(G) e mostre que o máximo é 1/(2e) ≈ 0,184 em G = 0,5.
- (b) Cada nó envia um pacote de 128 bytes (T ≈ 0,308 s) por minuto: qual a carga G por nó e quantos nós levam o canal a G = 0,5?
- (c) *Atraso aleatório:* dois vizinhos que acabaram de receber o mesmo pacote retransmitem após atrasos independentes e uniformes em [0, W]. Mostre que a probabilidade de colisão (diferença dos atrasos menor que o tempo no ar τ) é P = 1 − (1 − τ/W)² e calcule para W = 1,2 s e τ = 0,308 s. Como reduzi-la?
- (d) Qual o efeito da escuta antes de falar (CAD / *listen before talk*) e por que ele **não elimina** as colisões (nós escondidos)?
- (e) Efeito de captura: por que o pacote mais forte pode sobreviver a uma colisão?

### D6. O rádio SX1262 como periférico

**Passos demonstrados.** O rádio é controlado por SPI: o microcontrolador envia **comandos** (definir frequência, parâmetros de modulação, parâmetros de pacote, potência, entrar em transmissão ou recepção, ler buffer). Duas linhas extras: **BUSY** (o rádio está processando; só se envia comando com BUSY baixo) e **DIO1** (interrupção: fim de transmissão, pacote recebido, erro de CRC, tempo esgotado). A **palavra de sincronia** separa redes: 0x12 para redes privadas e 0x34 para o LoRaWAN público (convenção). **[convenção]**

**Lacunas:**
- (a) Por que usar **interrupção** (DIO1) em vez de ficar consultando (*polling*) o rádio? Relacione com o módulo 6 e com a energia.
- (b) Calcule o tempo gasto no SPI para escrever 128 bytes a 10 MHz (módulo 4) e compare com o tempo no ar.
- (c) Por que o CRC do pacote LoRa e o CRC da sua camada superior (módulo 3) **não** são redundantes?
- (d) O que acontece se você transmitir sem antena? E se usar potência acima da permitida? (módulo 2 e apêndice E)

## Perguntas de reflexão

1. Por que o LoRa troca **taxa de dados** por **alcance** aumentando o SF?
2. Autoexplicação: por que o ruído térmico depende só da temperatura e da banda, e não da frequência da portadora?
3. Por que a sensibilidade piora 3 dB cada vez que a banda dobra, e por que o tempo no ar cai à metade?
4. Qual a diferença entre "o sinal está abaixo do ruído" e "o sinal não pode ser decodificado"?
5. Por que a modulação por chirps é robusta a **desvio de frequência** do relógio de cristal?
6. Autoexplicação: por que um relógio com erro pequeno de frequência desloca o pico da FFT, e como o preâmbulo permite corrigir?
7. Por que o tempo no ar é o recurso escasso de uma rede LoRa?
8. Por que a banda de 500 kHz é usada em alguns projetos mesmo com sensibilidade pior? (Dica: apêndice E.)

## Exemplo resolvido

**Tarefa:** projetar o enlace de dois nós a 917 MHz com SF10, BW 500 kHz, CR 4/5, 128 bytes por pacote.

1. Tₛ = 2¹⁰/500 000 = **2,048 ms**; Rₛ = 488,3 símbolos/s.
2. Rᵦ = 10 · 488,3 · 0,8 = **3 906 bits/s**.
3. Tempo no ar: numerador = 8·128 − 4·10 + 28 + 16 = 1 028; denominador = 4·10 = 40; ⌈1 028/40⌉ = 26; 26·5 = 130; n_carga = 138; T_ar = (8 + 4,25 + 138)·2,048 ms = **307,7 ms**.
4. Sensibilidade: S = −174 + 57 + 6 − 15 = **−126 dBm**.
5. Perda máxima com P_t = 14 dBm, ganhos 2 + 2 dBi e margem 10 dB: 14 + 4 + 126 − 10 = **134 dB**.
6. Com n = 3 e PL(1 m) = 31,7 dB: d = 10^((134 − 31,7)/30) = **2,6 km**.

**Comentário.** O alcance real depende fortemente do ambiente (n) e de obstáculos. Os números servem para **comparar** configurações, não para prometer alcance.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule Tₛ, Rₛ e Rᵦ para SF7/BW125, SF12/BW125 e SF10/BW500 (CR 4/5).
- **A2** [GUIADO] Calcule o tempo no ar de pacotes de 20 bytes com SF12/BW125 (CR 4/5, preâmbulo 8, CRC, cabeçalho explícito, DE = 1).
- **A3** [GUIADO] Calcule a sensibilidade para SF7/BW125 e SF12/BW125 com NF = 6 dB e compare.
- **A4** [GUIADO] **Intercalado (módulo 4):** compare o tempo de SPI para escrever 128 bytes a 10 MHz com o tempo no ar de 307,7 ms. Que fração é?

**Nível B (difícil)**

- **B1** [EXPLORADOR] Demonstre numericamente o D2: gere um símbolo k = 37 com N = 128, multiplique pelo conjugado do chirp base e confira que a FFT tem o pico em 37. Depois some ruído gaussiano e meça a taxa de erro de símbolo contra SNR, para achar o SNR_min de SF7 e compare com −7,5 dB.
- **B2** [EXPLORADOR] **Intercalado (módulo 6):** uma tarefa de recepção tem de reiniciar a escuta em até 10 ms após o fim de um pacote de 128 bytes. Mostre, com o tempo de resposta, que a prioridade correta é maior que a da tela, e calcule quantos pacotes por segundo o rádio pode receber em SF10/BW500 sem sobrecarga.
- **B3** [SEM CONSULTA] Sem calculadora, estime em quanto aumenta o alcance (espaço livre) quando você troca uma antena de 2 dBi por uma de 8 dBi nas duas pontas.

**Nível C (desafio)**

- **C1** Projete uma rede de 50 nós, cada um enviando 1 pacote de 128 bytes a cada 5 minutos, em SF10/BW500 e com retransmissão por inundação (cada nó repete uma vez com atraso aleatório). Estime a carga G, a probabilidade de colisão e a utilização do canal, e diga se o projeto é viável. Proponha duas mudanças.
- **C2** **Intercalado (módulo 3):** mostre que o CRC do pacote LoRa de 16 bits detecta qualquer rajada de erros de até 16 bits, e explique por que, mesmo assim, o protocolo de cima deve ter a sua verificação (conceito de integridade ponta a ponta).

## Simulador (especificação)

**Pergunta:** como SF, BW e CR determinam taxa, tempo no ar, alcance e colisões?

**Modelo.** (1) Modulador e demodulador CSS em banda base, com ruído gaussiano; (2) calculadora de tempo no ar, sensibilidade e alcance; (3) rede de N nós com chegadas de Poisson e colisões por sobreposição temporal (e captura opcional por diferença de potência ≥ 6 dB).

**Hipóteses:** canal AWGN; sem desvanecimento (versão 1), com margem fixa (versão 2); sem sincronização imperfeita de relógio (versão 1).

**Parâmetros:** SF 7 a 12, BW 125/250/500 kHz, CR 1 a 4, PL 1 a 255, N de 1 a 500 nós, intervalo de envio.

**Saídas:** símbolos recuperados, taxa de erro de símbolo, tempo no ar, vazão, probabilidade de colisão, entrega.

**Testes de validação obrigatórios:**
1. O pico da FFT cai em k para todos os k ∈ {0, …, N−1} sem ruído.
2. Tempo no ar: SF7/BW125, PL = 10, CRC, cabeçalho explícito, preâmbulo 8 → **41,2 ms**; SF10/BW500, PL = 128 → **307,7 ms**; SF12/BW125, PL = 20, DE = 1 → **1 318,9 ms**.
3. Com N = 1 nó, entrega de 100%.
4. A vazão simulada de ALOHA puro coincide com G·e^(−2G) dentro de 5% para G ≤ 1 (100 000 pacotes).
5. A taxa de erro de símbolo cai monotonicamente com o SNR.

**Experimentos:** preveja a vazão máxima para G = 0,5; depois simule. Compare SF10 e SF7 para o mesmo tráfego.

**Limitações:** não modela desvanecimento multipercurso, interferência de outras redes, nem erros de relógio; o limiar de SNR real do chip depende da implementação.

## Projeto

**Modo:** [GUIADO] nos marcos 1 a 3, [EXPLORADOR] nos marcos 4 e 5.

**Objetivo:** montar uma calculadora e um teste de bancada: dois nós trocam pacotes e você mede RSSI, SNR e perda de pacotes em função de SF, potência e distância.

**Restrições:** **antena sempre conectada** antes de ligar o rádio; potência de transmissão dentro do limite legal; frequência dentro da faixa permitida; pelo menos 3 metros entre as placas nas medidas de alcance.

**Critérios de aceitação:**
1. A calculadora reproduz os três valores de tempo no ar do simulador.
2. Os dois nós trocam 100 pacotes e a perda é anotada; o tempo medido no ar (por cronômetro de eventos de fim de transmissão) concorda com a fórmula com erro ≤ 5%.
3. O RSSI medido diminui com a distância conforme o modelo logarítmico, e você estima o expoente n com regressão linear (log da distância contra RSSI).
4. Uma tabela relaciona SF, tempo no ar e SNR mínimo observado.
5. Um relatório de uma página compara alcance previsto e medido e lista as causas da diferença.

**Marcos:** M1 calculadora; M2 troca de pacotes; M3 medir tempo no ar; M4 medir RSSI × distância; M5 relatório.

**Riscos e segurança:** transmitir sem antena danifica o amplificador; respeitar a legislação (apêndice E); não usar baterias sem proteção (módulo 2).

**Escada de dicas (marcos 4 e 5):** (1) RSSI em dBm é linear em log₁₀(d); (2) a inclinação é −10n; (3) repita cada distância 20 vezes e use a mediana.

**Rubrica:** 0 a 2 por critério. **Retrospectiva:** que fonte de erro dominou? Quanto custou o ambiente?

**Extensão "troque uma peça sem consulta":** refaça o teste mudando o SF e preveja a diferença de alcance antes de medir.

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:ttn|LoRaWAN e The Things Network}} | topologia em estrela: nós falam com *gateways*, que levam os dados a um servidor de rede; adaptação de taxa por enlace | por que uma estrela é mais simples e eficiente que uma malha, e quais as dependências (gateway, internet) | [EXPLORADOR] liste três diferenças de tráfego e de arquitetura em relação à sua rede |
| {{ref:meshtastic|Meshtastic}} | malha LoRa com roteamento por inundação controlada em dispositivos prontos | decisões de projeto de uma malha existente, como evitar tempestades de transmissão | [EXPLORADOR] compare o tratamento de duplicados e de TTL com o seu D5 |
| {{ref:reticulum|Reticulum}} | pilha de rede criptográfica que usa LoRa (e outros meios) com roteamento por anúncios | endereçamento por criptografia e independência do meio físico | [SEM CONSULTA] explique que problema do seu protocolo um anúncio de rota resolveria |
| {{ref:meshcore|MeshCore}} | malha LoRa que usa repetidores dedicados e caminhos conhecidos | outra forma de reduzir a transmissão redundante | [EXPLORADOR] compare, em carga de canal, inundação cega e caminho conhecido |

Detalhes de funcionamento desses projetos mudam com as versões: **confira nas páginas oficiais** antes de afirmar qualquer comparação.

## Verificação sem consulta

**Quiz:**

1. Fórmula do ruído térmico em dBm.
2. Fórmula da sensibilidade e os termos.
3. Escreva uₖ[n] e o resultado do dechirp.
4. Tₛ, Rₛ, Rᵦ em função de SF, BW, CR.
5. Fórmula do tempo no ar (todos os termos).
6. FSPL em dB com d em km e f em MHz.
7. Vazão do ALOHA puro e o valor máximo.
8. Para que serve o pino BUSY e o DIO1?

**Tarefa de reconstrução:** com o texto fechado, calcule o tempo no ar de 64 bytes em SF9/BW250/CR 4/5 e estime o alcance em n = 3 com P_t = 14 dBm.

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
    A2: use a fórmula do tempo no ar com DE = 1. B1: o dechirp transforma o símbolo em um tom. B2: tempo de resposta do módulo 6. C1: carga G = N·λ·T_ar.

!!! dica2 "Nível 2: estratégia"
    A1: Rₛ = BW/2^SF. A3: use a tabela de SNR. B3: ganho total de 12 dB. C1: some o tráfego original e as repetições.

!!! dica3 "Nível 3: primeiro passo"
    A2: Tₛ = 4096/125 000 = 32,768 ms; numerador = 8·20 − 4·12 + 28 + 16 = 156; denominador = 4·(12 − 2) = 40. B3: cada 6 dB dobra o alcance.

## Referências

- {{ref:lora_basics}}
- {{ref:sx1262}}
- {{ref:wiki_lora}}
- {{ref:wiki_friis}}
- {{ref:wiki_aloha}}
- {{ref:ttn}}
- {{ref:meshtastic}}
- {{ref:reticulum}}
- {{ref:meshcore}}
