# Projeto integrador: refazer e expandir a rede de ponta a ponta

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Desenhar a **arquitetura completa**: aplicativo ↔ BLE ↔ nó ↔ LoRa ↔ nó ↔ MQTT ↔ receptor ↔ Firestore ↔ painel, mais o servidor de arquivos.
2. Fazer os **orçamentos** do sistema: latência, capacidade de canal, energia, bytes por mensagem e custo de nuvem.
3. Fazer uma **análise de falhas**: para cada componente, o que acontece se cair, e como o sistema se comporta e se recupera.
4. Implementar um **conjunto mínimo** que funciona de ponta a ponta com duas placas, e testá-lo.
5. Planejar e implementar uma **expansão** à sua escolha (nova estação com sensores, sono profundo, blocos do painel, atualização remota).

Critério: os critérios de aceitação do projeto abaixo e uma apresentação técnica de 15 minutos em que você explica cada decisão com os números dos módulos 1 a 17.

## Pré-requisitos e diagnóstico

Todos os módulos anteriores (ou o diagnóstico de cada um acertado por inteiro).

1. Calcule o tempo no ar de 128 bytes em SF10/BW500.
2. Qual o MTU mínimo para um quadro de 128 bytes por BLE?
3. Quantos bytes tem a sobrecarga de uma mensagem selada?
4. Por que o servidor de arquivos nunca vê o conteúdo?
5. Por que o receptor só confirma após gravar no banco?

Se errar alguma, revise o módulo indicado (7, 8, 9, 14, 10 e 16).

## Leituras-fonte

Documentação oficial de cada tecnologia (as referências dos módulos 1 a 17) e o apêndice F (catálogo de projetos semelhantes).

## Derivação guiada

**Premissas:** o sistema usa os desenhos e números dos módulos anteriores; onde faltar um valor, você mede. **[modelo]**

### D1. Orçamento de latência

**Passos demonstrados.** Uma mensagem curta de um celular A a um celular B que está a 2 saltos de LoRa:

```text
t_total = t_BLE(A→nóA) + Σ_saltos ( t_ar + t_atraso_aleatório + t_proc ) + t_BLE(nóB→B)
```

Com t_ar = 308 ms (128 bytes, SF10, BW 500 kHz), atraso aleatório médio de 0,6 s por salto (janela de 0 a 1,2 s) e processamento desprezível, dois saltos somam 2·(0,308 + 0,6) = 1,8 s, mais BLE (≈ 20 ms cada).

**Lacunas:**
- (a) Calcule a latência típica e a de pior caso (atraso máximo de 1,2 s) para 1, 2 e 3 saltos.
- (b) Inclua o caminho pela internet (nó → MQTT → nó): RTT de 80 ms e TLS já aberto. Quanto vale o ganho contra 3 saltos de rádio?
- (c) Calcule o tempo de uma mensagem longa de 2 930 bytes: quantos pacotes, quanto tempo de ar, e o efeito do atraso entre pacotes.

### D2. Orçamento de capacidade

**Lacunas:**
- (a) Para N nós, cada um enviando 1 pacote de 128 bytes a cada T segundos e cada pacote repetido r vezes (inundação), calcule a carga G e a probabilidade de sucesso e^(−2G).
- (b) Encontre N máximo para G = 0,1 com T = 300 s e r = 3.
- (c) Como a supressão de repetições (módulo 7) muda r? Quanto vale a capacidade se r cair de 3 para 1,5?

### D3. Orçamento de energia

**Lacunas:**
- (a) Um nó fixo com 2 000 mAh, em recepção contínua a 15 mA: autonomia.
- (b) Uma estação com sensores, que acorda a cada 10 minutos por 5 s a 80 mA e dorme a 0,15 mA (placa inteira): corrente média e autonomia com eficiência de 85%.
- (c) Que mudanças aumentam mais a autonomia da estação? (reduzir o tempo ativo, a frequência de envio, a potência de transmissão, desligar a tela)

### D4. Bytes e custo de nuvem

**Lacunas:**
- (a) Bytes por mensagem na rede MQTT com TLS (módulo 10) e o consumo diário de uma ponte com 5 mensagens por minuto.
- (b) Gravações por dia no Firestore com 7 estações a 1 leitura por minuto, com e sem agrupamento (módulo 16).
- (c) Tempo e banda do envio de um arquivo de 50 MB pelo túnel (módulo 13) e o espaço no servidor com retenção de 30 dias para 20 envios por dia.

### D5. Análise de falhas

**Passos demonstrados.** Para cada componente, tabela com **falha**, **efeito**, **detecção** e **recuperação**. Exemplo: "celular perde a conexão BLE no meio de um quadro" → mensagem incompleta → o nó detecta pela falta de blocos e descarta; o aplicativo reconecta e reenvia pelo identificador (idempotente).

