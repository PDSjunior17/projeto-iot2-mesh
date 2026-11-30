# A rede em malha e o protocolo

Este é o capítulo central. Ele descreve como os nós se comportam e o que cada pacote carrega. A fonte de verdade é `docs/especificacao_protocolo.md`; as três implementações (firmware do nó, biblioteca Arduino e biblioteca Dart) seguem o mesmo contrato e são testadas com os mesmos vetores.

## Ideias de redes em malha

Uma **rede em malha** (*mesh*) liga vários nós entre si; cada nó pode repassar o que ouve. Há duas famílias de estratégia:

- **Roteamento por tabelas:** cada nó aprende o caminho até cada destino e manda só pelo caminho certo. Gasta menos rádio, mas exige manter tabelas, que envelhecem quando os nós se movem.
- **Flooding** (inundação): cada nó repassa tudo que recebe, uma vez. É simples e funciona sem saber onde estão os outros, ao custo de repetir pacotes.

O projeto usa **flooding com TTL e deduplicação**: o **TTL** (*time to live*) conta saltos (padrão 7) e cai de 1 a cada repasse; a **deduplicação** descarta o que já foi visto, pelo `msg_id`.

E é **store-and-forward**: o nó **guarda** a mensagem e a repassa quando puder, em vez de descartá-la se o destinatário não estiver por perto. Daí vem o termo "assíncrono".

{{fig:flooding|Flooding: cada nó repassa uma vez com TTL menor; copias repetidas são descartadas}}

## Identificadores

| Identificador | Tamanho | Origem |
|---|---|---|
| ID de usuário | 4 bytes (≠ 0) | no nível 1, os 4 primeiros bytes do hash da chave pública; no nível 0, escolhido pela aplicação |
| ID de grupo | 4 bytes | combinado entre os membros (público) ou derivado do nome e senha (privado) |
| ID de mensagem (`msg_id`) | 4 bytes (≠ 0) | sorteado pelo dispositivo; identifica a mensagem na rede inteira |
| ID do nó | 4 bytes | os 4 últimos bytes do endereço MAC da placa |

Quatro bytes dão cerca de 4,3 bilhões de valores; com o paradoxo do aniversário, colisões de `msg_id` só começam a ser prováveis por volta de dezenas de milhares de mensagens simultâneas (a documentação cita ~77 mil), muito acima da capacidade da tabela (96).

## O byte de controle

O primeiro byte de todo pacote:

| Bits | Campo | Significado |
|---|---|---|
| 7–5 | **IDI** | tipo do pacote (0 a 7) |
| 4 | Nível | 0 = sem criptografia, 1 = criptografado |
| 3 | Grupo | o destino é um ID de grupo |
| 2 | Comprimido | o conteúdo está em deflate cru |
| 1–0 | | reservados (enviar 0) |

Todos os oito valores de IDI **estão em uso**. Um tipo novo de pacote exigiria reaproveitar os 2 bits reservados ou criar uma versão 2 do protocolo (capítulo 17).

## Os pacotes

Todos começam com os campos comuns `ctrl(1) ttl(1) msg_id(4)`.

| IDI | Tipo | Campos depois dos comuns | Tamanho |
|---|---|---|---|
| 0 | Mensagem | `destino(4) remetente(4) dados(0..114)` | 14–128 |
| 1 | Bloco | `n_bloco(1) dados(1..121)` | 8–128 |
| 2 | Cabeçalho | `destino(4) remetente(4) n_blocos(1..255)` | 15 |
| 3 | IPFS (arquivo) | `destino(4) remetente(4) referência(1..114)` | 15–128 |
| 4 | ACK | (nenhum) | 6 |
| 5 | NACK | `bitmap(32)` | 38 |
| 6 | Presença | (nenhum; `msg_id` carrega o ID do nó) | 6 |
| 7 | Resumo | `parte(1) n_pendentes(1) ids(4·n)`, n ≤ 30 | 8–128 |

Inteiros de vários bytes são **little-endian** (o byte menos significativo primeiro).

{{fig:pacotes|Os pacotes da rede; o último campo de cada um é de tamanho variável}}

### Mensagens curtas e longas

- Até **114 bytes** (depois de comprimida e cifrada) cabem num pacote IDI 0.
- Acima disso a mensagem vai em um **cabeçalho** (IDI 2) seguido de **blocos** (IDI 1) de até 121 bytes, numerados de 0 a n−1. O máximo é 255 × 121 = **30 855 bytes**. Acima disso, usa-se o IPFS (capítulo 12).
- O cabeçalho e os blocos compartilham o `msg_id`. Eles podem chegar fora de ordem, repetidos ou os blocos antes do cabeçalho; o nó junta o que chegar (capítulo 7).

### ACK, NACK, presença e resumo

