# Gabarito do módulo 10: MQTT

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) 127 → `7F`; 128 → `80 01`; 16 383 → `FF 7F`; 16 384 → `80 80 01`.
(b) Decodificação: `valor = 0; mult = 1; repita: b = próximo byte; valor += (b & 0x7F) * mult; mult *= 128; até (b & 0x80) == 0`; no máximo 4 bytes (o quinto é erro). Máximo = 2²⁸ − 1 = **268 435 455**.
(c) Para 150 bytes o campo variável usa 2 bytes contra 4 fixos: economiza 2 bytes por pacote (≈ 1,3% de 150). Para pacotes muito pequenos (≤ 127), economiza 3 bytes.

**D2.**
(a) Variável (10) + id do cliente (2 + 7) + usuário (2 + 7) + senha (2 + 16) = 46. Comprimento restante 46 (1 byte). Total = 1 + 1 + 46 = **48 bytes**.
(b) 154 + 22 + 40 = **216 bytes**; carga/total = 132/216 = **61%**.
(c) Por 1 000 mensagens: sem TLS, QoS 0: (154 + 40)·1 000 = 194 kB; com TLS, QoS 0: 216 kB; sem TLS, QoS 1: (156 + 40) + (4 + 40) = 240 kB; com TLS, QoS 1: (156 + 22 + 40) + (4 + 22 + 40) = **284 kB**. (Os ACK do TCP não estão contados.)

**D3.**
(a) Algoritmo: dividir filtro e tópico por `/`; percorrer níveis: se o nível do filtro é `#`, aceita; se o tópico acabou, rejeita; se o nível do filtro não é `+` e é diferente do tópico, rejeita; no fim, os comprimentos devem ser iguais. Casos: `a/+` × `a` → não; `a/#` × `a` → sim (o `#` casa zero níveis).
(b) Um `#` global entrega todas as mensagens de todos e consome banda; a ACL limita por usuário os tópicos de publicação e de assinatura.
(c) O identificador do nó vai **na carga** (ou no tópico só se a ACL precisar separar nós). Pôr um tópico por nó multiplica assinaturas e permissões; um tópico por rede e direção mantém a ponte simples, e o pacote já carrega a origem.

**D4.**
(a) QoS 0: PUBLISH. QoS 1: PUBLISH → PUBACK; se o PUBACK se perde, o remetente reenvia com DUP e o destinatário processa de novo. QoS 2: PUBLISH → PUBREC → PUBREL → PUBCOMP.
(b) Janela 1: 1/0,08 = **12,5 msg/s**; 8 em voo: **100 msg/s**.
(c) Atribua um identificador único a cada mensagem e guarde os identificados recentemente; descarte repetidos. É mais barato que o QoS 2 (2 mensagens contra 4 e menos estado) e funciona também entre brokers.
(d) QoS 1 basta (ou até 0 com reenvio na aplicação): reprocessar não muda o resultado, então a duplicata é inofensiva.

**D5.**
(a) 1,5 × 60 = **90 s**. A margem de 0,5 absorve atrasos de rede sem declarar a queda cedo demais.
(b) Tópico retido `servico/estado`. Ao conectar: publica `online` retido. Last Will: `offline` retido no mesmo tópico. Queda: o broker publica `offline`; ao religar: `online`.
(c) O endereço é publicado com *retain*: qualquer assinante novo o recebe de imediato, mesmo que o publicador esteja fora. Risco: quem puder publicar no tópico pode redirecionar os clientes; use ACL com apenas o anunciador autorizado a publicar.
(d) Publicar uma mensagem de carga vazia, com *retain*, no mesmo tópico.

**D6.**
(a) Ameaças: leitura, injeção e negação de serviço; defesas: TLS (autentica o broker e protege o enlace), usuário e senha, ACL por tópico, e um usuário por dispositivo.
(b) Revoga-se um dispositivo sem trocar a senha de todos.
(c) Conectar só para publicar reduz minutos de sessão, mas cada conexão paga o *handshake* de TLS (CPU, energia e ≈ 2 RTT). Para poucas mensagens por hora, compensa; para fluxo contínuo, não.

## Reflexão (referência)

