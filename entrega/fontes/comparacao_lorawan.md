# Rede LoRa em malha x LoRaWAN: análise comparativa

**Trabalho final de Internet das Coisas II** · PUC Minas – Unidade Lourdes · Prof. Júlio C. D. Conway
Paulo Dimas · Charles Santos de Souza Meira · Rafael Vilaça · Belo Horizonte, dezembro de 2026

Este documento compara a solução construída pelo grupo (uma rede LoRa em malha com protocolo próprio, nós de internet e estação de monitoramento) com o **LoRaWAN**, o padrão mais usado para redes LoRa. A comparação cobre arquitetura lógica, hardware, software, infraestrutura, regulamentação, capacidade e custos, e termina com uma recomendação de quando usar cada um.

Os números do projeto foram medidos ou tirados das notas de compra. Os do LoRaWAN vêm da especificação da LoRa Alliance, da documentação da The Things Network (TTN) e de preços de catálogo; os que são estimativas estão marcados como tal.

# 1. Resumo

| Aspecto | Nossa rede LoRa em malha | LoRaWAN |
|---|---|---|
| Topologia | malha (*mesh*): todo nó repassa mensagens; só um nó precisa de internet | estrela de estrelas: dispositivos → gateways → servidor de rede, pela internet |
| Quem fala com quem | qualquer dispositivo com qualquer outro (celular ↔ celular, estação ↔ servidor), também sem internet | só dispositivo ↔ servidor de aplicação; dispositivo a dispositivo não existe |
| Equipamento de rádio | nós iguais, com um rádio comum (SX1262 ou SX1276), um canal e um SF | gateways com concentrador de 8 canais (SX1302/SX1303) e dispositivos finais com rádio comum |
| Servidor central | não é necessário para a rede funcionar; MQTT só para ligar ilhas e levar dados à nuvem | obrigatório: servidor de rede (TTN, ChirpStack, etc.) |
| Acesso do usuário | celular por Bluetooth LE ao nó mais próximo | dispositivo LoRaWAN próprio; o celular não tem rádio LoRa |
| Segurança | ponta a ponta entre usuários (XChaCha20-Poly1305, chaves por pessoa e por grupo) | AES-128 por enlace: chave de rede e chave de aplicação por dispositivo |
| Regulamentação no Brasil | 500 kHz sem salto (configuração padrão) atende a Anatel; 125 kHz sem salto (ajuste de teste) não | plano AU915 com salto entre canais: certificável |
| Capacidade | um canal compartilhado; cada mensagem é retransmitida por vários nós | 8 canais e vários SF recebidos ao mesmo tempo por gateway; milhares de dispositivos |
| Custo de hardware do projeto | R$ 496,38 (4 nós, 2 deles reaproveitados, e 4 cartões SD) | ~R$ 1.200 por gateway importado (estimado) + dispositivos |
| Custo mensal | ~US$ 17 (AWS); EMQX e Firebase no plano gratuito | TTN comunitária gratuita com limites; servidor próprio ~US$ 17/mês |

# 2. O que é o LoRaWAN

O LoRa é só a **camada física**: a modulação por *chirps* (CSS) dos rádios Semtech. O **LoRaWAN** é um protocolo de acesso ao meio e de rede, mantido pela LoRa Alliance, que define como os dispositivos usam essa camada física: canais, taxas, formato dos quadros, criptografia, entrada na rede (*join*) e o papel de cada servidor.

A rede tem quatro papéis:

- **Dispositivo final (*end device*):** o sensor ou atuador. Transmite quando tem dado e quase sempre dorme.
- **Gateway:** recebe todos os pacotes LoRa que consegue ouvir e os repassa, sem interpretar, ao servidor de rede pela internet (Ethernet, Wi-Fi ou rede celular).
- **Servidor de rede (*network server*):** elimina duplicatas (o mesmo pacote pode chegar por vários gateways), confere a integridade, escolhe por qual gateway mandar respostas e ajusta a taxa de cada dispositivo (ADR).
- **Servidor de aplicação e servidor de *join*:** decifram os dados da aplicação e cuidam das chaves na entrada do dispositivo na rede.

Há três classes de dispositivo. A **classe A**, obrigatória, só escuta durante duas janelas curtas logo depois de transmitir, por isso gasta pouquíssima energia. A **classe B** abre janelas de recepção periódicas, sincronizadas por *beacons* dos gateways. A **classe C** escuta o tempo todo.

