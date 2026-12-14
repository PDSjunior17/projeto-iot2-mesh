---
topo:
- Internet das Coisas II
titulo: Guia de Estudo do Sistema Rede LoRa
subtitulo: Teoria, funcionamento e implementação de cada parte – material para a apresentação
autores:
- Preparado para Paulo Dimas
rodape:
- Dezembro de 2026
cabecalho: Guia de estudo – Rede LoRa
---

[[SUMARIO]]

# Como usar este guia

O guia explica o sistema **de fora para dentro**. Primeiro vem o resumo que você precisa saber de cor. Depois, cada parte na ordem em que um dado percorre o sistema: estação → BLE → nó LoRa → rede mesh → nó de internet → MQTT → nuvem → receptor → banco → site e aplicativo. Cada capítulo responde a três perguntas:

- **O que é:** a teoria da tecnologia, independente do projeto.
- **Como funciona:** os conceitos que a banca pode perguntar.
- **Como fizemos:** a implementação, com os números reais do projeto.

O capítulo 19 traz **perguntas prováveis da banca com respostas**. Leia esse capítulo por último, como revisão.

## Resumo em 1 minuto (decore)

> Construímos uma **rede LoRa mesh própria, sem operadora e sem infraestrutura central**. Uma estação de sensores ESP32, que não tem internet, manda as leituras por **Bluetooth** ao nó LoRa mais próximo. As mensagens pulam de nó em nó pelo rádio até um **nó de internet**, que as publica por **MQTT com TLS** num broker na nuvem (EMQX). Um **back end** em Dart, rodando em Docker na **AWS**, grava as leituras no **Firestore**. O **site** e o **aplicativo mobile** mostram os dados, fazem a **análise estatística** e mandam **comandos** de volta à estação, por exemplo trocar o número do display. Cada camada tem segurança: login com regras no banco, TLS e uma conta por nó no MQTT, criptografia ponta a ponta opcional e uma lista fechada de comandos.

## Os números que convém lembrar

| Item | Valor |
|---|---|
| Frequência / largura de banda / SF / CR | 917,0 MHz / **125 kHz / SF10** / 4/5 (desde 14/12; antes 500 kHz / SF10; SF12 testado e descartado) |
| Potência | **22 dBm** nas Heltec (SX1262) e **20 dBm** nas SX1276 (antes 2 dBm) |
| Ganho de alcance sobre o ajuste anterior | ≈ **+26 dB** (cerca de 5 a 7 vezes a distância em área urbana) |
| Taxa de bits do LoRa nesse ajuste | ≈ 0,98 kbit/s (antes ≈ 3,9 kbit/s; em SF12 seria ≈ 0,29 kbit/s) |
| Tempo no ar de um pacote de 128 bytes | ≈ 1,23 s (antes ≈ 308 ms; em SF12, ≈ 4,9 s); leitura da estação: ≈ 0,45 s |
| Tamanho máximo do pacote do protocolo | 128 bytes (114 de dados numa mensagem simples) |
| Mensagem máxima pela rede | 255 blocos × 121 B = 30 855 bytes |
| TTL padrão | 7 saltos |
| Reenvio de pendentes | 2 min, 10 min, 30 min e depois a cada 2 h |
| Expiração | mensagem não entregue: 72 h; registro de entregue: 7 dias |
| Testes com hardware | 16 de 16 (nos dois sentidos, SX1262 ↔ SX1276) |
| Testes automatizados no PC | mais de 150 (C++, Dart, JavaScript) |
| Comando do site até o display | ~10 a 25 s (o receptor consulta a cada 15 s) |

# 1. O sistema completo

![Arquitetura do sistema](fluxogramas/arquitetura.png)

O sistema tem três camadas:

1. **Borda (dispositivos):**
   - a estação de monitoramento (ESP32 com LDR, botão e display);
   - os nós da rede LoRa (Heltec WiFi LoRa 32 V3 e ESP32 + SX1276);
   - o nó de internet, uma Heltec com Wi-Fi.
2. **Nuvem:**
   - o broker MQTT (EMQX Cloud);
   - o back end, chamado **receptor** (Dart em Docker na AWS EC2);
   - o servidor de arquivos IPFS (AWS);
   - o banco Cloud Firestore e o Firebase Authentication (Google).
3. **Usuário:**
   - o site (Firebase Hosting);
   - o aplicativo mobile da estação (Flutter);
   - o aplicativo de mensagens da rede (Flutter).

**Por que essa arquitetura atende a apostila.** A Figura 1 da apostila pede: dispositivo com sensores e atuadores → protocolo de nuvem (MQTT) → servidor em nuvem → back end com banco de dados → front end e aplicativo mobile, além de análise de dados, autenticação, criptografia e segurança no hardware. Cada um desses blocos existe e funciona.

**O diferencial.** Na maioria dos projetos o ESP32 se conecta ao Wi-Fi e publica direto no MQTT. Aqui a estação **não precisa de internet**: ela fala com a rede LoRa, e basta **um** nó da rede ter internet.

## 1.1 O caminho de uma leitura (estação → site)

1. A estação lê o LDR e o contador e monta o texto `cont=0;luz=14;disp=3`.
2. Ela envia o texto por **BLE** ao nó `RL-E514`, endereçado ao ID **C0**, que é o "endereço" do receptor na rede.
3. O nó transmite o pacote pelo **rádio LoRa**, e outros nós retransmitem (flooding).
4. O **nó de internet** publica o pacote no tópico MQTT `redelora/campus/p` do EMQX Cloud, por TLS.
5. O **receptor**, inscrito no mesmo tópico, recebe o pacote, remonta a mensagem e percebe que é uma leitura (formato chave=valor).
6. Ele grava em `estacoes/000000E8/leituras/<id>` no Firestore e atualiza `estacoes/000000E8` com o último valor.
7. Ele devolve uma **confirmação de entrega (ACK)** pela rede. A estação conta a leitura como "entregue".
8. O **site** recebe a mudança na hora (assinatura em tempo real do Firestore). O **app** busca a cada 5 s.

## 1.2 O caminho de um comando (site → display)

1. O usuário clica em "Mostrar no display" com o número 7.
2. O site cria um documento em `comandos` com `estacao = 000000E8`, `texto = "display 7"` e `estado = "pendente"`. As **regras do Firestore** só aceitam textos da lista permitida.
3. A cada 15 s, o receptor procura comandos pendentes, confere de novo a lista, envia a mensagem `display 7` pela rede (MQTT → nó de internet → LoRa → BLE) e marca o estado como **enviado**.
4. A estação recebe, mostra 7 no display, grava o número na flash e confirma o recebimento (ACK). O estado vira **entregue**.
5. A estação responde `ok display 7`. O receptor grava a resposta, o estado vira **respondido**, e o site mostra o resultado.

# 2. LoRa: o rádio de longo alcance

## 2.1 O que é

**LoRa** (*Long Range*) é uma técnica de **modulação de rádio** criada pela Semtech. Ela troca **velocidade por alcance**: transmite poucos bits por segundo, mas o sinal é decodificado mesmo muito fraco, até abaixo do nível do ruído. Com potências de miliwatts, chega a quilômetros em linha de visada.

**LoRa não é LoRaWAN.** LoRa é a camada física, ou seja, o jeito de modular o sinal. **LoRaWAN** é um protocolo de rede em cima do LoRa, com topologia em estrela: os dispositivos falam com *gateways*, e os gateways com um servidor de rede central. **Este projeto não usa LoRaWAN.** Usamos só a camada física LoRa e criamos o **nosso próprio protocolo**, em malha (*mesh*) e sem servidor central.

## 2.2 Como funciona: modulação por *chirps* (CSS)

