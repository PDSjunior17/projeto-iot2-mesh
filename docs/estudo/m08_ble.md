# Bluetooth Low Energy: GATT, MTU e vazão

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Descrever as camadas do BLE (camada física, camada de enlace, L2CAP, ATT, GATT, GAP) e o papel de cada uma.
2. Calcular a frequência de qualquer canal, o tempo de um pacote no ar e a **vazão máxima teórica** de uma conexão em função de MTU, extensão de comprimento de dados e intervalo.
3. Desenhar uma hierarquia GATT (serviço, característica, descritor) e escolher entre leitura, escrita, notificação e indicação.
4. Dimensionar **MTU**, fragmentação e intervalo de conexão para um protocolo de aplicação.
5. Estimar a energia média de um periférico em função do intervalo de propaganda e de conexão.
6. Reconhecer os problemas práticos de Linux (BlueZ) e Android (permissões, *cache*, erros), e as limitações de segurança do BLE sem pareamento.

Critério: 70% dos problemas A e B; o projeto com a leitura e a escrita funcionando entre dois dispositivos.

## Pré-requisitos e diagnóstico

Módulos 3, 4 e 6.

1. Quantos bytes cabem em um campo de 16 bits? Quantos valores?
2. Calcule 2402 + 2·12.
3. O que é um protocolo cliente-servidor?
4. Qual a vazão de uma UART a 1 Mbaud em bytes por segundo?
5. Qual a diferença entre uma notificação e uma resposta a um pedido?

## Leituras-fonte

- {{ref:btcore|Core Specification: Vol. 1 (arquitetura), Vol. 3 Part F (ATT) e Part G (GATT), Vol. 6 (camada de enlace)}}
- {{ref:nimble|biblioteca BLE para ESP32}}
- {{ref:fbp|biblioteca BLE para Flutter}}

## Derivação guiada

**Premissas:** PHY de 1 Mbit/s (LE 1M), enlace sem erros e sem retransmissão, controladores sem limites de memória. **[modelo]**

### D1. Canais e frequências

**Passos demonstrados.** O BLE usa a faixa ISM de 2,4 GHz com 40 canais de 2 MHz. O canal de RF de índice k (k = 0 a 39) tem frequência f = 2402 + 2k MHz. Os 3 canais de **propaganda** são os índices de RF 0, 12 e 39 (frequências 2402, 2426 e 2480 MHz), escolhidos longe do Wi-Fi mais usado; recebem os números 37, 38 e 39. Os canais de dados (0 a 36) ocupam os demais índices de RF. **[fato]**

**Lacunas:**
- (a) Calcule as frequências dos três canais de propaganda e a do canal de dados 0 e 36.
- (b) Os canais de propaganda foram escolhidos em frequências que evitam o centro dos canais 1, 6 e 11 do Wi-Fi (centrados em 2412, 2437 e 2462 MHz, com cerca de 22 MHz de largura). Mostre onde cada um dos três cai em relação a essas faixas e por que isso ajuda.
- (c) Qual a vantagem do **salto de frequência** (*hopping*) nas conexões? Estime a fração de canais perdidos se um Wi-Fi ocupa 22 MHz.

### D2. Tempo de um pacote e vazão máxima

**Passos demonstrados.** Na PHY de 1 Mbit/s, 1 bit leva 1 µs. Um pacote de enlace de dados tem: preâmbulo (1 byte), endereço de acesso (4), cabeçalho (2), carga L (0 a 27 sem extensão de comprimento; até 251 com extensão), CRC (3). O tempo é t(L) = 8·(1 + 4 + 2 + L + 3) µs = 8·(10 + L) µs. Entre dois pacotes há o espaço T_IFS = 150 µs. Em um evento de conexão, o central envia e o periférico responde.

Uma carga L do enlace contém: 4 bytes do cabeçalho do L2CAP e 3 do ATT, mais os dados de aplicação. Para uma notificação ATT, a carga útil de aplicação é MTU − 3.

**Lacunas:**
- (a) Sem extensão: L = 27 (MTU 23, 20 bytes úteis). Calcule t(27), t(0) (pacote vazio de confirmação) e o tempo de uma troca: t(27) + T_IFS + t(0) + T_IFS. Calcule a vazão máxima de 20 bytes por troca.
- (b) Com extensão de comprimento (L = 251, MTU 247, 244 úteis), repita.
- (c) Se o intervalo de conexão é 30 ms e o controlador permite 4 trocas por evento (sem extensão), calcule a vazão.
- (d) Mostre que com intervalo 7,5 ms e extensão cabem 3 trocas por evento e calcule a vazão.
- (e) Por que a vazão real fica bem abaixo da teórica (retransmissões, outros dispositivos, limitação do sistema operacional)?

