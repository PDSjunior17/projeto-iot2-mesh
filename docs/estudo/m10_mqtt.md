# MQTT: publicar e assinar mensagens

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Explicar o modelo **publicar/assinar**, o papel do *broker* e a diferença para cliente-servidor e para filas.
2. Codificar à mão o **comprimento restante** (inteiro de tamanho variável) e calcular o tamanho de um pacote CONNECT, PUBLISH e PUBACK.
3. Aplicar as regras de **tópicos** e curingas (`+` e `#`) e decidir se um filtro casa com um tópico.
4. Comparar **QoS 0, 1 e 2**: número de mensagens, garantias (no máximo uma, ao menos uma, exatamente uma) e custo; projetar a deduplicação na aplicação.
5. Usar mensagens **retidas**, **Last Will**, sessões e *keep alive* para resolver problemas reais (último valor conhecido, detecção de queda).
6. Dimensionar o tráfego (bytes por mensagem com TCP e TLS) e a vazão limitada por RTT.

Critério: 70% dos problemas A e B; projeto com publicação e assinatura funcionando contra um *broker* real, incluindo teste de queda.

## Pré-requisitos e diagnóstico

Módulos 3, 9 (e 11, em paralelo).

1. Escreva 321 em binário e em base 128 (dígitos).
2. Qual a diferença entre TCP e UDP?
3. O que é um identificador único e por que serve para deduplicar?
4. Quantos bytes tem a string "redelora/campus/p" em UTF-8?
5. O que acontece se um pacote se perde e não há confirmação?

## Leituras-fonte

- {{ref:mqtt311|seções 2 (formato de pacotes), 3.1 (CONNECT), 3.3 (PUBLISH), 4.7 (tópicos), 4.3 (QoS)}}
- {{ref:mqtt5|diferenças da versão 5: propriedades, códigos de motivo}}
- {{ref:emqx|um *broker* gerenciado na nuvem}}, {{ref:mosquitto|um *broker* local}}

## Derivação guiada

**Premissas:** um broker confiável; TCP entrega em ordem e sem perdas enquanto a conexão existir; relógios não sincronizados; clientes podem cair a qualquer momento. **[modelo]**

### D1. Comprimento restante (inteiro de tamanho variável)

**Passos demonstrados.** Cada pacote MQTT tem: byte de tipo e *flags* (4 bits de tipo, 4 bits de *flags*), o **comprimento restante** (1 a 4 bytes), e o restante. No comprimento, cada byte carrega 7 bits de valor (bits 0 a 6) e o bit 7 indica "tem mais bytes". Valores 0 a 127 usam 1 byte; 128 a 16 383, 2 bytes; 16 384 a 2 097 151, 3 bytes; até 268 435 455, 4 bytes. Exemplo: 321 = 2·128 + 65. Primeiro byte: 65 | 0x80 = 0xC1; segundo: 2 = 0x02; logo `C1 02`.

**Lacunas:**
- (a) Codifique 127, 128, 16 383 e 16 384.
- (b) Escreva o algoritmo de decodificação e o valor máximo de 4 bytes (7·4 = 28 bits).
- (c) Por que um inteiro de tamanho variável economiza bytes em pacotes pequenos? Calcule o ganho médio contra um campo fixo de 4 bytes para pacotes de 150 bytes.

### D2. Anatomia e tamanho dos pacotes

**Passos demonstrados.** Um PUBLISH (nível de QoS 0) tem: fixo (1 byte + comprimento restante), nome do tópico (2 bytes de tamanho + bytes UTF-8) e a carga. Para o tópico `redelora/campus/p` (17 bytes) e carga de 132 bytes: comprimento restante = 2 + 17 + 132 = 151, que usa 2 bytes (`97 01`); tamanho total = 1 + 2 + 151 = **154 bytes**. Com QoS 1, entra um identificador de pacote de 2 bytes: 156 bytes, e o PUBACK tem 4 bytes (1 + 1 + 2).

**Lacunas:**
- (a) Calcule o tamanho de um CONNECT (protocolo "MQTT" nível 4, com usuário e senha e identificador do cliente de 7 caracteres, usuário de 7, senha de 16, *keep alive* de 60 s). Dica: o cabeçalho variável do CONNECT tem 10 bytes.
- (b) Quantos bytes de rede por mensagem de 132 bytes de carga em QoS 0 com TLS (22 bytes de sobrecarga por registro, módulo 11) e TCP/IP (40 bytes de cabeçalhos)? Qual a razão carga/total?
- (c) Compare o gasto de dados de 1 000 mensagens com e sem TLS, QoS 0 e QoS 1.