O LoRa usa **Chirp Spread Spectrum (CSS)**. Um *chirp* é um sinal cuja frequência varia linearmente dentro da largura de banda: sobe do início ao fim da banda e "dá a volta". Cada **símbolo** é um chirp que começa num ponto diferente da varredura, e esse ponto de partida codifica o valor do símbolo.

- **Fator de espalhamento (SF, 7 a 12):** cada símbolo carrega **SF bits**, e existem 2^SF posições possíveis para o início do chirp. SF maior significa símbolo mais longo, mais energia por bit, mais alcance e menor velocidade. Cada SF a mais **dobra** o tempo de símbolo.
- **Largura de banda (BW: 125, 250 ou 500 kHz):** banda maior faz o chirp varrer mais rápido. O resultado é mais velocidade e um pouco menos de sensibilidade.
- **Taxa de código (CR, 4/5 a 4/8):** bits redundantes de correção de erros (FEC). CR 4/5 envia 5 bits para cada 4 de dados.
- **Tempo de símbolo:** T_sym = 2^SF / BW. No ajuste atual, SF10 e 125 kHz: 1024 / 125 000 = **8,192 ms**. No ajuste anterior (SF10, 500 kHz) era 1024 / 500 000 = 2,048 ms, ou seja, o símbolo ficou **4 vezes mais longo**. Em SF12/125 kHz (testado) seria 4096 / 125 000 = 32,768 ms.
- **Taxa de bits:** R = SF × (BW / 2^SF) × 4/(4+CR) = 10 × (125 000 / 1024) × 4/5 ≈ **977 bit/s** (antes 10 × 500 000 / 1024 × 4/5 ≈ 3,9 kbit/s; em SF12/125 kHz, ≈ 293 bit/s).
- **Otimização de baixa taxa (LDRO):** quando o símbolo passa de 16 ms, o rádio liga o modo *Low Data Rate Optimization*, que tolera a deriva do cristal em transmissões longas. Em SF10/125 kHz (8,2 ms) ele fica desligado; em SF12/125 kHz (32,8 ms) ficaria ligado. A RadioLib decide sozinha.

Os chirps de SF diferentes são quase ortogonais: dois sinais com SF diferentes na mesma frequência interferem pouco um no outro. Isso foi usado nos testes, quando um nó ficou em SF10 e o outro em SF7, "isolados" no rádio.

## 2.3 Tempo no ar (exemplo resolvido)

A fórmula da Semtech para o número de símbolos do *payload*, com cabeçalho explícito e CRC ligado, é:

```
n_payload = 8 + max( ceil( (8·PL − 4·SF + 28 + 16·CRC − 20·IH) / (4·(SF − 2·DE)) ) · (CR + 4), 0 )
```

**Ajuste atual.** Com PL = 128 bytes, SF = 10, CRC = 1, IH = 0 (cabeçalho explícito), DE = 0 (LDRO desligado) e CR = 1 (4/5):

- (8·128 − 40 + 28 + 16) / (4·10) = 1028 / 40 = 25,7 → arredonda para **26**;
- n_payload = 8 + 26 × 5 = **138 símbolos**, que dão 138 × 8,192 ms = 1 130 ms;
- preâmbulo de 8 símbolos + 4,25 = 12,25 × 8,192 ms = 100 ms;
- **total ≈ 1,23 s**.

Uma leitura da estação (34 bytes): (272 − 40 + 44) / 40 = 6,9 → 7; 8 + 7 × 5 = 43 símbolos → 352 ms + 100 ms ≈ **0,45 s**.

**Ajuste testado e descartado (SF12, 125 kHz, DE = 1).** (1024 − 48 + 44) / 40 = 25,5 → 26; 138 × 32,768 ms + 401 ms ≈ **4,9 s** por pacote cheio e ≈ 1,8 s por leitura da estação. Com vários celulares e os reenvios automáticos, o canal congestionou: por isso a rede ficou em SF10.

**Ajuste anterior (para comparar).** SF = 10, 500 kHz, DE = 0: (1024 − 40 + 44) / 40 = 25,7 → 26; 138 símbolos × 2,048 ms = 282,6 ms + preâmbulo 25,1 ms ≈ **308 ms**.

O limite de 128 bytes por pacote foi pensado para o ajuste anterior (cada transmissão abaixo de 400 ms). No ajuste atual, um pacote cheio ocupa o canal por cerca de 1,2 s (quase 5 s em SF12): a rede é mais lenta que no ajuste original e mais sujeita a congestionamento quando há muito tráfego.

## 2.4 Regulamentação no Brasil (Anatel)

Rádios LoRa usam faixas de **radiação restrita**, que não precisam de licença. No Brasil, o Ato Anatel nº 14.448/2017 permite **902–907,5 MHz e 915–928 MHz** e oferece dois caminhos:

- **modulação digital com largura de banda ≥ 500 kHz**, sem salto de frequência;
- **salto de frequência** (*frequency hopping*), obrigatório para canais estreitos.

O Ato nº 14.158/2025 revogou uma dispensa antiga que permitia certificar o LoRa de 125 e 250 kHz sem salto.

**Escolha original:** **500 kHz em 917,0 MHz**. O canal fica inteiro dentro de 915–928 MHz e **dispensa o salto de frequência**, que seria muito difícil numa rede assíncrona sem relógio comum. O custo é pequeno: SF10 em 500 kHz tem o mesmo tempo de símbolo que SF9 em 250 kHz e perde cerca de 0,5 dB de sensibilidade. O firmware **recusa** frequências que deixariam o canal fora da faixa. Esta é a leitura técnica do grupo, não um parecer jurídico: para vender um produto seria preciso homologá-lo.

**Ajuste atual (14/12/2026): mais alcance.** Para aumentar a distância de transmissão, o grupo passou todos os nós para **125 kHz, SF10 e potência máxima** (primeiro foi testado SF12, o máximo, mas cada mensagem ocupava o canal por cerca de 3 s e a rede congestionou), deixando de lado, por enquanto, a exigência de salto de frequência. Com 125 kHz e sem salto, o equipamento não seria certificável pela norma atual: é um ajuste de **teste de alcance**, e o nó avisa isso no log ao iniciar. Voltar ao ajuste regulamentar é só mudar a configuração (`largura_banda_khz = 500`, `spreading_factor = 10`), sem alterar código.

## 2.5 Parâmetros em uso

| Item | Antes (até 13/12) | Agora (desde 14/12) | Efeito |
|---|---|---|---|
| Frequência | 917,0 MHz | 917,0 MHz | canal dentro da faixa 915–928 MHz |
| BW | 500 kHz | **125 kHz** | +6 dB de sensibilidade; exigiria salto pela Anatel |
| SF | 10 | **10** | igual (SF12 foi testado: +5 dB, mas 4 vezes mais lento e congestionou) |
| CR | 4/5 | 4/5 | menor redundância (o protocolo já tem reenvios) |
| Potência | 2 dBm (bancada) | **22 dBm** (SX1262) / **20 dBm** (SX1276, o máximo do chip) | +18 a +20 dB; nunca transmitir sem antena |
| Sync word | 0x12 | 0x12 | rede privada; o LoRaWAN público usa 0x34 |
| CRC | ligado | ligado | o rádio descarta o pacote corrompido (CRC-16 da camada física) |

Todos os nós da rede precisam ter **a mesma frequência, BW, SF e sync word**: com valores diferentes eles não se ouvem. A mudança foi feita em todos (E514, AEA4, 1E88 e 74B0) pela serial, com `config+`, e conferida no log de cada um.

## 2.6 Quanto o alcance aumentou (orçamento de enlace)

A **sensibilidade** é o sinal mais fraco que o rádio ainda decodifica. Ela pode ser estimada por:

```
S = −174 dBm + 10·log10(BW) + NF + SNR_lim
    (ruído térmico por Hz, largura de banda, figura de ruído ≈ 6 dB, SNR mínimo do SF)
```