- **ACK (IDI 4):** o destinatário confirmou. Mensagens de **grupo não têm ACK** (vários destinatários; um ACK pararia a entrega aos outros).
- **NACK (IDI 5):** pede blocos que faltam. O **bitmap** tem 256 bits; o bit *i* (byte *i/8*, bit *i mod 8*, do menos significativo) vale 1 quando o bloco *i* falta. O **bit 255** significa "falta o cabeçalho" (não existe bloco 255). TTL 1: só vizinhos diretos.
- **Presença (IDI 6):** anúncio periódico "estou aqui", TTL 1, nunca é repassado.
- **Resumo (IDI 7):** lista de IDs de mensagens que o nó tem, em partes de até 30 IDs; os primeiros `n_pendentes` IDs são de pendentes, os demais de registros de entregues.

## A tabela de mensagens do nó

Cada nó mantém uma **tabela** em RAM (e no cartão SD, se houver). Cada entrada guarda o `msg_id`, o estado, os blocos, os tempos e quantos reenvios já foram feitos. Os estados:

| Estado | Significado |
|---|---|
| **Incompleta** | faltam blocos (ainda sem a mensagem inteira) |
| **Pendente** | mensagem completa guardada, ainda sem ACK; é reenviada |
| **Entregue** | o ACK chegou; apaga o conteúdo e guarda só o **registro** (para reconhecer cópias atrasadas) |

Limites: 96 mensagens (inclui os registros) e 48 kB de conteúdo, por padrão. Quando falta espaço, saem primeiro os registros de entregues e depois as mensagens mais antigas; o remetente, se estiver conectado, recebe o **erro 3** (sem espaço). Uma mensagem maior que toda a memória é recusada na hora.

## Regras ao receber uma mensagem

1. **Já conhecida?** Ignora. Se já está **entregue**, responde com ACK (no máximo 1 por minuto) para o outro nó parar de reenviar. Se está **pendente**, adia o próprio reenvio (outro já reenviou).
2. **Em blocos:** guarda os blocos (podem chegar antes do cabeçalho) até completar.
3. **Completa:** se o destinatário está conectado **neste** nó, entrega por BLE e **não repassa**; senão, guarda e repassa a mensagem inteira com TTL − 1, depois de um atraso aleatório.
4. **Grupo:** entrega aos membros conectados (menos o remetente) e **sempre repassa**.

## Blocos perdidos: o NACK

O CRC do LoRa descarta pacotes corrompidos e não pede de novo. O NACK cobre isso: uma mensagem incompleta que fica **5 s** sem blocos novos dispara um NACK com o bitmap do que falta (até 3 tentativas). Qualquer vizinho que tenha os blocos **responde** depois de um atraso aleatório de até 1,5 s, e **cancela** a resposta se ouvir outro vizinho mandando o mesmo bloco (supressão de respostas duplicadas). Passadas as tentativas, a recuperação fica a cargo do reenvio periódico.

## Presença e sincronização

Sem presença, dois nós que se afastam e se reaproximam só voltariam a trocar o que ficou guardado no próximo reenvio periódico, até 2 h depois. Com ela:

- Cada nó anuncia **presença** a cada 20 s (±20 %).
- Um **vizinho novo**, ou que ficou mais de 60 s sem ser ouvido, dispara a **sincronização**.

Em vez de reenviar tudo, os nós trocam a **lista do que têm** (o **resumo**) e cada um manda só o que falta ao outro:

1. quem recebe o resumo marca como **entregue** o que tem pendente e o vizinho lista como entregue (o resumo vale como ACK);
2. **reenvia em 1 a 8 s** as pendentes que o vizinho não listou;
3. responde com o próprio resumo, se não mandou um nos últimos 10 s.

Com a rede parada, a troca de resumos se repete a cada 30 min. **Plano B:** se nenhum resumo chegar em 20 s depois de um vizinho novo (pacote perdido ou nó de versão antiga), o nó reenvia todas as pendentes.

## O eco: repetição rápida na origem

Depois de transmitir uma mensagem vinda de um dispositivo seu, o nó de origem espera **12 s** para ouvir um vizinho repassá-la (ou o ACK). Sem eco, e havendo vizinhos ativos, repete (até 2 vezes). Isso cobre a perda no primeiro salto, que antes só era corrigida no reenvio de 2 min. Nós de repasse não fazem isso, para não triplicar o tráfego.

## Reenvio periódico e expiração

Uma mensagem pendente é reenviada (com TTL cheio) a 2 min, 10 min, 30 min e, depois, a cada 2 h, com variação de ±20 % para que os nós não reenviem sincronizados. Se ouvir um vizinho reenviando a mesma, o nó **adia** o seu. Uma pendente **expira em 72 h**; o registro de entregue dura **7 dias** (mais que 72 h, para uma cópia atrasada de uma mensagem já entregue não "ressuscitar").