**Lacunas:**
- (a) Preencha a tabela para: queda do Wi-Fi do nó de internet; broker MQTT fora do ar; túnel reiniciado (endereço novo); certificado do servidor trocado; relógio do nó errado; cota do Firestore esgotada; cartão SD corrompido; bateria fraca; duplicatas pela rede e pela internet.
- (b) Identifique o **ponto único de falha** do sistema e proponha uma redundância barata.
- (c) Quais falhas o seu protocolo garante recuperar sem perder mensagem? Quais perdem?

## Perguntas de reflexão

1. Qual módulo você teve mais dificuldade de conectar aos demais? Por quê?
2. Que decisão de projeto deste sistema você mudaria sabendo o que sabe agora?
3. Onde está o **gargalo** de cada recurso (tempo de ar, energia, bytes, cota)?
4. O que acontece com o sistema se o número de nós dobrar? E se o tamanho médio da mensagem dobrar?
5. Que parte do sistema não pode ser testada sem hardware e como você reduziu o risco dela?
6. Como você provaria a um colega que a criptografia está correta e não só "parece funcionar"?
7. O que você ensinaria a um novo membro da equipe em uma hora, para ele mexer com segurança?
8. Que informações pessoais ou sensíveis o sistema guarda e quem as vê?

## Exemplo resolvido

**Tarefa:** orçar a latência e o canal de uma rede de 3 nós em linha (A — B — C), com A e C fora do alcance um do outro.

1. Mensagem A → C: dois saltos. Tempo: BLE (20 ms) + (308 ms + atraso médio 600 ms) × 2 + BLE (20 ms) ≈ **1,86 s**; no pior caso (atrasos de 1,2 s): 3,06 s.
2. Confirmação de entrega de C a A: outro pacote de ≈ 40 bytes, tempo de ar menor (≈ 120 ms), dois saltos: ≈ 1,5 s. Latência até o remetente saber: ≈ 3,4 s.
3. Capacidade: cada nó envia 1 pacote por 5 minutos; B repete tudo (2 pacotes extras por mensagem ao longo do ciclo). Carga G ≈ 3 · 0,308/300 · 3 ≈ 0,009: canal praticamente livre.

**Comentário.** Para esse tamanho de rede, o limite não é o canal, mas a latência por salto e a energia. Medir na bancada confirma ou corrige as contas.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Faça o D1 (a) e (b) com números.
- **A2** [GUIADO] Faça o D3 (a) e (b).
- **A3** [GUIADO] Preencha 4 linhas da tabela de falhas do D5 (a).
- **A4** [GUIADO] **Intercalado (módulos 1 e 5):** descreva a estrutura do repositório (pastas, ambientes, testes, `.gitignore`) do seu projeto integrador.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Implemente um simulador de eventos da rede (nós, rádio com colisão, atraso aleatório, TTL, deduplicação) e compare a latência e a entrega com as contas do D1 e D2.
- **B2** [EXPLORADOR] Escreva o plano de testes do sistema (unidade, integração, bancada, falhas) com os critérios de aceitação de cada um.
- **B3** [SEM CONSULTA] Explique, em uma página, o caminho de uma mensagem do celular A ao celular B com todos os formatos e protocolos envolvidos.

**Nível C (desafio)**

- **C1** Projete e implemente uma **expansão** à sua escolha: (i) estação com sensores e sono profundo; (ii) painel com blocos configuráveis; (iii) descoberta de endereço do servidor por mensagem retida; (iv) atualização remota do firmware; (v) outra de sua autoria. Escreva a especificação, os critérios de aceitação e a análise de risco.
- **C2** Escreva um **relatório técnico** de 6 a 10 páginas com a arquitetura, os orçamentos, os resultados dos testes e as limitações do sistema; revise-o como um revisor cético.

## Simulador (especificação)

**Pergunta:** o sistema completo cumpre seus orçamentos de latência, capacidade e entrega em cenários realistas?

**Modelo.** Um simulador de eventos discretos da rede LoRa com N nós, canal com perdas e colisões, atraso aleatório, TTL e deduplicação; uma ponte de internet com latência e quedas; e um receptor que grava em um "banco" com cota.

**Hipóteses:** as dos módulos 7, 10 e 16.

**Parâmetros:** topologia, tráfego, SF, perdas, quedas, cotas.

**Saídas:** latência (média, p95), taxa de entrega, uso do canal, gravações/dia, energia.