# 3. Arquitetura lógica

## 3.1 Topologia e caminho dos dados

```
LoRaWAN (estrela de estrelas)

 sensor ─┐            ┌─ gateway 1 ─┐
 sensor ─┼── rádio ───┤             ├── internet ── servidor de rede ── servidor de aplicação
 sensor ─┘            └─ gateway 2 ─┘

Nossa rede (malha)

 celular ─BLE─ nó A ═LoRa═ nó B ═LoRa═ nó C (internet) ── MQTT ── receptor ── Firestore ── site/app
 estação ─BLE─ nó D ═LoRa═╝      celular ─BLE─ nó B
```

No **LoRaWAN**, o rádio cobre só o primeiro salto: do dispositivo até algum gateway. Daí em diante tudo passa pela internet. Se o servidor de rede ficar fora do ar, ou o gateway perder a internet, nenhuma mensagem é entregue, nem entre dois sensores vizinhos.

Na **nossa rede**, o rádio leva a mensagem por vários saltos. Cada nó retransmite o que recebe, uma única vez, e descarta repetições pelo identificador da mensagem (inundação controlada, com limite de 7 saltos). A internet só é necessária em um nó, o **nó de internet**, que publica no broker MQTT (EMQX) o que deve sair da malha e injeta nela o que vem de fora. Duas ilhas de rádio distantes se juntam por esse caminho. Sem internet, a malha continua entregando as mensagens entre os nós que se alcançam pelo rádio.

## 3.2 Endereçamento e identidade

| | Nossa rede | LoRaWAN |
|---|---|---|
| Identificador | ID de 32 bits derivado da chave pública do usuário (o mesmo em qualquer nó) | DevEUI (64 bits, fixo) e DevAddr (32 bits, dado pela rede no *join*) |
| Entrada na rede | nenhuma: o celular se conecta por BLE e se registra no nó (REG) | OTAA (*join* com troca de chaves) ou ABP (chaves gravadas) |
| Usuário que muda de lugar | conecta a outro nó; as mensagens guardadas o encontram | o servidor de rede escolhe o gateway; o dispositivo não percebe |

## 3.3 Sentido das mensagens

O LoRaWAN foi pensado para **subida** (*uplink*): muitos sensores mandando poucos bytes de vez em quando. A **descida** (*downlink*) é cara: o gateway fica surdo enquanto transmite e, na classe A, só pode responder nas janelas logo após uma subida. Na rede comunitária da TTN a política de uso justo limita cada dispositivo a **30 segundos de tempo no ar por dia** de subida e **10 mensagens de descida por dia**, contando confirmações.

A nossa rede é **simétrica**: um comando do site (`display 7`) faz o mesmo caminho de volta de uma leitura, e foi entregue à estação em cerca de 18 segundos nos testes. Os nós guardam mensagens para quem está ausente (*store-and-forward*) e as entregam quando o destinatário se conecta. Isso permitiu um aplicativo de **mensagens entre pessoas** e um **feed** com fotos e vídeos, o que o LoRaWAN não oferece: nele não há mensagem de dispositivo para dispositivo.

## 3.4 Taxa de dados

O LoRaWAN tem o **ADR** (*Adaptive Data Rate*): o servidor de rede observa a qualidade de sinal de cada dispositivo e manda ele subir o SF (alcance) ou baixá-lo (velocidade e economia de energia). Na nossa rede, todos os nós usam a **mesma** frequência, largura de banda e SF, definidos no `config.ini`. Isso é exigência da malha: um nó em SF12 não ouve um em SF10. O ajuste é manual e vale para a rede inteira.

# 4. Hardware

## 4.1 Rádios

| | Nossa rede | LoRaWAN |
|---|---|---|
| Nó / dispositivo | Heltec WiFi LoRa 32 V3 (ESP32-S3 + SX1262) e ESP32 + SX1276 | o mesmo tipo de rádio (SX1262, SX1276, LR1110, módulos RAK, etc.) |
| Ponto de concentração | não existe: todo nó é igual | gateway com concentrador **SX1302/SX1303** + 2 rádios SX1250 |
| Recepção | 1 canal e 1 SF por vez | 8 canais × todos os SF ao mesmo tempo (até 16 demoduladores) |
| Transmissão | qualquer nó, a qualquer momento (com escuta antes) | o gateway transmite 1 descida por vez e fica surdo enquanto isso |