| Ajuste | 10·log10(BW) | SNR mínimo | Sensibilidade |
|---|---|---|---|
| Antes: SF10, 500 kHz | 57 dB | −15 dB | ≈ −126 dBm |
| Agora: SF10, 125 kHz | 51 dB | −15 dB | ≈ **−132 dBm** |
| Testado: SF12, 125 kHz | 51 dB | −20 dB | ≈ −137 dBm |

O **orçamento de enlace** é potência transmitida − sensibilidade (mais os ganhos das antenas):

- antes: 2 − (−126) = **128 dB**;
- agora: 22 − (−132) = **154 dB** (152 dB nas placas SX1276, de 20 dBm);
- em SF12 seria 159 dB.

São cerca de **+26 dB**. Como a perda de percurso cresce com 10·n·log10(d), onde *n* ≈ 2 no espaço livre e ≈ 3 a 4 em cidade, +26 dB correspondem a cerca de **20 vezes** a distância em campo aberto ideal e **5 a 7 vezes** em área urbana. Na prática, o alcance depende muito da altura e da qualidade das antenas e dos obstáculos.

**Cuidado em bancada:** com 20–22 dBm e placas lado a lado, o sinal chega fortíssimo (−11 a −24 dBm medidos) e pode saturar o receptor, causando CRC inválido. Para testar perto, afaste as placas 1–2 m.

## 2.7 Os dois rádios: SX1262 e SX1276

O **SX1276** é a geração anterior e o **SX1262** é a mais nova, mais eficiente e com potência de até +22 dBm. Os dois falam o **mesmo LoRa**: com os mesmos parâmetros, se entendem. Os testes confirmaram isso, com 16 de 16 nos dois sentidos entre a Heltec (SX1262) e a placa SX1276. A diferença está no *driver*:

- o SX1262 tem uma linha de interrupção única (DIO1);
- na nossa placa SX1276 só o **DIO0** está ligado. Ele avisa RxDone, TxDone e CadDone, e o resultado da escuta do canal (CAD) é **lido do registrador de interrupções**.

Usamos a biblioteca **RadioLib**, fixada na versão 7.x: a 8.0 mudou a API e quebrava a compilação.

# 3. Rede mesh tolerante a atrasos

## 3.1 Teoria: *store-and-forward* e DTN

Numa rede tradicional (TCP/IP), a mensagem só é entregue se existir **um caminho completo** entre origem e destino **naquele momento**. Uma **rede tolerante a atrasos e interrupções** (DTN, *Delay/Disruption Tolerant Network*) aceita que o caminho nem sempre existe. Cada nó **guarda** a mensagem (*store*) e a **repassa** (*forward*) quando surgir a oportunidade. A entrega pode levar minutos ou horas, mas acontece. É o modelo do nosso projeto: **mensagens assíncronas**.

## 3.2 Flooding (inundação) com TTL

**Roteamento** é decidir por onde a mensagem vai. Existem duas famílias:

- **com tabela de rotas**, como AODV e OLSR: eficientes, mas precisam descobrir e manter rotas, o que gasta muitos pacotes numa rede lenta;
- **flooding**: cada nó retransmite **uma vez** toda mensagem nova. Não precisa de rotas, funciona com nós que se movem e chega por todos os caminhos.

Os problemas do flooding, e como cada um foi resolvido:

| Problema | Solução no projeto |
|---|---|
| Mensagem circulando para sempre | **TTL** (*time to live*): começa em 7 e cada nó retransmite com TTL − 1; em 0 não retransmite |
| Cópias repetidas | **Deduplicação** pelo `msg_id` de 4 bytes: mensagem já vista é ignorada |
| Colisões (dois nós transmitindo juntos) | **Atraso aleatório** de 100–1200 ms antes de transmitir + **escuta do canal** (RSSI < −100 dBm e CAD livre) |
| Tempestade de retransmissões | Quem ouve outra cópia sendo repassada **adia** o próprio reenvio (supressão) |
| Mensagem perdida | Reenvio periódico das pendentes (2 min, 10 min, 30 min, depois a cada 2 h) até chegar o ACK |

## 3.3 CSMA e CAD (escutar antes de falar)

O **CSMA** (*Carrier Sense Multiple Access*) é o princípio do "escute antes de falar": antes de transmitir, o nó verifica se o canal está livre. O LoRa tem um recurso específico, o **CAD** (*Channel Activity Detection*). O rádio procura, em poucos símbolos, o padrão de um preâmbulo LoRa, mesmo abaixo do ruído, onde a simples medida de potência (RSSI) não enxergaria nada. O nó só transmite com **RSSI baixo e CAD livre**.

**Problema do nó escondido.** A e C estão longe um do outro, mas os dois alcançam B. A não ouve C, então os dois podem transmitir ao mesmo tempo e colidir em B. O CSMA não resolve isso. Por isso o projeto também usa atrasos aleatórios, uma pausa de 2–3,5 s entre mensagens diferentes e o NACK para recuperar os blocos perdidos.

## 3.4 Confirmação de entrega (ACK) e o ciclo de vida da mensagem

Cada nó mantém uma **tabela de mensagens** com o estado de cada uma: incompleta, pendente ou entregue.

1. **Pendente:** completa, guardada, esperando o destinatário.
2. Quando o destinatário (um dispositivo BLE) está conectado ao nó, este **entrega** a mensagem. O dispositivo remonta, descomprime e envia **CONFIRMAR**.
3. O nó marca **entregue**, **apaga o conteúdo** e guarda só o registro. Depois espalha um **ACK** com TTL 7.
4. Quem recebe o ACK também marca entregue e para de reenviar.
5. O registro de entregue dura **7 dias**, mais que as 72 h de vida de uma mensagem, para que cópias atrasadas não "ressuscitem".

## 3.5 Presença e sincronização (nós que se reencontram)

- A cada 20 s (±20 %), cada nó anuncia sua **presença** (pacote IDI 6, TTL 1, só para os vizinhos diretos).
- Quando aparece um vizinho **novo**, ou um que sumiu por mais de 60 s, os dois trocam um **resumo** (IDI 7): a lista dos IDs que cada um tem, pendentes e entregues. Cada um manda **só o que falta** ao outro, e o resumo também vale como ACK.
- Isso faz dois nós que se afastaram e voltaram se atualizarem em segundos, sem esperar o reenvio de 2 horas.

# 4. O protocolo de pacotes

O protocolo é a "língua" comum de três implementações: o firmware do nó (C++), a biblioteca do ESP32 (C++) e a biblioteca Flutter (Dart). Para garantir que as três falam igual, uma **quarta implementação independente em Python** gera **vetores de teste** (`test_vectors/vetores.json`), e as três passam por eles.

## 4.1 Convenções

- Inteiros de vários bytes em **little-endian** (o byte menos significativo primeiro).
- IDs de usuário, de grupo e de mensagem têm **4 bytes**; o valor 0 é inválido.
- Pacote de no máximo **128 bytes**.
- Não há CRC no protocolo: a integridade vem do **CRC-16 do LoRa**.

## 4.2 Byte de controle (primeiro byte de todo pacote)

| Bits | Campo | Significado |
|---|---|---|
| 7–5 | IDI | tipo do pacote (0 a 7) |
| 4 | Nível | 0 = sem criptografia, 1 = criptografado ponta a ponta |
| 3 | Grupo | 1 = o destino é um grupo |
| 2 | Comprimido | 1 = conteúdo comprimido com deflate |
| 1–0 | reservado | 0 |

## 4.3 Tipos de pacote (IDI)

Todos começam com `controle(1) ttl(1) msg_id(4)`, ou seja, 6 bytes comuns.

