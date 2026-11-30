# Especificação do protocolo — versão 1

Fonte única de verdade para as três implementações (firmware do nó, biblioteca
Arduino e biblioteca Flutter). Qualquer mudança aqui exige atualizar
`tools/gerar_vetores.py` e os testes das duas linguagens.

## 1. Convenções

- Inteiros multibyte em **little-endian**.
- IDs de usuário, de grupo e de mensagem têm **4 bytes**; o valor `0` é inválido.
- Pacote LoRa com no máximo **128 bytes** (mantém cada transmissão abaixo de
  400 ms em SF10/BW500 — ver `docs/hardware.md`).
- Integridade: **CRC-16 do próprio LoRa** (camada física). Pacote corrompido é
  descartado pelo rádio; não há campo de CRC no protocolo.

## 2. Byte de controle (primeiro byte de todo pacote)

| Bits | Campo | Valores |
|---|---|---|
| 7–5 | IDI | tipo do pacote (0–7) |
| 4 | Nível | 0 = sem criptografia, 1 = criptografado |
| 3 | Grupo | 1 = o destino é um ID de grupo |
| 2 | Comprimido | 1 = conteúdo em deflate cru (RFC 1951) |
| 1–0 | — | reservados, enviar 0 |

## 3. Pacotes

Campos comuns: `ctrl(1) ttl(1) msg_id(4)`.

| IDI | Tipo | Formato | Tamanho |
|---|---|---|---|
| 0 | Mensagem normal | comum + `destino(4) remetente(4) dados(0..114)` | 14–128 |
| 1 | Bloco | comum + `n_bloco(1) dados(1..121)` | 8–128 |
| 2 | Cabeçalho | comum + `destino(4) remetente(4) n_blocos(1..255)` | 15 |
| 3 | IPFS | comum + `destino(4) remetente(4) referência(1..114)` ([arquivos](arquivos_ipfs.md)) | 15–128 |
| 4 | ACK | comum | 6 |
| 5 | NACK | comum + `bitmap(32)` | 38 |
| 6 | Presença | comum (o campo `msg_id` leva o **ID do nó**) | 6 |
| 7 | Resumo | comum (`msg_id` = ID do nó) + `parte(1) n_pendentes(1) ids(4·n)`, n ≤ 30 | 8–128 |

- **Mensagem até 114 B** (depois de comprimida/criptografada) → um IDI 0.
- **Maior que 114 B** → IDI 2 seguido de `n` blocos IDI 1 de 121 B (o último
  pode ser menor), numerados de 0 a n−1. Máximo: 255 × 121 = 30 855 B.
  Acima disso, usar IPFS (IDI 3).
- **NACK**: bit `i` do bitmap (byte `i/8`, bit `i%8`, LSB primeiro) = 1 → bloco
  `i` faltando. O **bit 255** significa "falta o cabeçalho" (não existe bloco 255).
- **ACK**: o destinatário confirmou. Mensagens de **grupo não têm ACK**.
- **Resumo**: `parte` = índice desta parte (4 bits altos) e total de partes − 1
  (4 bits baixos), até 16 partes. Os primeiros `n_pendentes` IDs são de
  mensagens pendentes; os demais, de registros de entregues.

## 4. TTL

- Conta **saltos**. Padrão **7**.
- O dispositivo do usuário pode mandar qualquer valor; o nó de origem sempre
  usa 7. Cada nó retransmite com TTL − 1 e não retransmite se chegar a 0.
- NACK e respostas a NACK usam TTL 1 (só vizinhos diretos).

## 5. Comportamento do nó

### Recepção de mensagem (IDI 0, 2+1, 3)
1. Já conhecida? Ignora (deduplicação pela tabela). Se já está **entregue**,
   responde com ACK (no máximo 1 por minuto), para o outro nó parar de reenviar.
   Se está **pendente**, adia o próprio reenvio periódico (outro já reenviou).
2. Em blocos: guarda os blocos (podem chegar antes do cabeçalho) até completar.
3. Completa: se o destinatário está conectado neste nó, entrega por BLE e
   **não retransmite**; senão guarda e retransmite a mensagem inteira
   (TTL − 1) depois de um atraso aleatório.
4. Grupo: entrega a todos os membros conectados (menos o remetente) e
   sempre retransmite.

### Blocos perdidos (NACK)
- Mensagem incompleta sem blocos novos por **5 s** → NACK (TTL 1) com o bitmap
  do que falta. Até **3** tentativas; depois espera os reenvios periódicos.
- Vizinho que tem os blocos responde com eles (TTL 1) após atraso aleatório
  de até 1,5 s. Se ouvir outro vizinho mandando o mesmo bloco, cancela
  (supressão de respostas duplicadas).

### Presença e volta ao alcance (IDI 6)
- Cada nó anuncia a presença a cada **20 s** (±20%), com TTL 1 (nunca é
  retransmitida). O ID do nó são os 4 últimos bytes do MAC.
- Vizinho **novo**, ou que ficou mais de **60 s** sem ser ouvido: o nó responde
  com o próprio anúncio e inicia a **sincronização** (abaixo).
- Sem isso, dois nós que se afastam e se reaproximam só voltariam a trocar o
  que ficou guardado no próximo reenvio periódico (até 2 h depois).
- O nó rejeita IDI 6 e 7 vindos do dispositivo BLE e nunca os entrega por BLE;
  eles também não passam pelo nó de internet.

### Sincronização (IDI 7)
Em vez de reenviar tudo ao encontrar um vizinho, os nós trocam a **lista do
que têm** e cada um manda só o que falta ao outro.