O relógio do ESP32 (`millis()`) volta a zero ao reiniciar e dá a volta em 49,7 dias. O firmware guarda a **idade** da mensagem, não a data, e o simulador testa a virada do contador.

## A fila de transmissão

Como o rádio é half-duplex, o nó tem **uma fila** de pacotes a transmitir. Pacotes de **controle** (ACK, NACK, presença, resumo) passam à frente dos dados, sem passar uns dos outros: são curtos e perdem o valor se esperarem atrás de dezenas de mensagens.

## Tempos, em resumo

| Regra | Valor |
|---|---|
| Atraso aleatório antes de transmitir | 100–1 200 ms |
| Pausa entre mensagens diferentes | 2–3,5 s |
| Silêncio depois de ouvir um pacote | 500 ms + sorteio de até 600 ms |
| Antes de transmitir | RSSI < −100 dBm **e** CAD livre (até 8 tentativas) |
| NACK | 5 s sem blocos novos; até 3 pedidos; resposta em até 1,5 s |
| Presença | 20 s ±20 %; vizinho perdido após 60 s |
| Resumo | no vizinho novo (1–4 s) e a cada 30 min; plano B em 20 s |
| Eco | 12 s; até 2 repetições |
| Reenvios | 2, 10, 30 min, depois a cada 2 h (±20 %) |
| Expiração | pendente 72 h; entregue 7 dias |

Todos esses valores são configuráveis no `config.ini` (capítulo 8) e têm padrão no código.

## Um exemplo no log

Dois nós, mensagem curta de A para B. As linhas seguem o formato do log do nó (capítulo 8), montadas a partir de execuções reais e anotadas; os valores de sinal são ilustrativos:

```
[nó A] BLE conectou (1)
[nó A] REG A1 g0 pend 0           usuário A1 registrou, sem mensagens guardadas
[nó A] BLE> MSG 447B              recebeu o pacote do celular
[nó A] OK 447B A1>B2 38B          mensagem completa
[nó A] TX MSG 447B t7 161ms       transmitiu (TTL 7, 161 ms no ar)
[nó B] RX MSG 447B t7 -41dB       B ouviu
[nó B] OK 447B A1>B2 38B          B guardou
[nó B] BLE conectou (1)           o usuário B2 chega
[nó B] REG B2 g0 pend 1           registro: 1 mensagem guardada para ele
[nó B] BLE< 447B para B2          entregou por BLE
[nó B] ENTREGUE 447B              B2 confirmou
[nó B] TX ACK 447B t7 16ms        espalha o ACK
[nó A] RX ACK 447B t7 -40dB       o ACK volta
[nó A] ENTREGUE 447B              A avisa o remetente (✓✓)
```

{{fig:sequencia|A mesma troca, na ordem em que acontece}}

## Por que o protocolo é assim

- **Simplicidade e robustez:** flooding não precisa de tabelas de rota e tolera nós que somem.
- **Pouco ar:** pacotes pequenos, supressão de duplicatas, resumo em vez de reenviar tudo.
- **Honestidade com o rádio:** como ele perde pacotes e colide, cada regra de tempo tem um motivo achado em teste (capítulo 10).
- **Um contrato só:** C++ e Dart dão os mesmos bytes para os mesmos vetores.

## Limites conhecidos

- **Escala:** o flooding repete cada mensagem em cada nó; serve para redes pequenas e médias, não para milhares de nós.
- **Sem roteamento:** o alcance é de 7 saltos.
- **Nível 0 forja-se:** sem criptografia, qualquer um pode escrever com o ID de outro (capítulo 6).
- **Metadados visíveis:** quem escuta o rádio vê remetente, destino e tamanho.
- **O IDI está cheio** (8 de 8 valores).

!!! exercicio "Exercício 4.1"
    Uma mensagem de 3 000 bytes (já comprimida e cifrada) vira quantos blocos de 121 bytes? Quantos pacotes IDI no total? Estime o tempo de ar só dos blocos em SF10/500 kHz (use 308 ms por bloco de 128 bytes como limite superior).

!!! exercicio "Exercício 4.2"
    O nó B recebeu o cabeçalho e os blocos 0, 1 e 3 de uma mensagem de 5 blocos. Monte o bitmap do NACK (descreva quais bits valem 1). E se o cabeçalho também tivesse se perdido?

!!! exercicio "Exercício 4.3"
    Dois nós ficaram 3 horas afastados e voltaram. Descreva, em ordem, o que acontece entre eles nos primeiros 30 segundos, e diga o que aconteceria sem a presença e o resumo.

!!! exercicio "Exercício 4.4"
    Por que um nó que recebe uma mensagem cujo destinatário está conectado nele mesmo **não** a repassa, mas uma mensagem de grupo **sempre** é repassada?