**Testes de validação obrigatórios:**
1. A rede de 3 nós em linha reproduz o exemplo resolvido (±10%).
2. Sem perdas e sem colisões, 100% de entrega.
3. Com TTL = 1 em uma linha de 3 nós, a mensagem de A não chega a C.
4. Mensagens duplicadas não geram duas entregas ao usuário.
5. A carga do canal simulada concorda com G do D2.

**Experimentos:** preveja a entrega com 50 nós e r = 3; simule; reduza r e compare.

**Limitações:** sem física de propagação detalhada.

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** construir o sistema mínimo de ponta a ponta com **duas placas**, o aplicativo, a ponte MQTT, o receptor e o painel, e uma expansão.

**Restrições:** só ferramentas gratuitas; nenhum segredo no repositório; cada módulo do livro representado por pelo menos um teste automatizado; sem copiar o projeto de referência (apenas consultá-lo para comparar ao final).

**Critérios de aceitação mensuráveis:**
1. Uma mensagem de texto de A para B chega em < 5 s e é confirmada em < 10 s (duas placas lado a lado, rádio ligado).
2. Uma mensagem de 2 930 bytes chega íntegra (hash igual).
3. Um arquivo de 10 MB é enviado cifrado pelo servidor e aberto pelo destinatário (hash igual).
4. Os dois nós, **isolados no rádio** (SF e frequência diferentes), trocam mensagens pela ponte MQTT com taxa de entrega ≥ 99% em 100 mensagens.
5. Uma leitura simulada aparece no painel em < 5 s e gera 2 gravações no banco.
6. Reinício dos nós: a tabela de mensagens volta do cartão (se houver).
7. Os testes de falha da seção D5 foram executados e documentados.
8. A expansão escolhida cumpre os seus critérios.

**Marcos:** M1 rede LoRa entre duas placas; M2 aplicativo; M3 criptografia; M4 ponte MQTT com TLS; M5 servidor de arquivos; M6 receptor e painel; M7 testes de falha; M8 expansão e relatório.

**Limite de tempo por bloqueio:** 60 minutos; depois use a escada de dicas e, por último, compare com o projeto de referência.

**Escada de dicas:** (1) reproduza primeiro cada módulo isoladamente com os critérios do módulo; (2) integre de dois em dois; (3) o log de cada nó é a melhor ferramenta de diagnóstico.

**Riscos e segurança:** antena sempre conectada; frequências e potências legais; nenhum segredo no repositório; execução de servidores em máquina de testes.

**Debrief:** onde a integração falhou e qual módulo explicaria a causa?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:meshtastic|Meshtastic}} | malha LoRa pronta, com aplicativos e várias plataformas de hardware | decisões de um projeto grande e mantido | [EXPLORADOR] compare, item a item, os seus orçamentos com o que a documentação descreve |
| {{ref:reticulum|Reticulum}} | pilha de rede com identidades criptográficas e roteamento por anúncios | outra solução ao mesmo problema de endereçamento e confiança | [EXPLORADOR] liste o que o seu sistema precisaria para ter roteamento por anúncios |
| {{ref:ttn|LoRaWAN (The Things Network)}} | arquitetura em estrela com gateways e servidor de rede | quando uma estrela com infraestrutura é melhor que uma malha sem ela | [SEM CONSULTA] escolha um cenário em que cada arquitetura vence |
| {{ref:meshcore|MeshCore}} | malha com repetidores dedicados | redução de tráfego por caminhos conhecidos | [EXPLORADOR] estime o ganho de capacidade com o seu D2 |

## Verificação sem consulta

**Quiz:**

1. Desenhe a arquitetura de ponta a ponta com os protocolos de cada ligação.
2. Fórmula de latência por salto.
3. Carga do canal e probabilidade de sucesso.
4. Autonomia de uma estação com sono profundo.
5. Quais as 3 falhas mais prováveis e suas recuperações?
6. O que é o ponto único de falha do sistema?
7. Que garantias o protocolo dá ao usuário (entrega, ordem, sigilo)?
8. Que informações o provedor da nuvem vê?

**Tarefa de reconstrução:** sem consultar, escreva o plano de testes do sistema em uma página, com ao menos 10 testes e seus critérios.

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
    D1: some tempo no ar, atraso e BLE por salto. D2: carga = taxa total × tempo no ar. D5: pense em detectar e recuperar.

!!! dica2 "Nível 2: estratégia"
    D3: corrente média ponderada pelo tempo. B1: comece com 3 nós e compare com o exemplo resolvido. B2: um teste por requisito.

!!! dica3 "Nível 3: primeiro passo"
    D1: um salto = 0,308 + atraso (0 a 1,2 s). D3: (80·5 + 0,15·595)/600.

## Referências

- Referências dos módulos 1 a 17.
- {{ref:meshtastic}}
- {{ref:reticulum}}
- {{ref:ttn}}
- {{ref:meshcore}}