### D3. Tópicos e curingas

**Passos demonstrados.** Tópicos são cadeias separadas por `/`. Em um **filtro de assinatura**, `+` casa **exatamente um** nível e `#` casa **zero ou mais** níveis e só pode estar no fim. `redelora/+/p` casa `redelora/campus/p`; `redelora/#` casa `redelora/campus/p` e `redelora`; `redelora/+` não casa `redelora/campus/p`.

**Lacunas:**
- (a) Escreva uma função `casa(filtro, tópico)` com a regra acima e teste com 8 casos (inclua `#`, `+/+/p`, `a/+` contra `a`).
- (b) Por que se evita um `#` global em um *broker* compartilhado, e como o controle de acesso (ACL) restringe quem publica e assina?
- (c) Projete um esquema de tópicos para a rede: um tópico por rede e direção (`redelora/<rede>/p`), e justifique por que **não** pôr o identificador do nó no tópico.

### D4. Qualidade de serviço (QoS)

**Passos demonstrados.** QoS 0: **no máximo uma vez**, uma mensagem (PUBLISH), sem confirmação. QoS 1: **pelo menos uma vez**: PUBLISH, depois PUBACK; se o PUBACK não chega, o remetente repete com o *flag* DUP, e o destinatário pode receber **duplicatas**. QoS 2: **exatamente uma vez**: PUBLISH, PUBREC, PUBREL, PUBCOMP (4 mensagens), com estado nos dois lados.

**Lacunas:**
- (a) Desenhe os diagramas de sequência dos três níveis, incluindo a perda de um PUBACK.
- (b) Com janela de uma mensagem em QoS 1 e RTT de 80 ms, qual a vazão máxima? E com 8 mensagens em voo?
- (c) Como a aplicação transforma "pelo menos uma vez" em "efeito de uma vez"? (identificador único + deduplicação) Compare com o QoS 2.
- (d) Para um protocolo em que cada mensagem já tem identificador único e é **idempotente** (processá-la duas vezes não muda o resultado), qual QoS basta e por quê?

### D5. Sessões, retidas e Last Will

**Passos demonstrados.** Um cliente liga com um identificador, um *keep alive* (segundos) e, opcionalmente, **sessão limpa** (sem estado guardado). Se o broker não ouve nada do cliente por 1,5 × *keep alive*, considera a conexão perdida. Uma mensagem **retida** é guardada pelo broker e entregue a novos assinantes do tópico. O **Last Will** é uma mensagem que o broker publica se o cliente cair sem se despedir.

**Lacunas:**
- (a) Para *keep alive* = 60 s, quanto tempo até o broker declarar a queda? Por que 1,5×?
- (b) Use retida + Last Will para publicar o estado "online/offline" de um serviço. Escreva os tópicos, as cargas e a sequência de eventos.
- (c) Como uma mensagem retida resolve o problema de "descobrir o endereço atual de um servidor que muda"? Quais os riscos de segurança (quem pode publicar)?
- (d) Como apagar uma mensagem retida?

### D6. Segurança e custos

**Lacunas:**
- (a) Liste as ameaças de um broker aberto (qualquer um publica ou assina) e as defesas: TLS, usuário e senha, ACL por tópico, um usuário por dispositivo.
- (b) Por que **um usuário por nó** é melhor que uma senha compartilhada ao revogar um dispositivo?
- (c) Em um plano gratuito de nuvem, tipicamente se limita o **tempo de sessões**, a **taxa de mensagens** e o **tráfego**. Como o desenho da conexão (conectar só para publicar, em vez de manter aberta) altera o consumo?

## Perguntas de reflexão

1. Por que desacoplar produtor e consumidor no espaço e no tempo é útil em IoT?
2. Autoexplicação: por que o QoS 1 pode duplicar mensagens e o 0 pode perder?
3. Por que o MQTT roda sobre TCP e como isso complica dispositivos que dormem?
4. O que ocorre com mensagens QoS 1 para um assinante offline em sessão persistente?
5. Autoexplicação: por que a mensagem retida é "o último valor", e não um histórico?
6. Quais os riscos de usar o mesmo identificador de cliente em dois dispositivos?
7. Por que uma ponte entre redes LoRa distantes via MQTT precisa de **deduplicação** e de **TTL**?
8. O que muda do MQTT 3.1.1 para o 5.0 que ajudaria a diagnosticar falhas?