| IDI | Tipo | Formato após os 6 bytes comuns | Para quê |
|---|---|---|---|
| 0 | Mensagem | `destino(4) remetente(4) dados(até 114)` | mensagem que cabe num pacote |
| 1 | Bloco | `n_bloco(1) dados(até 121)` | pedaço de mensagem longa |
| 2 | Cabeçalho | `destino(4) remetente(4) n_blocos(1)` | anuncia uma mensagem em blocos |
| 3 | IPFS | `destino(4) remetente(4) referência` | aviso de arquivo grande na internet |
| 4 | ACK | — | o destinatário recebeu |
| 5 | NACK | `bitmap(32)` | "faltam estes blocos" (256 bits, 1 por bloco) |
| 6 | Presença | — (`msg_id` = ID do nó) | "estou aqui" |
| 7 | Resumo | `parte(1) n_pendentes(1) ids(4·n)` | lista do que o nó tem |

## 4.4 Exemplo byte a byte: uma leitura da estação

A estação E8 envia `cont=0;luz=14;disp=3` (20 caracteres) ao receptor C0. O texto é curto, e o deflate não o deixaria menor, então ele vai sem compressão, num único IDI 0:

```
00                 controle: IDI 0, nível 0, sem grupo, sem compressão
07                 TTL = 7
F7 CB B8 9D        msg_id = 0x9DB8CBF7 (sorteado, little-endian)
C0 00 00 00        destino  = 0x000000C0 (receptor)
E8 00 00 00        remetente = 0x000000E8 (estação)
63 6F 6E 74 3D 30 3B 6C 75 7A 3D 31 34 3B 64 69 73 70 3D 33
                   "cont=0;luz=14;disp=3" em ASCII
Total: 14 + 20 = 34 bytes  →  ~ 0,45 s no ar em SF10/125 kHz (era ~ 110 ms em SF10/500 kHz)
```

## 4.5 Mensagens longas: blocos e NACK

- Até 114 bytes (depois de comprimir e cifrar): um único IDI 0.
- Acima disso: um **cabeçalho** IDI 2 e `n` **blocos** IDI 1 de 121 bytes, numerados de 0 a n−1. O máximo é 255 × 121 = 30 855 bytes. Acima disso, o arquivo vai pelo IPFS (capítulo 16).
- Se uma mensagem fica incompleta por 5 s, o nó manda um **NACK** (TTL 1) com um **bitmap** de 256 bits, em que o bit *i* = 1 significa "falta o bloco *i*" e o bit 255 significa "falta o cabeçalho". Um vizinho que tem os blocos reenvia só os que faltam. Se ele ouvir outro vizinho mandando o mesmo bloco, cancela o seu.

## 4.6 Ordem de processamento no dispositivo

1. **Comprimir** com deflate cru (RFC 1951). Se não diminuir, vai sem compressão.
2. **Criptografar**, se for nível 1 (capítulo 15).
3. **Dividir** em blocos, se passar de 114 bytes.

A ordem importa: dados cifrados parecem aleatórios e não comprimem, então é preciso comprimir antes.

# 5. Bluetooth Low Energy (BLE)

## 5.1 O que é

O **BLE** é a versão de baixo consumo do Bluetooth, criada para sensores e celulares. A comunicação usa o modelo **GATT** (*Generic Attribute Profile*):

- o **servidor GATT** expõe **serviços**, e cada serviço tem **características**, que são valores identificados por um UUID;
- o **cliente** lê ou escreve as características (*read*, *write*) ou se inscreve para ser avisado das mudanças (*notify*);
- o **MTU** é o tamanho máximo de uma troca. Pedimos 185 bytes; o mínimo para caber um pacote de 128 bytes é 131.

## 5.2 Como foi implementado

O **nó é o servidor GATT**, implementado com a biblioteca NimBLE. Ele anuncia o nome `RL-XXXX`, em que XXXX são os 2 últimos bytes do MAC: E514 e 1E88 nas nossas placas. **Celular, computador e estação são clientes.**

| Característica | Direção | Uso |
|---|---|---|
| Pacote entrada (`…0002`, *write*) | dispositivo → nó | um pacote do protocolo por escrita, com resposta (controle de fluxo) |
| Pacote saída (`…0003`, *notify*) | nó → dispositivo | mensagens entregues |
| Controle (`…0004`, *write* + *notify*) | os dois sentidos | comandos REGISTRAR e CONFIRMAR; eventos REGISTRADO, ACEITA, ENTREGUE e ERRO |

Na conexão, o dispositivo manda **REGISTRAR** com o seu ID (a estação usa E8) e os grupos que acompanha. O nó responde **REGISTRADO** com o número de mensagens guardadas para ele e as entrega em seguida. Quando chega o ACK de uma mensagem que o dispositivo enviou, o nó avisa com **ENTREGUE**.

# 6. Hardware

## 6.1 Microcontroladores

| Placa | Chip | Uso |
|---|---|---|
| Heltec WiFi LoRa 32 V3 | ESP32-S3 (2 núcleos de 240 MHz, Wi-Fi, BLE), rádio SX1262, OLED 0,96", carregador Li-Po | nó LoRa e nó de internet |
| ESP32 + SX1276 | ESP32 clássico (D0WD), rádio SX1276 | nó LoRa (placa mais barata) |
| ESP32 DevKit V1 | ESP32 clássico | estação de monitoramento |

O **ESP32** é um microcontrolador da Espressif com dois núcleos, Wi-Fi e Bluetooth integrados, e roda o **FreeRTOS**, um sistema operacional de tempo real que permite várias **tarefas** em paralelo. Usamos isso no nó de internet: o Wi-Fi e o MQTT rodam numa tarefa separada, para que o nó não pare de ouvir o rádio enquanto conecta.

## 6.2 Sensor de luminosidade (LDR) e o divisor de tensão

O **LDR** é um resistor cuja resistência **diminui com a luz**: centenas de kΩ no escuro, poucos kΩ sob luz forte. O ESP32 não mede resistência, só tensão, por isso o LDR entra num **divisor de tensão** com um resistor fixo de 10 kΩ:

```
3,3 V ── LDR ──┬── 10 kΩ ── GND
               └── GPIO34 (ADC)

V_saída = 3,3 × 10 kΩ / (R_LDR + 10 kΩ)
  escuro (R_LDR ≈ 200 kΩ) → ≈ 0,16 V  →  ~5 %
  luz forte (R_LDR ≈ 1 kΩ) → ≈ 3,0 V  →  ~91 %
```

O **ADC** (conversor analógico-digital) do ESP32 tem 12 bits (0 a 4095). Lemos com `analogReadMilliVolts`, que já aplica a calibração de fábrica, com **atenuação de 11 dB**, que mede até ~3,1 V. O firmware faz a **média de 16 amostras** para reduzir o ruído e converte para 0–100 %. O GPIO34 foi escolhido por ser do **ADC1**: o ADC2 do ESP32 fica indisponível quando o rádio (Wi-Fi ou BLE) está ligado. **Medido:** 14–20 % no ambiente, **83 %** com o flash do celular e **4 %** tampado.

O valor é uma **luminosidade relativa** (%), não lux. Medir lux exigiria calibrar com um luxímetro ou usar um sensor digital, como o BH1750.

## 6.3 Botão e display

- **Botão:** ligado entre o GPIO23 e o GND, com o **pull-up interno**. Solto, o pino lê 1; apertado, lê 0. O firmware aplica um **filtro de 40 ms** (*debounce*), porque o contato mecânico "trepida" e geraria vários cliques.
- **Display de 7 segmentos de catodo comum:** cada segmento (a…g) é um LED. O comum vai ao GND por um **resistor de 150 Ω**, que limita a corrente, e o firmware acende os segmentos de cada dígito com uma tabela (por exemplo, o 7 acende a, b e c).

## 6.4 Energia