A diferença central é o **concentrador**. Um rádio comum, como o SX1262 das Heltec, demodula um canal com um SF por vez. O SX1302 de um gateway escuta oito canais de 125 kHz ao mesmo tempo e, em cada um, pacotes de SF diferentes simultaneamente. É isso que permite um gateway atender milhares de sensores. A nossa malha compartilha um único canal entre todos os nós e todos os usuários.

## 4.2 Energia

Um sensor LoRaWAN classe A dorme quase o tempo todo e pode durar **anos** com pilhas. Na nossa rede, o **nó** precisa ficar sempre escutando o rádio para repassar mensagens dos outros, e mantém o Bluetooth anunciando para os celulares. O consumo é contínuo, na faixa de dezenas de miliamperes: com a bateria de 1000 mAh do projeto, a autonomia é de **horas**, não de meses. Por isso os nós são pensados para ficar na tomada ou em bateria com painel solar. A **estação** de monitoramento, por outro lado, poderia dormir entre leituras, como um dispositivo classe A, porque só fala com o nó por BLE.

## 4.3 Hardware usado no projeto

| Função | Peça | Observação |
|---|---|---|
| Nó de internet | 2 × Heltec WiFi LoRa 32 V3 | rádio SX1262 (até 22 dBm), Wi-Fi, BLE, OLED, carregador de bateria |
| Nó LoRa | 2 × ESP32 + SX1276 | reaproveitados (o grupo já tinha) |
| Estação | ESP32 DevKit, LDR, botão, display de 7 segmentos | fala com a rede por BLE |
| Armazenamento | módulo micro SD + cartão | `config.ini` e mensagens guardadas |
| Energia | bateria Li-Po 3,7 V 1000 mAh | ligada ao carregador da Heltec |

Para o mesmo cenário em LoRaWAN, as placas ESP32 + SX1276 e as Heltec podiam ser **reaproveitadas como dispositivos finais** (há pilhas LoRaWAN para elas, como a LMIC e a da RadioLib). O que falta é o **gateway de 8 canais**: um nó LoRa comum não serve de gateway LoRaWAN completo (os "gateways de um canal" não são conformes à especificação e a TTN não os aceita).

# 5. Software

## 5.1 Pilhas

| Camada | Nossa rede | LoRaWAN |
|---|---|---|
| Firmware do nó | código próprio em C++: núcleo independente do hardware (`lib/nucleo`), drivers SX1262 e SX1276 pela RadioLib, BLE (NimBLE) e MQTT | pilha LoRaWAN pronta: LoRaMac-node, LMIC ou RadioLib; a aplicação só entrega os bytes |
| Protocolo de rede | especificação própria (`docs/especificacao_protocolo.md`): pacotes de até 128 bytes, fragmentação até ~30 kB, ACK, saltos, deduplicação | especificação LoRaWAN 1.0.x/1.1: quadros MAC, comandos MAC, contadores de quadro |
| Servidor | broker MQTT (EMQX) + receptor próprio em Dart (Docker, AWS) | servidor de rede pronto (ChirpStack, The Things Stack) + integração (MQTT, HTTP) |
| Banco e interface | Firestore, site no Firebase Hosting, aplicativos Flutter | os mesmos poderiam ser usados, ligados à integração do servidor de rede |

O LoRaWAN entrega muito mais pronto: entrada na rede, criptografia, ADR, deduplicação entre gateways e certificação. Em troca, a lógica de rede fica fechada no servidor de rede, e a aplicação recebe só os bytes do sensor. A nossa solução exigiu escrever e testar o protocolo inteiro (há um simulador da rede que roda no PC e 50 testes automáticos do núcleo), mas permite recursos que o LoRaWAN não tem: malha, mensagens entre pessoas, grupos, guarda de mensagens para quem está ausente e funcionamento sem internet.

## 5.2 Segurança

| | Nossa rede | LoRaWAN |
|---|---|---|
| Algoritmo | XChaCha20-Poly1305 (cifra autenticada) com chaves X25519 | AES-128 (CTR para os dados, CMAC para a integridade) |
| Alcance da cifra | **ponta a ponta** entre pessoas: nem os nós nem o servidor leem as mensagens do nível 1 | do dispositivo ao servidor de aplicação; o servidor de rede vê os metadados, e quem opera o servidor de aplicação vê os dados |
| Chaves | uma por pessoa (derivada da identidade) e uma por grupo privado | NwkSKey e AppSKey por dispositivo, geradas no *join* (OTAA) |
| Proteção contra repetição | os nós descartam cópias pelo ID da mensagem enquanto guardam o registro (7 dias); não há contador por remetente | contadores de quadro (FCnt) por dispositivo |
| Estação de monitoramento | leituras em claro dentro da malha (nível 0), autenticadas pelo canal MQTT com TLS | mesmas garantias de qualquer dispositivo LoRaWAN |