### D3. Atributos, GATT e MTU

**Passos demonstrados.** O ATT expõe uma tabela de **atributos**: cada um tem um *handle* (16 bits), um UUID, permissões e um valor. O GATT organiza atributos em **serviços** e **características**. Uma característica tem uma declaração, um valor e descritores opcionais. O descritor CCCD (UUID 0x2902) liga notificações (valor 0x0001) ou indicações (0x0002). UUIDs de 16 bits são abreviações do UUID de base `0000xxxx-0000-1000-8000-00805F9B34FB`; serviços próprios usam UUIDs de 128 bits aleatórios (versão 4), para não colidir com os atribuídos.

**MTU:** o ATT_MTU é o maior pacote ATT. Começa em 23 e pode ser negociado até 517. Uma notificação carrega, no máximo, MTU − 3 bytes de dados (1 byte de *opcode* e 2 de *handle*).

**Lacunas:**
- (a) Para enviar um pacote de P bytes em **uma** notificação, qual a MTU mínima? Calcule para P = 128 bytes (um quadro de rede) e para P = 129 (com um byte extra de controle).
- (b) Se a MTU negociada for 23, quantas notificações são precisas para 128 bytes? Escreva um esquema de fragmentação com um byte de cabeçalho (índice e fim), e calcule o desperdício.
- (c) Explique a diferença entre leitura, escrita, escrita sem resposta, notificação e indicação; para um fluxo de dados contínuo do periférico, qual usar e por quê?
- (d) Para um periférico ser descoberto por filtro de serviço, onde se coloca o UUID: no pacote de propaganda ou na resposta de varredura? Qual o limite de bytes do pacote de propaganda (31) e quanto ocupa um UUID de 128 bits?

### D4. Intervalo de conexão, latência e energia

**Passos demonstrados.** Parâmetros da conexão: intervalo (múltiplos de 1,25 ms, de 7,5 ms a 4 s), latência do periférico (número de eventos que ele pode pular) e tempo limite de supervisão (múltiplos de 10 ms). A latência no pior caso para um dado do periférico chegar ao central é (latência + 1) × intervalo. A corrente média é aproximadamente

```text
Ī = Q_evento / intervalo + I_sono
```

onde Q_evento é a carga (mA·s) consumida em um evento de conexão.

**Lacunas:**
- (a) Se Q_evento = 15 µA·s (uma troca) e I_sono = 3 µA, calcule Ī com intervalo 30 ms e 1 s.
- (b) Qual a autonomia de uma bateria de 200 mAh nos dois casos?
- (c) Qual o preço do intervalo de 1 s para o tempo de resposta da aplicação?
- (d) O que ocorre se o tempo limite de supervisão for menor que o necessário (regra: maior que (1 + latência) × intervalo × 2)?

### D5. Propaganda e descoberta

**Passos demonstrados.** Um periférico transmite em um **evento de propaganda** nos 3 canais, seguidos, a cada intervalo (20 ms a 10,24 s), mais um atraso aleatório de 0 a 10 ms para evitar colisões repetidas. O central varre: ouve em um canal por uma **janela** a cada **intervalo de varredura**; a fração de tempo escutando é d = janela/intervalo.

**Lacunas:**
- (a) Se o central escuta em um canal escolhido ao acaso com d = 10%, e o periférico emite nos três canais, estime a probabilidade de descobrir em um evento. Quantos eventos, em média, até a primeira descoberta?
- (b) Com intervalo de propaganda de 100 ms, quanto tempo esperar em média?
- (c) Qual o custo de energia de reduzir o intervalo de 1 s para 100 ms?

### D6. Segurança e desafios práticos

**Lacunas:**
- (a) Sem pareamento, qualquer dispositivo próximo pode conectar e ler características. O que isso exige da **camada de aplicação**?
- (b) O pareamento "Conexões Seguras LE" usa troca de chaves por curva elíptica (P-256). Compare com X25519 do módulo 9 e diga o que o pareamento protege e o que não protege (meta-dados, presença).
- (c) No Android, versões recentes exigem permissões de busca e conexão de Bluetooth em tempo de execução. O que seu aplicativo precisa declarar e solicitar?
- (d) O que significa "cache de GATT" e por que mudar o serviço do periférico exige atualizar o cache no central?

## Perguntas de reflexão

1. Por que o BLE gasta menos energia que o Bluetooth clássico para dados pequenos e esporádicos?
2. Autoexplicação: por que a MTU não pode ser maior que a carga que o controlador aceita? O que a extensão de comprimento muda?
3. Por que notificações não têm confirmação da aplicação, e como uma aplicação cria a sua própria confirmação?
4. Por que um *handle* não é estável entre dispositivos, mas um UUID é?
5. Por que o salto de frequência reduz a interferência do Wi-Fi?
6. Autoexplicação: por que a latência do periférico economiza energia, e em que cenário atrapalha?
7. O que acontece com dois dispositivos propagando com o mesmo intervalo exato, sem o atraso aleatório?
8. Por que usar BLE como "porta" para uma rede LoRa de mensagens faz sentido? Quais as alternativas (Wi-Fi, USB, serial)?

