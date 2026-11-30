# Fórmulas e cálculos

## LoRa: símbolo, velocidade e tempo no ar

**Tempo de símbolo:** `Ts = 2^SF / BW`

**Velocidade bruta:** `Rb = SF × (BW / 2^SF) × CR`, com `CR = 4 / (4 + n)` para o coding rate `4/(4+n)` (n = 1 a 4).

**Tempo no ar** (Semtech), para um pacote de `PL` bytes:

```
DE   = 1 se Ts > 16 ms (otimização de baixa velocidade), senão 0
Npre = preâmbulo (símbolos)             (aqui 8)
CRC  = 1 se o CRC está ligado           (aqui 1)
IH   = 1 se o cabeçalho é implícito     (aqui 0)
n    = 8 + max( ceil( (8·PL − 4·SF + 28 + 16·CRC − 20·IH) / (4·(SF − 2·DE)) ) × (n_cr + 4), 0 )
T    = (Npre + 4,25) × Ts + n × Ts          com n_cr = 1 para CR 4/5
```

### Exemplo: 128 bytes em SF10, BW 500 kHz, CR 4/5

- `Ts = 1024 / 500 000 = 2,048 ms`; `DE = 0`.
- `(8·128 − 4·10 + 28 + 16 − 0) = 1028`; `1028 / (4·10) = 25,7` → `ceil = 26`.
- `n = 8 + 26 × 5 = 138` símbolos.
- Preâmbulo: `(8 + 4,25) × 2,048 = 25,1 ms`; dados: `138 × 2,048 = 282,6 ms`.
- **Total = 307,7 ms** (o valor usado em todo o projeto: 308 ms).

Outros pacotes no mesmo padrão (calculados com a mesma fórmula): ACK de 6 bytes 62 ms; cabeçalho de 15 bytes 82 ms; NACK de 38 bytes 123 ms; pacote de 255 bytes 574 ms.

## Sensibilidade e orçamento de enlace

```
S (dBm)   = −174 + 10·log10(BW em Hz) + NF + SNRmín
SNRmín    = −7,5 (SF7) −10 (SF8) −12,5 (SF9) −15 (SF10) −17,5 (SF11) −20 (SF12)  dB
Prx (dBm) = Ptx + Gtx + Grx − perdas
FSPL (dB) = 32,44 + 20·log10(d em km) + 20·log10(f em MHz)
Margem    = Prx − S
```

Exemplo: BW 500 kHz, SF10, NF = 6 dB (suposto): `S = −174 + 57 + 6 − 15 = −126 dBm`. A 917 MHz e 1 km, `FSPL = 32,44 + 0 + 59,25 = 91,7 dB`.

## Tamanhos e contagens

| Quantidade | Fórmula | Valor |
|---|---|---|
| Blocos de uma mensagem | `ceil(bytes / 121)` | 3 000 B → 25 |
| Máximo de uma mensagem | `255 × 121` | 30 855 B |
| Conteúdo útil num pacote, nível 1 individual | `114 − 48` | 66 B |
| Conteúdo útil num pacote, grupo privado | `114 − 40` | 74 B |
| Referência de arquivo | `1 + 34 + 16 + nome` | 51 a 66 B |
| IDs num resumo | `(128 − 8) / 4` | 30 |
| Bitmap do NACK | 32 bytes = 256 bits (bit 255 = "falta o cabeçalho") | |

**Colisão de identificadores (aniversário):** com `N` valores possíveis, a probabilidade de alguma colisão entre `k` identificadores sorteados passa de 50 % perto de `k ≈ 1,177 × √N`. Para 4 bytes (`N = 2^32`): `k ≈ 77 000`.

## Cotas e consumo (estimativas)

- **Sessões MQTT:** 1 nó ligado o mês todo = 43 200 min; 2 nós = 86 400 min.
- **Gravações no Firestore:** 2 por leitura; 1 leitura por minuto = 2 880 gravações por dia por estação.
- **Leituras do site:** até 1 500 documentos por abertura de gráfico (limite da consulta).