A Heltec tem **carregador de bateria Li-Po** integrado, carregado pelo USB-C. A bateria escolhida é de 3,7 V e 1000 mAh, com circuito de proteção (PCM), ligada pelo conector **SH1.25** da placa. A polaridade deve ser conferida com multímetro, porque os fabricantes variam e uma inversão queima a placa. A bateria **nunca** deve ser ligada nos pinos 3V3 ou 5V. A caixa do nó foi projetada para impressão 3D, com espaço para a bateria, a janela do display e a saída da antena.

## 6.5 Diagramas elétricos

![Estação](diagramas/estacao.png)

![Nó de internet (Heltec V3)](diagramas/no_internet_heltec.png)

![Nó ESP32 + SX1276](diagramas/no_esp32_sx1276.png)

# 7. Firmware do nó LoRa

![Fluxograma do nó](fluxogramas/no.png)

## 7.1 Arquitetura do código

A decisão mais importante do firmware foi **separar a lógica do hardware**:

- `lib/nucleo`: toda a lógica da rede, isto é, tabela de mensagens, flooding, NACK, ACK, presença, resumo e reenvios. **Não conhece o rádio nem o BLE.**
- `interfaces.h`: contratos `IRadio`, `IBle`, `IRegistro` e `IPonte`.
- Implementações reais: `radio_lora` (SX1262) ou `radio_sx1276`, `servidor_ble` (NimBLE), `ponte_mqtt` (Wi-Fi + MQTT) e `arquivos_fs` (cartão SD e memória interna LittleFS).
- Implementação de teste: um **simulador de rede** no PC (`lib/simulador`), com vários nós virtuais, rádio simulado e relógio virtual.

**Vantagens:**

1. A rede foi testada sem placas, inclusive cenários de 72 horas em segundos de relógio virtual.
2. A troca do SX1262 pelo SX1276 exigiu só um *driver* novo (`firmware_no_esp32/`). O núcleo é **o mesmo código**.

## 7.2 Ciclo principal

O nó funciona por **eventos**:

- o rádio avisa por **interrupção** que chegou um pacote;
- o BLE coloca os eventos numa **fila do FreeRTOS**;
- o laço principal processa a fila, executa as tarefas periódicas (presença, resumo, reenvios, expiração) e transmite o que estiver na **fila de transmissão**. Os pacotes de controle passam à frente dos de dados.

## 7.3 Configuração e persistência

O nó lê um `config.ini`, com rádio, modo (normal ou internet), Wi-Fi e servidor MQTT. O arquivo fica no **cartão SD** ou, sem cartão, na **memória interna** (LittleFS), editável pela serial com os comandos `config+`, `config limpar` e `reiniciar`. As mensagens guardadas também ficam em arquivo, o que as mantém depois de um corte de energia (testado em 18/11). O OLED mostra três páginas, alternadas pelo botão PRG: log, status e tabela.

# 8. A estação de monitoramento

![Fluxograma da estação](fluxogramas/estacao.png)

A estação usa a **biblioteca RedeLoRa** (C++), o mesmo protocolo dos nós, no papel de **cliente BLE**. Ela é um "usuário" da rede, com ID E8, que conversa com o receptor, de ID C0.

- **Leitura** `cont=<cliques>;luz=<%>;disp=<número>`. Esse formato chave=valor é genérico: o receptor e o site reconhecem qualquer variável nova sem mudar código.
- **Quando envia:**
  - a cada clique, com no máximo uma mensagem a cada 2 s (cliques rápidos são somados);
  - quando a luz muda 10 pontos ou mais, com no máximo uma a cada 5 s;
  - a cada 60 s.
- **Fila de até 20 leituras:** se o nó estiver fora de alcance, as leituras esperam e são enviadas depois.
- **Comandos:**
  - `display <0-9>`: mostra o número;
  - `zerar`: zera a contagem;
  - `ler`: lê agora;
  - `led on/off`;
  - `intervalo <s>`;
  - `status`.

  Cada um é respondido com `ok ...`.
- **Persistência:** a contagem e o número do display ficam na flash (`Preferences`) e sobrevivem a reinícios.

# 9. Nó de internet e MQTT

## 9.1 Teoria do MQTT

O **MQTT** (*Message Queuing Telemetry Transport*) é um protocolo **publica/assina** (*publish/subscribe*), leve, criado para dispositivos com pouca banda.

- Um **broker** (servidor) recebe as mensagens. Os clientes **publicam** num **tópico**, como `redelora/campus/p`, e o broker entrega a todos que **assinaram** aquele tópico. Quem publica não precisa conhecer quem recebe: há **desacoplamento**.
- **QoS** (qualidade de serviço):
  - 0 = no máximo uma vez;
  - 1 = pelo menos uma vez;
  - 2 = exatamente uma vez.
- **Keep-alive:** o cliente envia sinais periódicos para o broker saber que ele continua conectado.
- **Mensagem retida** (*retained*): o broker guarda a última mensagem do tópico e a entrega a quem assinar depois.
- **Segurança:** **TLS** na porta 8883 cifra a conexão e autentica o servidor pelo certificado. **Usuário e senha** autenticam o cliente, e a **ACL** define em quais tópicos cada usuário pode publicar e assinar.

## 9.2 Como foi implementado

- O nó com `modo = internet` conecta ao Wi-Fi e ao **EMQX Cloud** (broker MQTT gerenciado, plano gratuito) por **TLS na porta 8883**, com **um usuário por nó**. O certificado da autoridade fica na memória do nó.
- Tudo o que o nó de internet transmite no rádio ele também publica no tópico `redelora/<rede>/p`. O conteúdo é `id_do_nó(4) + pacote`; o ID serve para o nó ignorar o que ele mesmo publicou.
- O que chega do MQTT entra **como se tivesse chegado pelo rádio**: é guardado, entregue por BLE e retransmitido no LoRa local. **A internet conta como um salto.**
- Presença, NACK e respostas a NACK **não** vão para a internet: só valem entre vizinhos de rádio.
- Se o Wi-Fi ou o servidor cair, o nó continua como um nó normal, e as mensagens atravessam no reenvio seguinte.
- O **PubSubClient** publica com QoS 0. A confiabilidade fim a fim vem do **próprio protocolo da rede** (ACK e reenvios), e não do MQTT.

**Por que isso liga regiões distantes:** dois nós de internet em cidades diferentes publicam e assinam o mesmo tópico, e o MQTT vira um "salto" entre as duas redes de rádio.

# 10. Nuvem: EMQX, AWS e Firebase

## 10.1 EMQX Cloud (broker MQTT)

O EMQX Cloud é um serviço gerenciado de MQTT. No plano *Serverless* gratuito ele oferece 1 milhão de minutos de sessão e 1 GB de tráfego por mês, o suficiente para manter cerca de 23 dispositivos ligados o mês todo. A conexão é **só por TLS**: as tentativas sem senha ou com senha errada foram recusadas nos testes.

## 10.2 AWS EC2 (servidores)

O **EC2** (*Elastic Compute Cloud*) aluga **máquinas virtuais** na nuvem da Amazon. Usamos uma **t3.small** (2 vCPUs, 2 GB de RAM) com Ubuntu 24.04 na região us-east-1, mais:

- **IP elástico** (34.196.221.113): um IP público fixo, que não muda quando a máquina reinicia;
- **grupo de segurança** (o *firewall* da AWS): só as portas **22** (SSH com chave), **80** e **443** ficam abertas;
- **Docker e Docker Compose:** cada serviço roda num contêiner. O mesmo arquivo que roda no notebook roda na nuvem, e a implantação é um script (`servidor/aws/implantar.sh`);
- **Caddy:** um servidor web na frente da API de arquivos, que obtém **automaticamente** um certificado HTTPS gratuito do **Let's Encrypt**. O nome `34-196-221-113.sslip.io` é um serviço de DNS que traduz o próprio IP escrito no nome, e isso dispensou comprar um domínio.