## Exemplo resolvido

**Tarefa:** transferir um quadro de 128 bytes do celular para a placa, com MTU 23 e depois MTU 131.

1. MTU 23: cada escrita leva 20 bytes úteis. 128/20 = 6,4 → 7 escritas. Com 1 byte de cabeçalho de fragmentação sobram 19 bytes: 128/19 = 6,7 → 7 escritas, com cabeçalho de 7 bytes (5,5%).
2. Tempo (sem extensão): cada troca 676 µs; com a limitação de, digamos, 4 trocas por evento de 30 ms: 2 eventos = 60 ms.
3. MTU 131: 1 escrita com 128 bytes úteis, a que o enlace precisa fragmentar em L2CAP: (4 + 3 + 128 = 135) → 5 pacotes de enlace sem extensão (27 bytes cada); com extensão de comprimento, 1 pacote.

**Comentário.** Negociar a MTU e a extensão de comprimento muda a latência por quadro de dezenas de milissegundos para alguns. Para um protocolo de quadros de 128 bytes, exigir **MTU ≥ 131** no início da conexão simplifica o código e é o requisito natural.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule f dos canais 37, 38, 39, 0 e 36 e o tempo de um pacote de 100 bytes de carga de enlace (sem extensão não cabe: justifique e use L = 27 ou a extensão).
- **A2** [GUIADO] Calcule a vazão máxima sem e com extensão de comprimento, para uma troca por evento e para 4 trocas por evento a 30 ms.
- **A3** [GUIADO] Calcule a corrente média e a autonomia (200 mAh) para intervalos de 30 ms e 1 s com Q_evento = 15 µA·s e I_sono = 3 µA.
- **A4** [GUIADO] **Intercalado (módulo 3):** escreva um formato de fragmento de 1 byte de cabeçalho (bit 7 = último fragmento; bits 6 a 0 = índice) e o laço de montagem; quantos fragmentos máximos e qual o tamanho máximo remontado para MTU 23?

**Nível B (difícil)**

- **B1** [EXPLORADOR] **Intercalado (módulo 4):** a placa recebe quadros de 131 bytes por BLE e os escreve no rádio por SPI a 10 MHz. Calcule o tempo total (BLE com extensão e SPI) e identifique o gargalo, em comparação com o tempo no ar de 308 ms (módulo 7).
- **B2** [EXPLORADOR] Projete a hierarquia GATT para um nó de rede: um serviço com características de **escrita** (envia quadro à rede), **notificação** (recebe quadros da rede) e **status** (leitura). Defina UUIDs, propriedades e o fluxo de uma mensagem, e discuta o que fazer se o celular cair no meio de uma transferência.
- **B3** [SEM CONSULTA] Calcule a latência no pior caso para um dado do periférico com intervalo 50 ms e latência do periférico 4, e a regra do tempo limite de supervisão mínimo.

**Nível C (desafio)**

- **C1** Projete o protocolo de aplicação entre celular e nó: abertura da conexão (negociar MTU, verificar versão), identificação do nó, autenticação (módulo 9), quadros, confirmações e recuperação de erros. Diga quais problemas o BLE não resolve por si só.
- **C2** **Intercalado (módulo 6):** o celular pode enviar rajadas de quadros mais rápido que o rádio consegue transmitir (308 ms por quadro). Dimensione uma fila no nó e uma política de **controle de fluxo** (por exemplo, janelas ou notificação "pronto") para não perder quadros.

## Simulador (especificação)

**Pergunta:** como MTU, extensão de comprimento, intervalo e latência determinam vazão, latência e energia?

**Modelo.** Simulação por eventos de uma conexão: a cada intervalo, o central e o periférico trocam até M pacotes; cada pacote tem o tempo do D2; a camada ATT fragmenta e remonta; um canal com perda de pacotes p opcional (retransmissão no mesmo evento).

**Hipóteses:** relógios perfeitos; sem interferência externa (versão 1); perda uniforme (versão 2).

**Parâmetros:** intervalo (7,5 ms a 4 s), latência (0 a 30), MTU (23 a 517), L (27 ou 251), M, p, carga Q por evento.

**Saídas:** vazão efetiva, latência média e máxima por mensagem, corrente média.