## Exemplo resolvido

**Tarefa:** calcular o consumo de dados por dia de um nó que publica 1 mensagem de 132 bytes de carga a cada 10 s em QoS 0, com TLS, em uma conexão sempre aberta.

1. Mensagens por dia: 86 400/10 = 8 640.
2. Bytes por mensagem: PUBLISH 154 + registro TLS 22 + TCP/IP 40 = 216 bytes.
3. Dados de publicação: 8 640 · 216 = 1 866 240 bytes ≈ **1,87 MB/dia**.
4. *Keep alive* de 60 s: 1 440 PINGREQ + PINGRESP por dia, cada par com 2 + 2 bytes MQTT + 2·22 + 2·40 ≈ 130 bytes → 187 kB/dia.
5. Total ≈ **2,05 MB/dia** ≈ 61 MB/mês.

**Comentário.** A sobrecarga (62 bytes) é de 29% do total; a carga de 132 bytes é 61%. Publicar em lote ou usar uma ponte que agrupa mensagens reduz a sobrecarga.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Codifique em comprimento restante: 300, 16 383, 16 384, 2 097 152. Decodifique `FF FF 7F`.
- **A2** [GUIADO] Para os filtros `a/+/c`, `a/#`, `+/b`, `#`, `a/b/c/d` e os tópicos `a/b/c`, `a`, `a/b`, `x/b`, diga quais casam.
- **A3** [GUIADO] Calcule o tamanho de um PUBLISH QoS 1 com tópico de 20 bytes e carga de 128 bytes, e o PUBACK correspondente.
- **A4** [GUIADO] **Intercalado (módulo 3):** escreva a função de codificação do comprimento restante em C++ (sem alocação) e a de decodificação, e liste os testes de borda.

**Nível B (difícil)**

- **B1** [EXPLORADOR] **Intercalado (módulo 9):** um pacote de rede já vem cifrado e autenticado (módulo 9). Para a ponte MQTT, é necessário TLS? Argumente com ameaças: o que o TLS acrescenta (autenticação do *broker*, sigilo do tráfego entre nó e broker, meta-dados) e o que não acrescenta.
- **B2** [EXPLORADOR] Projete a ponte entre dois grupos de nós LoRa isolados pelo MQTT: tópicos, carga, QoS, *Last Will*, tratamento de duplicatas (pacotes que voltam pelo rádio e pela internet), TTL e o que fazer quando o Wi-Fi cai.
- **B3** [SEM CONSULTA] Calcule a vazão máxima de publicações QoS 1 com janela 1 e RTT = 120 ms; com janela 16.

**Nível C (desafio)**

- **C1** Projete a **descoberta de endereço por mensagem retida** (assunto do projeto): tópico, carga em JSON, ACL (quem publica, quem lê), Last Will, o que o cliente faz quando recebe um endereço novo, e as ameaças (publicação maliciosa). Estime o tráfego para 20 aplicativos que conectam 5 vezes ao dia.
- **C2** **Intercalado (módulo 6):** o nó recebe 50 mensagens/s do broker e o rádio transmite 3,25 pacotes/s. Dimensione a fila, a política de descarte e o QoS adequado.

## Simulador (especificação)

**Pergunta:** como QoS, perda de rede e duplicatas interagem?

**Modelo.** Um broker em memória com tópicos, curingas, retidas, sessões e Last Will; clientes que publicam e assinam; um canal com perda p e atraso com distribuição configurável, que descarta ou duplica pacotes TCP lógicos (simule a queda da conexão).

**Hipóteses:** broker sem limite de memória; relógio virtual; sem TLS.

**Parâmetros:** p de 0 a 0,5; RTT; janela; QoS; duração.

**Saídas:** mensagens entregues, duplicadas e perdidas por QoS; vazão; latência.

**Testes de validação obrigatórios:**
1. Com p = 0, as três QoS entregam 100% sem duplicata.
2. QoS 0 nunca duplica e perde ≈ p do tráfego.
3. QoS 1 nunca perde (enquanto houver conexão) e pode duplicar.
4. QoS 2 não duplica e nunca perde.
5. O Last Will é publicado após 1,5 × *keep alive* sem tráfego.
6. A função de casamento de tópicos passa nos casos do exercício A2.