Na EC2 rodam três serviços: o **receptor**, o **servidor de arquivos IPFS** e o **anunciador**. O anunciador publica no MQTT, como mensagem retida, o endereço e o *token* do servidor de arquivos, para o aplicativo descobrir o servidor sozinho.

## 10.3 Google Firebase

- **Cloud Firestore:** banco **NoSQL orientado a documentos**. Os dados ficam em **coleções**, que contêm **documentos** (conjuntos de campos, como um JSON), que podem ter **subcoleções**. Não há tabelas nem SQL. O ponto forte para IoT são as **assinaturas em tempo real**: o site é avisado na hora quando um documento muda.
- **Firebase Authentication:** login por e-mail e senha. Cada conta tem um **UID**.
- **Regras de segurança do Firestore:** um código, executado no servidor do Google, que decide quem pode ler ou escrever cada documento. É a nossa camada de autorização (seção 15.3).
- **Firebase Hosting:** hospeda o site estático com HTTPS e CDN.

**Modelo de dados:**

| Coleção / documento | Quem escreve | Conteúdo |
|---|---|---|
| `estacoes/{id}` | receptor (o site só pode mudar `nome` e `limites`) | último valor (`ultima`), `vistoEm`, `ultimaMensagem` |
| `estacoes/{id}/leituras/{msgId}` | receptor | `valores` (mapa), `texto`, `recebidoEm`, `medidoEm`, `cifrada` |
| `estacoes/{id}/mensagens/{msgId}` | receptor | textos que não são leituras (ex.: `ok display 7`) |
| `comandos/{id}` | site e app criam; receptor atualiza | `estacao`, `texto`, `estado`, `criadoPor`, `criadoEm`, `resposta` |
| `admins/{uid}` | só o administrador (ferramenta `autorizar.dart`) | marca as contas autorizadas |

# 11. Back end: o receptor

![Fluxograma do receptor](fluxogramas/receptor.png)

## 11.1 O que é um back end

É a parte do sistema que roda no servidor, sem interface para o usuário. Ela integra os componentes, aplica as regras de negócio e acessa o banco de dados. A apostila pede um back end "para comunicação com o MQTT e banco de dados", e é exatamente o papel do receptor.

## 11.2 Como funciona

O receptor é um programa em **Dart**, compilado para um executável nativo e empacotado num contêiner Docker. Ele roda sem privilégios de administrador e reinicia sozinho se cair.

1. Na partida, lê o `.env` (servidor MQTT, usuário, ID na rede = C0, chave da conta de serviço do Firebase) e conecta ao Firestore (OAuth 2.0) e ao EMQX (TLS).
2. Para a rede LoRa, ele **é um usuário como outro qualquer**, de ID C0. Assina o tópico, remonta os blocos, decifra (nível 1), descomprime e confirma com ACK.
3. Classifica a mensagem: se o texto for `chave=valor;...`, é uma **leitura**; senão, é uma **mensagem**. Em seguida, grava no Firestore.
4. **Comandos:** a cada 15 s, consulta os comandos com estado *pendente*, confere o texto contra a **lista fechada** (`ler`, `status`, `led on/off`, `intervalo N`, `display N`, `zerar`) e envia. Depois acompanha o ACK (*entregue*) e a resposta (*respondido*). Se o receptor reiniciar, ele **retoma** os comandos que estavam a caminho.
5. 25 testes automatizados (`dart test`).

**Por que o MQTT ajudou na hora da falha:** em 13/12 a instância da AWS caiu. Bastou ligar o mesmo receptor no notebook, e a estação voltou a ser atendida. O estado dos comandos fica no Firestore, não no servidor, e o broker desacopla quem publica de quem assina.

# 12. Front end: o site

![Fluxograma do site](fluxogramas/site.png)

## 12.1 Teoria

O **front end** é a interface que roda no navegador. O nosso é um **site estático**: HTML (estrutura), CSS (aparência) e JavaScript (comportamento), sem *framework* e sem servidor próprio. Os arquivos são servidos pelo Firebase Hosting, e o JavaScript conversa **direto com o Firestore** pelo SDK do Firebase. Quem protege os dados são as **regras do banco**, não um servidor intermediário.

## 12.2 Funcionalidades

- **Login** por e-mail e senha. Só entram as contas listadas em `/admins`.
- **Painel:**
  - número de estações, ativas e sem sinal (mais de 30 min sem leitura);
  - último recebimento;
  - temperatura e umidade médias, quando existem.
- **Gráficos** por variável, desenhados em SVG pelo próprio código (`grafico.js`), com dica ao passar o mouse e linhas de limite. Filtros por período (6 h, 24 h, 7 dias, 30 dias) e por estação.
- **Alertas:** cada estação pode ter um mínimo e um máximo por variável. Um valor fora do limite vira um alerta vermelho e muda a cor da estação no menu.
- **Análise de dados** e **Exportar CSV** (capítulo 13).
- **Comandos** com o estado em tempo real: *na fila → enviado → entregue → respondido*.
- **Histórico** das leituras com busca, **tema claro e escuro**, layout para celular e modo `?demo` com dados simulados.

# 13. Análise de dados

A análise roda no navegador (`analise.js`) e no aplicativo (`analise.dart`), sobre as leituras do período que já foram baixadas para os gráficos. Por isso não gera custo extra no banco. Para cada variável:

| Indicador | Fórmula / método | Interpretação |
|---|---|---|
| Média | x̄ = Σxᵢ / n | nível típico |
| Mediana | valor do meio, com os dados ordenados | nível típico resistente a valores extremos |
| Desvio-padrão amostral | s = √( Σ(xᵢ − x̄)² / (n − 1) ) | quanto os valores variam |
| Mínimo e máximo, com horário | varredura | quando ocorreram os extremos |
| Tendência | inclinação da **reta de mínimos quadrados**: b = Σ(tᵢ − t̄)(xᵢ − x̄) / Σ(tᵢ − t̄)², com t em horas | "subindo", "caindo" ou "estável" (limiar: 5 % da faixa por hora) |
| Anomalia | escore z do último valor: z = (x_último − x̄) / s | z ≥ 2 ou z ≤ −2 → "fora do normal do período" |
| Perfil por hora do dia | média das leituras de cada hora, 0–23 h | horário de pico e de vale (ex.: luminosidade durante o dia) |
| Tempo fora do limite | soma dos intervalos entre leituras fora do limite, cada leitura valendo no máximo 15 min | % do tempo em alerta e número de eventos |
| Correlação de Pearson | r = Σ(aᵢ − ā)(bᵢ − b̄) / √(Σ(aᵢ − ā)² · Σ(bᵢ − b̄)²) | de −1 a 1; em valor absoluto: ≥ 0,7 forte, ≥ 0,4 moderada, ≥ 0,2 fraca |

Com esses números, o site escreve **frases automáticas**, como "Luminosidade está caindo (−12 %/h)". O botão **Exportar CSV** baixa as leituras com separador `;` e vírgula decimal, que o Excel em português abre direto. As funções têm 7 testes automatizados.

**Por que conta como "introdução à análise de Big Data":** são as mesmas operações de um *pipeline* de dados (agregação por período, estatística descritiva, regressão, detecção de anomalias e correlação), aplicadas sobre a série temporal das estações. A exportação permite levar os dados para ferramentas maiores. Com muitas estações, o próximo passo seria pré-calcular médias horárias no servidor.

# 14. Aplicativo mobile

![Fluxograma do aplicativo](fluxogramas/app.png)

## 14.1 Flutter

O **Flutter** (Google) cria aplicativos para Android, iOS, web e desktop **com um único código**, na linguagem **Dart**. A interface é feita de *widgets* e desenhada pelo próprio Flutter, por isso fica igual em todas as plataformas. Usamos Dart também no receptor, o que permitiu escrever o protocolo e a criptografia **uma vez** e usar nos dois lugares.