O LoRaWAN é mais maduro e auditado. A nossa criptografia usa primitivas modernas e bem estabelecidas, mas o protocolo foi desenhado pelo grupo e não passou por auditoria externa.

# 6. Infraestrutura

| Item | Nossa rede | LoRaWAN |
|---|---|---|
| Internet nos pontos de rádio | só em **um** nó (o nó de internet); os outros só precisam de energia | em **todos** os gateways (Ethernet, Wi-Fi ou 4G) |
| Servidor de rede | não existe | obrigatório: TTN (comunitária, gratuita), The Things Stack Cloud (pago) ou ChirpStack próprio |
| Nuvem do projeto | EMQX Cloud (MQTT com TLS), AWS EC2 (receptor e servidor de arquivos IPFS), Firebase (Firestore, Hosting, Authentication) | os mesmos serviços de nuvem, depois do servidor de rede |
| Falha da internet | a malha continua; mensagens para fora ficam guardadas | a rede para |
| Cobertura existente | só a que o grupo instalar | pode usar gateways já instalados por terceiros (TTN), onde houver |

Uma vantagem prática do LoRaWAN é a **cobertura compartilhada**: em cidades com comunidade TTN ativa, um sensor funciona sem o dono instalar nenhum gateway. A nossa rede só existe onde o grupo coloca nós, mas não depende de ninguém além disso.

# 7. Regulamentação no Brasil

A Anatel (Ato nº 14.448/2017) permite os rádios LoRa nas faixas de **902–907,5 MHz e 915–928 MHz** por dois caminhos: modulação digital com **largura de banda de pelo menos 500 kHz**, ou **salto de frequência**.

- O **LoRaWAN** usa no Brasil o plano **AU915** dos *Regional Parameters* da LoRa Alliance: 64 canais de subida de 125 kHz, 8 de 500 kHz e 8 de descida de 500 kHz, com o dispositivo trocando de canal a cada transmissão. É uma solução pensada para a certificação.
- A **nossa rede** precisa de um canal fixo, conhecido por todos os nós, porque não há relógio comum para combinar saltos. Por isso o padrão do firmware é **917 MHz com 500 kHz**, que dispensa o salto. Para o teste de alcance, os nós foram passados a **125 kHz e SF10**: ganham cerca de 6 dB de sensibilidade, mas, sem salto, esse ajuste **não seria certificável**. Voltar a 500 kHz é só mudar a configuração.

Esta é a leitura técnica do grupo, não um parecer jurídico.

# 8. Desempenho e capacidade

| | Nossa rede (125 kHz, SF10) | LoRaWAN (AU915) |
|---|---|---|
| Tempo no ar de uma leitura da estação (34 bytes) | ~0,45 s | parecido no mesmo SF; com ADR, sensores perto do gateway usam SF7 (~70 ms) |
| Tempo no ar de um pacote cheio | ~1,2 s (128 bytes) | limitado: com *dwell time* de 400 ms, as taxas mais lentas aceitam poucas dezenas de bytes |
| Retransmissões | cada nó repassa a mensagem uma vez: com 4 nós, até 4 transmissões por mensagem | nenhuma no rádio: vários gateways recebem a mesma transmissão |
| Usuários simultâneos | dezenas por rede, limitados pelo canal único | milhares de sensores por gateway, com tráfego baixo |
| Mensagens longas | até ~30 kB, fragmentadas; fotos e vídeos vão pela internet (IPFS) e só a referência passa pelo rádio | não previstas; aplicações mandam poucos bytes |

Os testes do projeto mostraram o limite da malha em canal único: com **SF12**, cada mensagem ocupava o canal por cerca de 3 s, e com vários celulares conectados e os reenvios automáticos o canal congestionou. A rede ficou em **SF10**. Em LoRaWAN, o mesmo tráfego se espalharia por 8 canais e por vários SF, e cada transmissão aconteceria uma única vez.

# 9. Custos

## 9.1 Implantação (o cenário do projeto: um campus, 1 estação, alguns celulares)