1. Quem publica não precisa conhecer quem consome nem estar online ao mesmo tempo que ele.
2. Sem confirmação (QoS 0) uma mensagem pode se perder; com confirmação por mensagem (QoS 1) a perda do PUBACK causa reenvio e duplicata.
3. TCP exige conexão mantida; um nó que dorme perde a conexão e precisa reconectar com *handshake*.
4. O broker guarda as mensagens da sessão e as entrega quando o assinante voltar (com limites de memória).
5. É um valor de estado único por tópico: a mais recente substitui a anterior.
6. O broker derruba a conexão antiga quando a nova entra: os dois dispositivos se expulsam em loop.
7. A mesma mensagem pode chegar por dois caminhos (rádio e internet): sem deduplicação e TTL, circula indefinidamente.
8. MQTT 5 traz códigos de motivo e propriedades (como motivo da desconexão), que facilitam o diagnóstico.

## Problemas

**A1.** 300 → `AC 02`; 16 383 → `FF 7F`; 16 384 → `80 80 01`; 2 097 152 → `80 80 80 01`. `FF FF 7F` = 127 + 127·128 + 127·16 384 = **2 097 151**.

**A2.** `a/+/c`: casa `a/b/c`. `a/#`: casa `a/b/c`, `a`, `a/b`. `+/b`: casa `a/b` e `x/b`. `#`: casa todos. `a/b/c/d`: nenhum dos quatro tópicos.

**A3.** Comprimento restante = 2 + 20 + 2 + 128 = 152 (2 bytes). Total = 1 + 2 + 152 = **155 bytes**; PUBACK: **4 bytes**.

**A4.** Testes de borda: 0, 127, 128, 16 383, 16 384, 2 097 151, 2 097 152, 268 435 455; rejeitar 268 435 456; rejeitar um quarto byte com bit de continuação; entrada truncada; ida e volta aleatória.

**B1.** O pacote cifrado protege o conteúdo, mas o cabeçalho (ids, TTL) fica visível e a conexão ao broker poderia ser desviada para um servidor falso. O TLS acrescenta **autenticação do broker** (evita um intermediário se passar por ele), **confidencialidade dos metadados** do trecho nó–broker e proteção do usuário e senha. Não substitui a cifra ponta a ponta (o broker lê tudo que está em claro depois do TLS).

**B2.** Resposta aberta: tópico por rede e direção (`p` para pacotes); carga = identificador do nó (4 bytes) + pacote; QoS 0 ou 1 (reenvio e deduplicação por identificador); Last Will `offline` por nó; deduplicação por identificador de mensagem e TTL descartam o que volta; sem Wi-Fi, continuam operando só por rádio e guardam os pacotes.

**B3.** Janela 1: 1/0,12 = **8,3 msg/s**; janela 16: **133 msg/s**.

**C1.** Tópico `redelora/<rede>/arquivos` retido; carga `{"url":"…","v":1}`; ACL: o anunciador publica, os aplicativos só assinam; Last Will com carga vazia ou `url` vazia; o cliente, ao receber, testa `/saude` antes de usar e guarda o último endereço. Ameaça: um publicador malicioso redireciona o envio (e o token); defesa: ACL e, se necessário, assinatura da mensagem. Tráfego: ≈ 5 a 6 kB por conexão (inclui o *handshake* TLS) × 100 conexões/dia ≈ **600 kB/dia**.

**C2.** A entrada (50/s) excede a saída (3,25/s): a fila estoura em segundos. Política: limitar a taxa na origem, usar QoS 0 e descartar o mais antigo para dados de leitura, ou QoS 1 com janela pequena (apenas o que o rádio absorve) para dados que não podem sumir.

## Quiz

1. `C1 02`.
2. `+` casa um nível; `#` casa zero ou mais níveis e fica no fim.
3. 0: no máximo uma; 1: ao menos uma; 2: exatamente uma.
4. Pelo *keep alive*: 1,5× sem tráfego.
5. Retida: o broker guarda o último valor do tópico; Last Will: publicada se o cliente cair.
6. Revogação e isolamento individuais.
7. 154 bytes.
8. Identificador único na mensagem e deduplicação.

**Reconstrução.** Cliente: PUBLISH(id=7) → broker; broker: PUBACK(7) se perde; cliente reenvia PUBLISH(id=7, DUP); o assinante recebe duas cópias: sem deduplicação processa duas vezes; com deduplicação por identificador, só uma.