**Experimentos:** preveja a taxa de duplicatas de QoS 1 com p = 0,2; simule.

**Limitações:** não modela fragmentação TCP, congestionamento nem políticas reais de cada broker.

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** montar uma ponte entre dois programas (nós virtuais) por um broker real com TLS, usuários separados e ACL, e uma "descoberta de endereço" por mensagem retida.

**Restrições:** um broker gerenciado (conta gratuita) ou local (Docker); TLS ligado; um usuário por programa; nenhuma senha em repositório; sem copiar projetos prontos.

**Critérios de aceitação:**
1. Cada mensagem enviada por A chega a B íntegra (hash igual) em < 2 s, e nenhuma repetida é entregue ao nível da aplicação (deduplicação por identificador).
2. Derrubar a conexão de A (matar o processo) publica o Last Will em ≤ 1,5 × *keep alive*.
3. Um novo assinante recebe o endereço retido imediatamente.
4. Um usuário sem permissão **não** consegue publicar no tópico do endereço (teste negativo).
5. Medição do tráfego real por mensagem é compatível com a conta do D2 (erro ≤ 10%).

**Marcos:** M1 pub/sub básico; M2 TLS e usuários; M3 deduplicação; M4 retida e Last Will; M5 ACL e teste negativo.

**Limite de tempo por bloqueio:** 45 minutos; depois use a escada.

**Escada de dicas:** (1) use as ferramentas de linha de comando do broker para ver o tráfego; (2) o broker mostra clientes e sessões no painel; (3) o certificado da autoridade precisa estar disponível ao cliente (módulo 11).

**Riscos e segurança:** não publicar dados sensíveis; senhas fora do código; revogar e trocar credenciais de teste.

**Debrief:** que garantia você teve que implementar por fora do MQTT? Onde a latência surpreendeu?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:rfc7252|CoAP}} | protocolo de requisição e resposta em UDP, pensado para dispositivos restritos | custo de bytes e de estado menor; observação de recursos no lugar de publicar/assinar | [EXPLORADOR] calcule o tamanho de uma mensagem CoAP equivalente ao PUBLISH do D2 |
| {{ref:nats|NATS}} | *broker* de mensagens com sujeitos hierárquicos e muito baixa latência | outro desenho de publicar/assinar, com e sem persistência | [EXPLORADOR] reescreva os tópicos do D3 como sujeitos NATS |
| HTTP com *polling* ou WebSocket | o cliente pergunta, ou mantém um canal bidirecional | quando perguntar basta e o custo do cabeçalho HTTP | [SEM CONSULTA] estime o tráfego diário do exemplo resolvido com HTTP |
| Fila de mensagens (AMQP e similares) | filas duráveis com confirmações e roteamento | garantias de entrega fortes, em ambientes com mais recursos | [EXPLORADOR] liste o que você ganha e o que paga por isso |

Os detalhes de CoAP, NATS e AMQP devem ser conferidos nas especificações oficiais antes de afirmar.

## Verificação sem consulta

**Quiz:**

1. Codifique 321 como comprimento restante.
2. O que significam `+` e `#`?
3. Garantias de QoS 0, 1 e 2.
4. Como o broker detecta a queda de um cliente?
5. O que é uma mensagem retida e uma Last Will?
6. Por que um usuário por dispositivo?
7. Quantos bytes tem o PUBLISH do D2?
8. Como a aplicação garante efeito único com QoS 1?

**Tarefa de reconstrução:** sem consultar, escreva o diagrama de sequência de QoS 1 com perda do PUBACK e explique o efeito na aplicação com e sem deduplicação.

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
    A1: base 128 com bit de continuação. A3: some os campos do PUBLISH. B3: vazão = janela / RTT. C1: o retido é o "último valor conhecido".

!!! dica2 "Nível 2: estratégia"
    A2: processe nível a nível. B2: o identificador único e o TTL já existem no seu pacote de rede. C1: pense em quem pode publicar e quem pode ler.

!!! dica3 "Nível 3: primeiro passo"
    A1: 300 = 2·128 + 44 → `AC 02`. B3: 1/0,12 = 8,3 msg/s.

## Referências

- {{ref:mqtt311}}
- {{ref:mqtt5}}
- {{ref:emqx}}
- {{ref:mosquitto}}
- {{ref:rfc7252}}
- {{ref:nats}}