**Testes de validação obrigatórios:**
1. A vazão calculada coincide com os valores do D2 (236,7 kbit/s e 790,9 kbit/s para uma troca por evento sem intervalo).
2. A latência no pior caso é (latência + 1) × intervalo.
3. Com p = 0, nenhum fragmento é perdido e a mensagem remontada é idêntica.
4. A energia média cresce com 1/intervalo.
5. Fragmentos fora de ordem ou perdidos são detectados pelo remontador.

**Experimentos:** preveja a vazão para intervalo 30 ms, MTU 247; depois simule. Aumente p e observe o ponto em que a latência dispara.

**Limitações:** sem escalonamento real do controlador, sem coexistência com Wi-Fi.

## Projeto

**Modo:** [GUIADO] nos marcos 1 a 3, [EXPLORADOR] nos marcos 4 e 5.

**Objetivo:** fazer a placa anunciar um serviço próprio e trocar quadros de 128 bytes com um aplicativo de teste (um app genérico de BLE e depois o seu próprio).

**Restrições:** UUID de 128 bits seu, gerado aleatoriamente; nome do dispositivo curto; MTU mínima negociada documentada; sem pareamento na primeira versão.

**Critérios de aceitação:**
1. O app genérico enxerga o serviço e as características com as propriedades corretas.
2. Uma escrita de 128 bytes chega íntegra (compare um hash) com MTU ≥ 131.
3. Uma notificação de 128 bytes chega no celular em < 100 ms medidos.
4. O que acontece com MTU 23? O protocolo recusa ou fragmenta, e isso está testado.
5. A queda da conexão no meio de um quadro não corrompe o próximo (teste de recuperação).

**Marcos:** M1 propaganda; M2 leitura; M3 escrita; M4 notificação e MTU; M5 queda no meio do quadro.

**Riscos e segurança:** sem pareamento, qualquer um conecta: não exponha comandos perigosos; no Android, as permissões de Bluetooth devem ser pedidas.

**Escada de dicas (marcos 4 e 5):** (1) negocie a MTU logo após conectar e leia o valor efetivo; (2) numere os quadros; (3) descarte quadros incompletos na desconexão.

**Rubrica:** 0 a 2 por critério. **Retrospectiva:** que erro do celular você só viu no Android? Que valor de MTU o sistema concedeu?

**Extensão "troque uma peça sem consulta":** troque a escrita por escrita sem resposta e meça a diferença de vazão.

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| Wi-Fi com servidor HTTP/WebSocket no nó | usa IP e um servidor web no próprio microcontrolador | vazão maior, mas consumo, configuração de rede e segurança diferentes | [EXPLORADOR] compare energia e latência de um quadro de 128 bytes nos dois |
| {{ref:espnow|ESP-NOW}} | comunicação direta entre placas ESP32 sem conexão | simplicidade e baixa latência, mas sem celular (o celular não fala ESP-NOW) | [SEM CONSULTA] explique por que não serve como porta para o aplicativo |
| USB serial (cabo) | conexão por fio | confiabilidade e vazão contra a mobilidade | [EXPLORADOR] liste as perdas de usabilidade para o usuário final |
| {{ref:meshtastic|Meshtastic}} | usa BLE (ou Wi-Fi/serial) entre o celular e o nó, com protocolo próprio | como outro projeto organizou a "porta" do celular para a malha | [EXPLORADOR] compare o seu serviço GATT com a descrição na documentação |

## Verificação sem consulta

**Quiz:**

1. Fórmula da frequência do canal de RF k.
2. Tempo de um pacote de enlace de carga L.
3. Carga útil de uma notificação em função da MTU.
4. Vazão máxima com e sem extensão de comprimento.
5. Latência no pior caso com latência do periférico.
6. Diferença entre notificação e indicação.
7. Por que o UUID do projeto deve ser de 128 bits?
8. O que o BLE sem pareamento não protege?

**Tarefa de reconstrução:** sem consultar, desenhe a hierarquia GATT do nó e calcule a MTU mínima e o número de pacotes de enlace de um quadro.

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
    A2: vazão = bytes úteis / tempo da troca. B1: some os dois tempos e compare com o do rádio. B2: um serviço, três características. C2: o gargalo é o rádio.

!!! dica2 "Nível 2: estratégia"
    A3: Ī = Q/intervalo + I_sono. B3: (latência + 1) × intervalo. C2: taxa de entrada contra taxa de saída (módulo 6, D3).

!!! dica3 "Nível 3: primeiro passo"
    A2: t(27) = 296 µs, t(0) = 80 µs, T_IFS = 150 µs. B1: SPI: 131·8/10⁷ = 104,8 µs.

## Referências

- {{ref:btcore}}
- {{ref:nimble}}
- {{ref:fbp}}
- {{ref:espnow}}
- {{ref:meshtastic}}