- O resumo lista os IDs das mensagens **pendentes completas** e dos registros
  de **entregues**, em partes de até 30 IDs, com TTL 1. Mensagens incompletas
  ficam de fora (o vizinho manda inteira; o que já chegou não se perde).
- Quem recebe um resumo completo:
  1. marca como **entregue** o que tem pendente e o vizinho lista como
     entregue (o resumo vale como ACK) e repassa o ACK;
  2. **reenvia em 1–8 s** as suas pendentes que o vizinho não listou;
  3. responde com o próprio resumo, se não mandou um nos últimos 10 s.
- Quando: ao aparecer um vizinho novo (1–4 s depois) e, com a rede parada, a
  cada **30 min** (±20%) se houver vizinhos e a fila estiver vazia.
- Plano B: se nenhum resumo chegar em **20 s** depois de um vizinho novo
  (pacote perdido, nó de versão antiga), o nó reenvia todas as pendentes.
- Todos os vizinhos ouvem o resumo e agem; a supressão de reenvios (ouvir a
  cópia de outro adia o próprio) evita a repetição.

### Eco (repetição rápida na origem)
- Depois de transmitir uma mensagem que veio de um dispositivo seu, o nó de
  origem espera **12 s** para ouvir um vizinho repassá-la (ou o ACK).
- Sem eco, e havendo vizinhos ativos, repete a mensagem (até **2** vezes).
  Cobre a perda no primeiro salto, que antes só era corrigida no reenvio de
  2 min. Nós de repasse não fazem isso, para não triplicar o tráfego nas pontas.

### Fila de transmissão
Pacotes de controle (ACK, NACK, presença e resumo) passam à frente dos dados
na fila, sem passar uns dos outros: são curtos e perdem o valor se esperarem
atrás de várias mensagens.

### Entrega e ACK
- O dispositivo confirma (comando CONFIRMAR) depois de remontar e
  descomprimir. O nó marca **entregue**, apaga o conteúdo, guarda só o
  registro e espalha um ACK (TTL 7).
- Quem recebe o ACK marca entregue, retransmite (TTL − 1) e avisa o remetente
  se ele estiver conectado (evento ENTREGUE).

### Tempos
| Regra | Valor |
|---|---|
| Reenvio periódico das pendentes (TTL cheio) | 2 min, 10 min, 30 min, depois a cada 2 h (±20%) |
| Anúncio de presença | 20 s (±20%); vizinho perdido após 60 s |
| Resumo com a rede parada | 30 min (±20%); mínimo de 10 s entre dois resumos do mesmo nó |
| Silêncio depois de ouvir um pacote | 500 ms + sorteio de até 600 ms (quem ouviu o mesmo pacote não sai junto) |
| Mensagem não entregue expira | 72 h |
| Registro de entregue expira | 7 dias (maior que 72 h para cópias atrasadas não "ressuscitarem") |
| Atraso aleatório antes de transmitir | 100–1200 ms |
| Pausa entre mensagens diferentes | 2–3,5 s (vizinhos retransmitem a anterior) |
| Antes de transmitir | RSSI instantâneo < −100 dBm **e** CAD livre |

## 6. BLE (nó = servidor GATT, dispositivo = cliente)

Serviço `6e4c0001-7b3a-4c8e-9f2a-1a2b3c4d5e6f`, nome anunciado `RL-XXXX` (XXXX = 2 últimos bytes do MAC). Nome e UUID vão no próprio pacote de anúncio (sem depender da resposta ao scan).
MTU mínimo 131 (pede-se 185).

| Característica | UUID | Propriedades | Conteúdo |
|---|---|---|---|
| Pacote entrada | `6e4c0002-…` | write | um pacote (seção 3) do dispositivo para o nó |
| Pacote saída | `6e4c0003-…` | notify | um pacote do nó para o dispositivo |
| Controle | `6e4c0004-…` | write + notify | comandos e eventos abaixo |

Comandos (dispositivo → nó):

| Código | Nome | Dados |
|---|---|---|
| `0x01` | REGISTRAR | `id(4) n(1) grupos(4·n)`, n ≤ 8 |
| `0x02` | CONFIRMAR | `msg_id(4)` |

Eventos (nó → dispositivo):

| Código | Nome | Dados |
|---|---|---|
| `0x81` | REGISTRADO | `pendentes(1)` — quantas mensagens guardadas vêm a seguir |
| `0x82` | ACEITA | `msg_id(4)` — o nó recebeu a mensagem inteira e vai transmitir |
| `0x83` | ENTREGUE | `msg_id(4)` — chegou o ACK do destinatário |
| `0x8F` | ERRO | `codigo(1) msg_id(4)` — 1 não registrado, 2 pacote inválido, 3 sem espaço |

Regras:
- O dispositivo deve REGISTRAR antes de enviar pacotes.
- `remetente` dos pacotes IDI 0/2/3 tem que ser o ID registrado; ACK/NACK
  vindos do dispositivo são rejeitados.
- A mensagem é enviada como os mesmos pacotes da seção 3 (cabeçalho e
  blocos), um por escrita, **com resposta** (controle de fluxo).

## 7. Conteúdo da mensagem

No dispositivo do usuário, nesta ordem:
1. **Comprimir** com deflate cru; se o resultado não for menor, enviar cru
   (flag Comprimido = 0).
2. **Criptografar** se for nível 1 (ver [criptografia](criptografia.md)); o bit
   Nível do byte de controle fica em 1.
3. **Dividir** em blocos (seção 3).

## 8. Vetores de teste

`test_vectors/vetores.json`, gerado por `tools/gerar_vetores.py` (uma terceira
implementação independente, em Python). Contém pacotes válidos (com os campos
esperados), inválidos (devem ser rejeitados) e um exemplo de deflate cru.