## 14.2 O aplicativo da estação

- Acessa o Firebase pelas **APIs REST**: Identity Toolkit para o login e Firestore para os dados, sem o SDK nativo. O APK ficou com 18 MB.
- **Mesmas contas e mesmas regras do site:** quem não está em `/admins` não vê nada.
- Guarda a sessão no aparelho e renova o *token* sozinho, que vale 1 hora.
- Mostra:
  - os valores atuais em destaque;
  - se a estação está ativa;
  - a análise do período (1 h, 6 h, 24 h, 7 dias), com mínimo, máximo, média, desvio, tendência e um minigráfico;
  - as últimas leituras.
- **Comandos:** número do display, zerar (com confirmação), ler, LED e status, cada um com o seu estado.
- Atualiza a cada 5 s e quando o usuário puxa a tela para baixo. O REST não tem assinatura em tempo real, por isso a consulta periódica.
- Testado de ponta a ponta: o comando "display 3" criado pela mesma biblioteca do app chegou à estação e voltou `ok display 3`.

## 14.3 O aplicativo de mensagens

Também em Flutter, ele transforma o celular num usuário da rede LoRa. Ele:

- conecta a um nó por BLE;
- troca mensagens individuais e em grupo, com criptografia ponta a ponta;
- usa um código de contato em QR code;
- envia fotos e arquivos pelo IPFS;
- descobre sozinho o servidor de arquivos, pelo anunciador.

# 15. Segurança

## 15.1 Visão em camadas

| Camada | Ameaça | Proteção |
|---|---|---|
| Rádio LoRa | escuta, adulteração, injeção | CRC; criptografia ponta a ponta autenticada (nível 1); TTL e deduplicação |
| BLE | dispositivo se passando por outro | o remetente precisa ser o ID registrado; no nível 1 o ID **é derivado da chave pública** |
| Internet (nó ↔ broker ↔ receptor) | escuta, acesso indevido | TLS 1.2+; usuário e senha por nó; ACL por rede |
| Nuvem (banco) | leitura ou escrita indevida | Firebase Auth + **regras do Firestore** + lista fechada de comandos |
| Servidor AWS | invasão | só as portas 22, 80 e 443; SSH só com chave; HTTPS; segredos fora do git |
| Hardware | acesso físico à placa | seção 15.4 |

## 15.2 Criptografia ponta a ponta (nível 1)

Três primitivas modernas, as mesmas usadas por protocolos como o Signal e o WireGuard:

- **X25519 (troca de chaves de Diffie-Hellman em curva elíptica, Curve25519).** Cada usuário tem um par de chaves, privada e pública. Combinando **a minha privada com a pública do outro**, os dois chegam ao **mesmo segredo** sem nunca transmiti-lo.
- **BLAKE2b (hash criptográfico).** Deriva a chave da mensagem a partir dos segredos, e o **ID do usuário** = 4 primeiros bytes do BLAKE2b da chave pública. Assim, ninguém consegue usar o ID de outra pessoa sem a chave dela.
- **XChaCha20-Poly1305 (cifra autenticada, AEAD).** O ChaCha20 cifra, e o Poly1305 gera um **MAC** de 16 bytes que detecta qualquer alteração. O cabeçalho (remetente, destino, flags) entra como **dado autenticado**: não é cifrado, mas não pode ser trocado.

**Como uma mensagem é cifrada:**

1. O remetente sorteia um par **efêmero** (e, E), descartado após o envio.
2. Calcula K = BLAKE2b(X25519(e, R) ‖ X25519(s, R) ‖ E ‖ S ‖ R), onde R é a pública do destinatário e (s, S) é o par do remetente.
3. Envia E (32 bytes) + o texto cifrado + o MAC (16 bytes): são **48 bytes a mais**.

Propriedades que isso garante:

- só o destinatário lê;
- o destinatário sabe quem enviou;
- vazar a chave do remetente não revela as mensagens antigas (*forward secrecy* do lado do remetente);
- a mesma mensagem nunca sai igual.

**Implementação:** biblioteca Monocypher em C (ESP32) e uma implementação em Dart, validadas pelos mesmos vetores de teste.

## 15.3 Autenticação e autorização na nuvem

- **Autenticação** responde "quem é você?": login no Firebase Auth (site e app); usuário e senha no MQTT; conta de serviço com chave privada no receptor.
- **Autorização** responde "o que você pode fazer?":
  - as **regras do Firestore** só deixam ler quem tem documento em `/admins/{uid}`;
  - o site só pode criar comandos com estado *pendente*, `criadoPor` igual ao próprio UID e texto da **lista fechada**, e só pode mudar `nome` e `limites` de uma estação;
  - leituras e mensagens só o receptor grava, pela conta de serviço.
- O receptor **valida de novo** o comando antes de enviar (**defesa em profundidade**).

## 15.4 Segurança no hardware

| Ameaça física | Medida |
|---|---|
| Extrair senhas da flash | nenhuma senha no código: Wi-Fi e MQTT ficam no `config.ini`, e **cada nó tem a própria conta MQTT**. Se um nó for roubado, apaga-se só aquela conta |
| Ler o cartão SD | com o nível 1, as mensagens guardadas estão cifradas e **o nó não tem a chave** |
| Firmware adulterado | o nó não tem acesso ao banco (só MQTT no tópico da sua rede); não consegue ler mensagens cifradas nem forjar remetentes do nível 1 |
| Estação usada para atacar | a estação só envia leituras; os comandos passam por uma lista fechada |
| Porta USB exposta | os comandos de configuração não mostram senhas; a placa fica na caixa 3D |
| Bateria | bateria com PCM, polaridade conferida, nunca nos pinos 3V3 ou 5V |

**Fora do escopo, e a justificativa:** o ESP32 oferece **Secure Boot**, que só aceita firmware assinado, e **Flash Encryption**, que cifra a flash. Os dois **queimam fusíveis eFuse e são irreversíveis**: um erro inutiliza a placa. Eles ficam como passo obrigatório de uma versão de produção, junto com desativar o JTAG e o modo de gravação pela UART.

# 16. Arquivos grandes (IPFS)

O **IPFS** (*InterPlanetary File System*) é um sistema de arquivos distribuído **endereçado por conteúdo**: o endereço de um arquivo (CID) é o **hash** do próprio conteúdo. Quem tem o CID consegue verificar que recebeu exatamente aquele arquivo.

**No projeto:** a rede LoRa transporta no máximo ~30 kB, e devagar. Para fotos e documentos:

1. O app **cifra** o arquivo com uma chave própria e o envia por HTTPS ao servidor IPFS na AWS.
2. O servidor devolve o *hash*.
3. Pela rede LoRa vai só um **aviso de ~60 bytes** (IDI 3) com o *hash* e a semente da chave.
4. O destinatário baixa o arquivo quando tiver internet e o decifra.

O servidor guarda **só bytes cifrados**.

# 17. Testes e resultados

| Teste | Resultado |
|---|---|
| Protocolo, criptografia e rede simulada (C++) | 50/50 |
| Biblioteca Dart | 48/48 |
| Receptor | 25/25 |
| Análise de dados (site) | 7/7 |
| App da estação | 4/4 + integração com o Firebase real |
| Segurança do MQTT (senha errada, sem TLS, ACL) | 7/7 |
| Servidor de arquivos na AWS | 12/12 |
| Bancada: 2 nós + ESP32 de usuário | 10/10 rodadas sem falhas |
| BLE real com 2 nós (mensagens curtas e longas, ACK, grupos, cifradas) | 16/16, inclusive SX1262 ↔ SX1276 nos dois sentidos |
| Nó de internet com os rádios isolados (tudo pela internet) | 16/16 |
| Estação → site; site → display; app → display; zerar; flash no LDR | funcionou; comando em ~9–25 s; luz 83 % (flash) e 4 % (tampado) |