| Item | Nossa rede | LoRaWAN equivalente |
|---|---|---|
| Rádios de campo | 2 Heltec V3: **R$ 250,68** (com importação) + 2 ESP32 + SX1276 reaproveitados | 1 gateway de 8 canais (ex.: RAK7268V2, **US$ 139** no catálogo internacional; ~R$ 1.200 com frete e impostos, **estimado**) |
| Dispositivos | estação ESP32 por BLE (já tínhamos) | estação precisa de rádio LoRaWAN: ESP32 + SX1276 reaproveitado |
| Acesso dos celulares | BLE, sem custo | cada usuário precisaria de um dispositivo LoRaWAN próprio (~R$ 125 cada, como uma Heltec) |
| Energia e armazenamento | 2 baterias R$ 119,80; 4 cartões SD R$ 107,90; 4 módulos SD R$ 18,00 | gateway na tomada, com internet cabeada ou Wi-Fi |
| **Total de hardware** | **R$ 496,38** | **~R$ 1.200** sem os celulares; **~R$ 1.575** com 3 usuários (estimado) |

## 9.2 Operação mensal

| Item | Nossa rede | LoRaWAN |
|---|---|---|
| Servidor de rede | não há | TTN comunitária: grátis, com 30 s de subida/dia e 10 descidas/dia por dispositivo; ChirpStack próprio na AWS: ~US$ 17/mês |
| MQTT e banco | EMQX e Firebase no plano gratuito | os mesmos |
| Servidor da aplicação | AWS EC2: ~US$ 17/mês (receptor e IPFS) | o mesmo, ou dividido com o ChirpStack |
| Internet | um ponto (o nó de internet) | cada gateway |

## 9.3 Escala

Para **sensores espalhados numa cidade**, o LoRaWAN fica mais barato por ponto: um gateway cobre milhares de sensores baratos, e onde já há cobertura da TTN o custo de infraestrutura é zero. Na nossa rede, cobrir uma área maior exige mais nós, cada um ligado o tempo todo e com custo de cerca de R$ 185 (Heltec importada e bateria), e a capacidade do canal único limita o número de usuários.

Para **comunicação entre pessoas sem internet** (o feed e as conversas do projeto), o LoRaWAN simplesmente não atende: não há mensagem entre dispositivos, as descidas são limitadas, e cada pessoa precisaria de um rádio LoRaWAN próprio.

# 10. Conclusão: quando usar cada um

**Use LoRaWAN** quando o objetivo é **telemetria**: muitos sensores, poucos bytes, raramente, alimentados a pilha por anos, falando com um servidor. É padrão, certificável no Brasil, tem segurança auditada, servidores prontos e cobertura compartilhada. A estação de monitoramento do projeto, sozinha, seria um bom caso de LoRaWAN.

**Use uma malha como a do projeto** quando é preciso **comunicação entre pessoas e dispositivos sem depender de internet** em cada ponto: eventos, áreas rurais, situações de emergência ou um campus em que só um prédio tem rede. A malha leva mensagens por vários saltos, guarda para quem está ausente, cifra de ponta a ponta e continua funcionando localmente se a internet cair. O preço é a capacidade de um único canal, o consumo contínuo dos nós e o esforço de manter um protocolo próprio.

As duas soluções podem conviver: a malha atende pessoas e o nó de internet poderia, no futuro, ser também um dispositivo LoRaWAN classe C, ou um gateway, levando as leituras de sensores LoRaWAN para o mesmo receptor e o mesmo site.

# Referências

1. LoRa Alliance. *LoRaWAN L2 1.0.4 Specification* (TS001-1.0.4), 2020.
2. LoRa Alliance. *RP002-1.0.4 Regional Parameters*, 2022 (plano AU915).
3. Anatel. Ato nº 14.448, de 4 de dezembro de 2017: requisitos técnicos de equipamentos de radiação restrita.
4. Semtech. *SX1302 Datasheet* e *SX1261/2 Datasheet*.
5. The Things Network. *Fair Use Policy explained*. https://www.thethingsnetwork.org/forum/t/fair-use-policy-explained/1300
6. RAKwireless. *WisGate Edge Lite 2 (RAK7268V2)*: preço de catálogo US$ 139 (consultado em 14/12/2026). https://hackster.io/products/buy/92923
7. Documentação do projeto: `docs/especificacao_protocolo.md`, `docs/regulamentacao.md`, `docs/arquivos_ipfs.md` e Relatório Final.