**Uma falha real:** a AWS caiu durante os testes. O receptor reserva no notebook assumiu em minutos, o que mostrou a vantagem da arquitetura desacoplada.

# 18. Metodologia (Scrum), em resumo

- **Papéis:** Paulo Dimas como líder e Scrum Master; Charles e Rafael no time de desenvolvimento.
- **Quatro sprints**, cada uma com revisão em laboratório:
  - Sprint 1: concepção e base;
  - Sprint 2: rede LoRa funcionando;
  - Sprint 3: segurança, nuvem e aplicações;
  - Sprint 4: estação IoT completa e entrega.
- **Backlog:** 29 histórias, 160 pontos.
- **Burndown:** 160 → 142 → 105 → 39 → 3 pontos restantes. Os 3 que faltam são do vídeo.
- **Definição de pronto:**
  - código no repositório com testes;
  - testado no hardware real quando envolve placas;
  - documentado;
  - demonstrado.
- **Retrospectivas viraram ações**, por exemplo o simulador, depois da dificuldade de testar sem placas, e o contrato de mensagens da estação, depois do atraso na sprint 3.

# 19. Perguntas prováveis da banca (com respostas)

**Por que LoRa e não Wi-Fi ou rede celular?** Alcance de quilômetros com consumo muito baixo, sem operadora e sem mensalidade. O custo é a baixa velocidade (≈ 0,3 kbit/s no ajuste de alcance máximo; 3,9 kbit/s no anterior), o que serve bem para leituras de sensores e mensagens curtas.

**Por que não usaram LoRaWAN?** O LoRaWAN depende de *gateways* e de um servidor de rede central, em topologia de estrela. Queríamos uma rede **sem infraestrutura central**, em que qualquer nó repassa e só um precisa de internet. Por isso usamos só a camada física LoRa e criamos um protocolo mesh próprio.

**O que é o SF, e por que SF10?** É o fator de espalhamento: quantos bits cada chirp carrega (2^SF formas possíveis). SF maior dá mais alcance e menos velocidade. Testamos SF12, o máximo (+5 dB), mas o pacote cheio levava ~4,9 s e, com vários celulares, o canal congestionou. Ficamos em SF10 com 125 kHz: pacote cheio em ~1,2 s e leitura da estação em ~0,45 s.

**Por que 125 kHz, se a Anatel pede 500?** O projeto começou em 500 kHz justamente pela regra da Anatel (largura ≥ 500 kHz dispensa o salto de frequência). Para o teste de alcance passamos a 125 kHz, que dá +6 dB de sensibilidade. Sabemos que, sem salto, esse ajuste não seria certificável; voltar a 500 kHz é só mudar a configuração.

**Quanto o alcance aumentou?** O orçamento de enlace subiu de cerca de 128 para 154 dB (+26 dB): potência de 2 para 22 dBm e sensibilidade de −126 para −132 dBm. Em cidade isso equivale a algo como 5 a 7 vezes a distância; em campo aberto, mais.

**Como vocês evitam que a mensagem fique circulando para sempre?** Com o TTL (7 saltos, decrementado a cada retransmissão) e a deduplicação pelo ID da mensagem.

**E se dois nós transmitirem ao mesmo tempo?** Atraso aleatório, escuta do canal (RSSI e CAD) e supressão de cópias. O que mesmo assim se perder é recuperado pelo NACK (blocos) e pelos reenvios periódicos, até o ACK chegar.

**Como sabem que a mensagem foi entregue?** O destinatário confirma; o nó dele espalha um ACK pela rede, e todos param de reenviar. No site, isso aparece como o estado "entregue" do comando.

**Onde está o MQTT?** Entre o nó de internet e a nuvem (EMQX Cloud), e entre a nuvem e o receptor, sempre com TLS na porta 8883 e um usuário por dispositivo.

**Onde estão o back end e o banco?** O back end é o receptor em Dart, num contêiner Docker numa EC2 da AWS. O banco é o Cloud Firestore (NoSQL). O receptor faz a ponte MQTT ↔ Firestore nos dois sentidos.

**Como o site manda um comando se ele não fala MQTT?** O site só escreve um documento em `comandos` no Firestore. O receptor lê os pendentes a cada 15 s e os envia pela rede. Isso mantém as credenciais do MQTT fora do navegador.

**O que impede alguém de mandar um comando perigoso pelo site?** Três barreiras: login com a conta em `/admins`; regras do Firestore que só aceitam textos da lista fechada; e o receptor, que confere a lista de novo antes de enviar.

**Qual criptografia vocês usam?** TLS em todos os enlaces de internet. Na rede LoRa, criptografia ponta a ponta opcional com X25519 (troca de chaves), BLAKE2b (derivação) e XChaCha20-Poly1305 (cifra autenticada). Nem os nós nem o servidor conseguem ler.

**E a segurança no hardware?** Não há senhas no firmware; cada nó tem uma conta MQTT própria e revogável; os dados guardados no cartão ficam cifrados; a lista de comandos é fechada; e há caixa e cuidados com a bateria. O Secure Boot e a criptografia da flash ficaram para produção, porque são irreversíveis.

**Que análise de dados vocês fazem?** Estatística descritiva, tendência por regressão linear, detecção de anomalia por escore z, perfil por hora do dia, tempo fora dos limites, correlação de Pearson e exportação CSV.

**O sensor mede lux?** Não: o valor é uma luminosidade relativa (%), a partir de um LDR num divisor de tensão. Para medir lux seria preciso calibrar ou usar um sensor digital (por exemplo, o BH1750).

**Quanto custou?** Cerca de R$ 730 em hardware (R$ 380 só nas duas Heltec). A nuvem é gratuita (EMQX e Firebase), e a AWS sai por cerca de US$ 0,03 por hora.

**O que aconteceria se a internet caísse?** A rede LoRa continua funcionando entre os nós, e as mensagens ficam guardadas até 72 h. Quando o nó de internet volta, elas atravessam no próximo reenvio. Na nuvem, se o servidor cair, qualquer instância do receptor pode assumir.

**Qual foi a maior dificuldade?**
- Testar uma rede de rádio sem muitas placas, resolvido com o simulador.
- A regulamentação, que levou à escolha inicial dos 500 kHz, e depois o equilíbrio entre alcance e velocidade (SF12 congestionou; ficamos em SF10/125 kHz).
- A mudança de versão da RadioLib.
- O cartão SD na placa SX1276, que ainda não funciona.

**Qual a inovação?** A estação não precisa de internet: os dados atravessam uma rede mesh própria, com entrega garantida e criptografia, até qualquer nó que tenha internet. E a mesma rede serve a pessoas, como aplicativo de mensagens.

# 20. Glossário

| Termo | Significado |
|---|---|
| ACK / NACK | confirmação de recebimento / pedido de reenvio do que faltou |
| ADC | conversor analógico-digital |
| AEAD | cifra que também autentica (detecta alteração) |
| BLE / GATT | Bluetooth de baixo consumo / modelo de serviços e características do BLE |
| Broker | servidor MQTT que recebe e distribui as mensagens |
| BW / SF / CR | largura de banda / fator de espalhamento / taxa de código do LoRa |
| CAD | detecção de atividade no canal (LoRa) |
| CSS | *Chirp Spread Spectrum*, a modulação do LoRa |
| DTN | rede tolerante a atrasos (guarda e repassa) |
| EC2 | máquina virtual da AWS |
| Flooding | cada nó retransmite uma vez toda mensagem nova |
| Firestore | banco NoSQL de documentos do Google |
| IDI | campo do tipo de pacote no protocolo |
| MQTT / QoS / TLS | protocolo publica/assina / nível de garantia de entrega / criptografia do transporte |
| TTL | número máximo de saltos restantes |
