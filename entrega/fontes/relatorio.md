---
topo:
- PUC Minas – Pontifícia Universidade Católica de Minas Gerais – Unidade Lourdes
- Curso de Engenharia de Computação – 7º período
- Internet das Coisas II – Prof. Júlio C. D. Conway
titulo: Rede LoRa de Mensagens Assíncronas com Estação de Monitoramento IoT
subtitulo: Relatório final do Trabalho Interdisciplinar
autores:
- Paulo Dimas (líder do grupo)
- Charles Santos de Souza Meira
- Rafael Vilaça
rodape:
- Belo Horizonte
- Dezembro de 2026
cabecalho: Rede LoRa – Relatório final – IoT II
---

[[SUMARIO]]

# 1. Introdução

A Internet das Coisas depende de conectividade. Em áreas rurais, em situações de desastre, em campi grandes ou em lugares sem cobertura de celular, essa conectividade não existe ou é cara. O rádio **LoRa** (*Long Range*) alcança quilômetros com uma potência muito baixa, mas transmite pouco: algumas centenas de bytes por pacote, poucas vezes por minuto.

Este trabalho constrói um sistema de IoT completo que usa essa limitação a seu favor. A base é uma **rede mesh descentralizada de mensagens assíncronas** sobre LoRa, sem depender de operadora. Cada **nó** (placas ESP32 com rádio LoRa) guarda e retransmite as mensagens até o destino. Os dispositivos dos usuários, como celulares, computadores e estações de sensores ESP32, conectam-se ao nó mais próximo por **Bluetooth Low Energy (BLE)**.

Sobre essa rede foi montada a aplicação de IoT pedida na disciplina, seguindo a arquitetura básica da apostila (dispositivo → nuvem → back end → banco de dados → front end e aplicativo):

- uma **estação de monitoramento** ESP32 com sensor de luminosidade, botão e display de 7 segmentos envia leituras pela rede LoRa;
- um **nó de internet** leva os pacotes por **MQTT com TLS** até um broker na nuvem (EMQX Cloud);
- um **back end** em Dart, rodando em Docker numa instância **AWS EC2**, recebe os pacotes e grava no banco **Cloud Firestore**. No sentido inverso, ele entrega à estação os comandos enviados pelos usuários;
- um **front end** web (Firebase Hosting) mostra os dados, a **análise de dados** do período e os alertas, e envia comandos à estação;
- um **aplicativo mobile** (Flutter, Android) faz a mesma visualização e o mesmo controle no celular.

A segurança aparece em todas as camadas:

- autenticação de usuários (Firebase Authentication e regras do Firestore);
- MQTT com TLS e uma conta por nó;
- criptografia ponta a ponta opcional (X25519 + XChaCha20-Poly1305);
- medidas de proteção do hardware (seção 5.4).

# 2. Objetivos

## 2.1 Objetivo geral

Projetar e implementar um sistema de IoT completo e seguro em que uma estação de sensores e atuadores, sem acesso direto à internet, envia dados e recebe comandos por uma rede LoRa descentralizada, com armazenamento em nuvem, análise de dados, site e aplicativo mobile para visualização e controle.

## 2.2 Objetivos específicos

1. Desenvolver o **firmware do nó LoRa** para duas plataformas: Heltec WiFi LoRa 32 V3 (ESP32-S3 + SX1262) e ESP32 + SX1276. O firmware recebe mensagens por BLE, retransmite por LoRa (*flooding* com escuta do canal), guarda as mensagens em memória não volátil e entrega ao destinatário.
2. Definir um **protocolo de pacotes** leve, compatível com os limites do LoRa e da regulamentação brasileira (915–928 MHz), com entrega confiável: CRC, pedido de blocos perdidos (NACK), confirmação de entrega (ACK) e reenvio.
3. Construir a **estação de monitoramento** ESP32 com um sensor de luminosidade (LDR), um botão (contador de eventos) e um display de 7 segmentos (atuador controlado pela nuvem).
4. Ligar a rede à nuvem por um **nó de internet** (Wi-Fi + MQTT/TLS) e um **broker MQTT** gerenciado.
5. Implementar o **back end** (receptor) que traduz entre a rede e o **banco de dados** (Firestore) nos dois sentidos: leituras e respostas de um lado, comandos do outro.
6. Implementar o **front end** (site) com login, gráficos, alertas por limite, **análise de dados** e envio de comandos.
7. Implementar o **aplicativo mobile** para visualizar os dados e enviar comandos.
8. Aplicar **autenticação e criptografia** em cada enlace e documentar a **segurança do hardware**.
9. Validar o sistema com **testes automatizados** no PC e testes com o hardware real.

# 3. Motivação

Os projetos de IoT costumam supor que o dispositivo tem Wi-Fi ou rede celular. Muitas aplicações reais não têm, por exemplo:

- sensores numa lavoura;
- monitoramento de um rio;
- uma comunidade isolada;
- um campus com áreas sem sinal;
- um cenário de emergência em que a infraestrutura caiu.

Soluções comerciais como LoRaWAN resolvem parte do problema, mas dependem de *gateways* e de um servidor de rede central.

A motivação do grupo foi mostrar que, com componentes baratos (placas ESP32 com LoRa custam menos de R$ 200), é possível montar uma **rede própria, sem infraestrutura central**, que:

- leva dados de sensores até a nuvem quando **algum** nó da rede tem internet;
- continua funcionando entre os nós quando a internet cai, guardando as mensagens até poder entregá-las;
- serve tanto a pessoas (aplicativo de mensagens) quanto a máquinas (estações de sensores), com o mesmo protocolo.

O trabalho também foi uma oportunidade de praticar o ciclo completo de um produto de IoT: eletrônica, firmware embarcado, protocolos de rede, segurança, nuvem, banco de dados, web, mobile, testes e trabalho em equipe com Scrum.

# 4. Visão geral da arquitetura

A Figura 1 mostra como cada bloco da arquitetura básica de IoT da apostila foi implementado.

![Arquitetura do sistema e correspondência com a arquitetura básica de IoT](fluxogramas/arquitetura.png)

| Bloco da arquitetura | Implementação | Onde roda |
|---|---|---|
| Dispositivo (sensores e atuadores) | Estação ESP32: LDR, botão, display de 7 segmentos, LED | bancada |
| Rede de campo | Nós LoRa (Heltec V3 e ESP32 + SX1276), protocolo próprio, BLE com os dispositivos | bancada / campo |
| Protocolo de comunicação em nuvem | MQTT 3.1.1 sobre TLS (porta 8883), uma conta por nó | nó de internet ↔ EMQX Cloud |
| Servidor em nuvem | EMQX Cloud (broker), AWS EC2 (back end e servidor de arquivos), Google Firebase (banco, autenticação e hospedagem) | nuvem |
| Back end | Receptor em Dart (Docker), regras de validação dos comandos | AWS EC2 t3.small, us-east-1 |
| Middleware e armazenamento | Cloud Firestore: estações, leituras, mensagens e comandos | Google Cloud |
| Análise de dados | Estatísticas, tendência, perfil por hora, tempo fora do limite, correlação e exportação CSV | site e aplicativo |
| Front end | Site em HTML/CSS/JavaScript (Firebase Hosting) | https://rede-lora.web.app |
| Aplicativo mobile | Flutter (Android): app da estação e app de mensagens da rede | celular / tablet |
| Autenticação e criptografia | Firebase Auth + regras; TLS no MQTT e no HTTPS; criptografia ponta a ponta opcional | todas as camadas |

**Caminho de uma leitura.**

1. A estação mede e monta o texto `cont=12;luz=83;disp=5`.
2. Ela envia o texto por BLE ao nó, endereçado à "central" (ID C0).
3. O nó espalha a mensagem pela rede LoRa.
4. O nó de internet publica a mensagem no tópico MQTT da rede.
5. O receptor, inscrito no tópico, remonta e grava a leitura no Firestore.
6. O receptor devolve a confirmação de entrega (ACK) à estação.
7. Site e aplicativo mostram a leitura em segundos.

**Caminho de um comando.**

1. O usuário clica em "Mostrar no display" no site ou no aplicativo.
2. É criado um documento na coleção `comandos` com estado *pendente*.
3. A cada 15 s, o receptor procura comandos pendentes.
4. O receptor valida o texto contra uma lista fechada e envia o comando pela rede (MQTT → nó de internet → LoRa → BLE).
5. O receptor atualiza o estado: *enviado* → *entregue* (ACK da estação) → *respondido* (resposta `ok display 7`).

# 5. Projeto de hardware

## 5.1 Componentes

| Função | Placa / componente | Características |
|---|---|---|
| Nó LoRa e nó de internet | 2 × Heltec WiFi LoRa 32 V3 | ESP32-S3, rádio SX1262, OLED 0,96", carregador de bateria Li-Po, Wi-Fi e BLE |
| Nó LoRa | 1 × placa ESP32 com rádio SX1276 | ESP32-D0WD, SX1276 915 MHz (PA_BOOST até 20 dBm) |
| Estação de monitoramento | 1 × ESP32 DevKit V1 | ESP32-D0WD, BLE, ADC de 12 bits |
| Sensor de luminosidade | LDR + resistor de 10 kΩ (divisor de tensão) | leitura no ADC1 (GPIO34), 0–100 % |
| Entrada de eventos | botão (*push button*) | GPIO23 com *pull-up* interno |
| Atuador | display de 7 segmentos, 1 dígito, catodo comum + resistor de 150 Ω | GPIO 13, 14, 27, 26, 25, 33, 32 |
| Armazenamento | módulo micro SD (Eletrogate H8-003) | `config.ini` e mensagens guardadas |
| Energia | bateria Li-Po 3,7 V 1000 mAh com proteção (PCM) | conector SH1.25 da Heltec |

## 5.2 Diagramas elétricos

Os diagramas abaixo foram gerados a partir dos pinos definidos no código: `estacao_botao_display.ino`, `firmware_no/include/pinos.h` e `firmware_no_esp32/src/pinos.h`. Os arquivos SVG, que podem ser ampliados sem perder qualidade, estão na pasta **Diagrama Elétrico**.

![Estação de monitoramento: ESP32, LDR, botão e display de 7 segmentos](diagramas/estacao.png)

**Sensor de luminosidade.** O LDR e o resistor de 10 kΩ formam um divisor de tensão entre 3,3 V e GND, com o ponto médio no GPIO34. Quanto mais luz, menor a resistência do LDR e maior a tensão no pino. O firmware lê 16 amostras com `analogReadMilliVolts` (atenuação de 11 dB), tira a média e converte para 0–100 %. Foi usado o GPIO34 porque ele pertence ao ADC1. O ADC2 do ESP32 não pode ser usado com o rádio ligado.

Nos testes, a leitura ficou em 14–20 % com a luz do ambiente, foi a **83 %** com o flash do celular sobre o sensor e caiu a **4 %** com o sensor tampado.

**Display.** Cada segmento (a…g) é ligado a um GPIO. O comum vai ao GND por um resistor de 150 Ω, que limita a corrente.

![Nó de internet: Heltec WiFi LoRa 32 V3 com cartão SD, bateria e antena](diagramas/no_internet_heltec.png)

![Nó LoRa: ESP32 com rádio SX1276 (cartão SD previsto no mesmo barramento SPI)](diagramas/no_esp32_sx1276.png)

## 5.3 Parâmetros do rádio e regulamentação

| Parâmetro | Valor | Motivo |
|---|---|---|
| Frequência | 917,0 MHz | dentro da faixa de 915–928 MHz permitida no Brasil para equipamentos de radiação restrita |
| Largura de banda | 125 kHz (antes 500 kHz) | +6 dB de sensibilidade; com menos de 500 kHz a Anatel exigiria salto de frequência (ver abaixo) |
| Fator de espalhamento / taxa de código | SF10 / 4/5 | equilíbrio entre alcance e tempo no ar (~1,2 s por pacote de 128 B; uma leitura da estação ~0,45 s) |
| Palavra de sincronismo | 0x12 | rede privada (o LoRaWAN usa 0x34) |
| Potência | 22 dBm nas Heltec (SX1262) e 20 dBm nas SX1276, o máximo de cada chip (antes 2 dBm, de bancada) | sempre com antena ligada |
| CRC | ligado | pacote corrompido é descartado pelo próprio rádio |

**Evolução dos parâmetros.** O projeto começou em **500 kHz / SF10 / 2 dBm**, ajuste que atende a regra da Anatel sem salto de frequência (Ato nº 14.448/2017: largura ≥ 500 kHz) e serve para a bancada. Para aumentar a distância de transmissão, o grupo testou o ajuste de alcance máximo, **125 kHz / SF12 / 22 dBm** (+31 dB de orçamento de enlace), mas cada mensagem passou a ocupar o canal por cerca de 3 s; com vários celulares conectados e os reenvios automáticos, o canal congestionou e as entregas atrasaram. O ajuste adotado foi **125 kHz / SF10 / potência máxima**: sensibilidade de cerca de −132 dBm (antes −126 dBm) e orçamento de enlace cerca de **26 dB maior** que o original, o que corresponde a algo como 5 a 7 vezes a distância em área urbana, com mensagens 4 vezes mais rápidas que em SF12. Todas as mudanças foram feitas pela configuração dos nós (`config+` pela serial), sem alterar o firmware. Com 125 kHz e sem salto, o equipamento não seria certificável pela norma atual: é um ajuste de teste de alcance, e voltar a 500 kHz é só mudar a configuração.

As placas com SX1262 (Heltec) e SX1276 conversam entre si com os mesmos parâmetros, o que foi verificado com hardware (seção 8). Todos os nós da rede precisam ter a mesma frequência, largura de banda, SF e palavra de sincronismo.

## 5.4 Segurança no hardware

A apostila pede proteção dos dispositivos contra acesso físico e violações. A análise partiu da pergunta: *o que alguém com a placa na mão consegue fazer, e o que o projeto faz para limitar o dano?*

| Ameaça (acesso físico) | Medida adotada no projeto |
|---|---|
| Ler a memória flash e extrair segredos do firmware | Nenhuma senha está fixa no código: a senha Wi-Fi e a senha MQTT do nó ficam no `config.ini` (cartão SD ou memória interna), e **cada nó tem a própria conta MQTT**. Se um nó for roubado, apaga-se só aquela conta no broker, e os outros continuam funcionando. |
| Ler o cartão SD do nó | O cartão guarda mensagens em trânsito. Com o nível 1 de segurança, o conteúdo é cifrado ponta a ponta (XChaCha20-Poly1305): **o nó nunca tem a chave**, então o cartão só expõe bytes cifrados. |
| Gravar um firmware falso no nó | O nó não tem acesso ao banco de dados nem à chave do Firebase: ele só fala MQTT no tópico da sua rede (ACL por usuário no broker). Um nó adulterado pode descartar mensagens, mas não ler as cifradas nem forjar remetentes do nível 1, porque a chave do remetente entra na autenticação. |
| Usar a estação para mandar comandos ao sistema | A estação só envia leituras e respostas. Os comandos vêm do receptor, que aceita **apenas uma lista fechada** (`ler`, `status`, `led on/off`, `intervalo N`, `display N`, `zerar`), validada também pelas regras do Firestore. |
| Porta USB/serial exposta | Os comandos de configuração pela serial (`config+`, `reiniciar`) exigem acesso físico e não mostram senhas. Na montagem final, a placa fica dentro da caixa impressa em 3D, com a USB acessível só para carga. |
| Curto ou inversão da bateria | Bateria com circuito de proteção (PCM). Polaridade conferida com multímetro antes de ligar. Proibido ligar a bateria nos pinos 3V3/5V (documentado em `docs/bateria_heltec.md`). |
| Interferência ou injeção pelo rádio | CRC do LoRa, deduplicação por identificador da mensagem, TTL limitando a retransmissão e criptografia autenticada no nível 1. Pacotes adulterados falham na verificação do MAC. |
| Servidor exposto na internet | Na EC2 só as portas 22 (SSH com chave), 80 e 443 ficam abertas. A API interna (8090) foi fechada, e o tráfego passa pelo Caddy com certificado Let's Encrypt (HTTPS). As chaves ficam fora do git, com `chmod 600`. |

**O que ficou de fora, e por quê.** O ESP32 tem *Secure Boot* e *Flash Encryption*, que impedem gravar firmware não assinado e ler a flash. Eles não foram ativados porque **são irreversíveis**: queimam fusíveis eFuse, e um erro inutiliza a placa. Isso não combina com placas de desenvolvimento ainda em fase de testes. Ficam registrados como o próximo passo para uma versão de produção, junto com a desativação do JTAG e do *download mode* da UART.

# 6. Projeto de software

## 6.1 Visão geral dos programas

| Programa | Pasta | Linguagem | Função |
|---|---|---|---|
| Firmware do nó (Heltec V3) | `firmware_no/` | C++ (Arduino/PlatformIO, FreeRTOS) | rede mesh LoRa, BLE, cartão SD, nó de internet (Wi-Fi + MQTT/TLS) |
| Firmware do nó (ESP32 + SX1276) | `firmware_no_esp32/` | C++ | o mesmo núcleo com outro driver de rádio |
| Biblioteca do dispositivo | `arduino/RedeLoRa/` | C++ | protocolo, fragmentação, compressão e cliente BLE para ESP32 |
| Estação de monitoramento | `arduino/RedeLoRa/examples/estacao_botao_display/` | C++ | sensor, botão, display, comandos |
| Back end (receptor) | `servidor/receptor/` | Dart (Docker) | MQTT ↔ Firestore, comandos com confirmação |
| Servidor de arquivos | `servidor/ipfs/`, `servidor/anunciador/` | Python, Docker, IPFS | arquivos grandes (a rede LoRa leva só o endereço) |
| Front end | `site/` | HTML, CSS, JavaScript (módulos ES) | painel, gráficos, análise de dados, comandos |
| Aplicativo da estação | `flutter/estacao_app/` | Dart / Flutter | visualização, análise e comandos no celular |
| Aplicativo de mensagens | `flutter/rede_lora_v2/` + biblioteca `flutter/rede_lora/` | Dart / Flutter | mensagens individuais e em grupo pela rede LoRa |

## 6.2 Firmware da estação

![Fluxograma do firmware da estação](fluxogramas/estacao.png)

Funcionalidades:

- **Contador de eventos:** cada clique soma 1, com filtro de 40 ms contra trepidação. O valor fica salvo na flash (`Preferences`) e sobrevive a reinícios.
- **Sensor de luz:** manda uma leitura quando a luminosidade muda 10 pontos ou mais (no máximo uma a cada 5 s) e também a cada 60 s.
- **Formato da leitura:** `cont=<n>;luz=<%>;disp=<d>`. É um formato chave=valor que o receptor e o site entendem sem configuração; variáveis novas aparecem sozinhas no painel.
- **Fila de envio:** até 20 leituras, com no máximo uma mensagem a cada 2 s. Se o nó estiver desconectado, as leituras esperam na fila.
- **Conexão a qualquer nó:** a estação se conecta por BLE ao primeiro nó da rede que encontrar e, se perder a conexão, tenta de novo a cada 15 s. Os dados chegam à internet pelo rádio, através de qualquer nó de internet ao alcance. (Na primeira versão ela só aceitava o nó RL-E514; a mudança veio de um teste em que esse nó estava fora do alcance do Bluetooth.)
- **Comandos aceitos:** `display <0-9>`, `zerar`, `ler`, `led on/off`, `intervalo <s>` e `status`. Cada um é respondido com `ok ...`.

## 6.3 Firmware do nó LoRa

![Fluxograma do firmware do nó](fluxogramas/no.png)

A lógica do nó fica numa biblioteca independente do hardware (`lib/nucleo`), que conversa com o rádio, o BLE e o MQTT por interfaces. Assim o **mesmo código** roda na Heltec, na placa com SX1276 e num **simulador de rede no PC**, onde é testado automaticamente. As principais funcionalidades são:

- **Flooding:** cada mensagem nova é retransmitida uma vez, com TTL decrescente. Antes de transmitir, o nó espera um atraso aleatório e escuta o canal (CAD).
- **Mensagens longas:** são divididas em blocos. O destino pede os blocos que faltam (NACK), e a confirmação de entrega (ACK) volta pela rede para que os outros nós parem de reenviar.
- **Armazenamento:** as mensagens ficam guardadas até a entrega. O nó registra os usuários conectados por BLE, troca resumos com os vizinhos ao se reencontrarem, reenvia as pendentes e descarta as expiradas.
- **Nó de internet:** uma tarefa separada do FreeRTOS cuida do Wi-Fi e do MQTT/TLS e liga regiões distantes da rede pela internet.
- **Configuração:** por arquivo `config.ini` (cartão SD ou memória interna) e por comandos na serial.

## 6.4 Back end (receptor)

![Fluxograma do receptor (back end)](fluxogramas/receptor.png)

O receptor é um programa Dart compilado e empacotado em Docker. Ele roda numa instância **AWS EC2** (t3.small, Ubuntu 24.04) com IP fixo. Ele:

- conecta ao EMQX Cloud por MQTT/TLS e ao Firestore com uma conta de serviço (OAuth 2.0);
- remonta e, quando cifrada, decifra cada mensagem. Leituras no formato chave=valor vão para `estacoes/{id}/leituras`, e o último valor também fica em `estacoes/{id}`. Os demais textos vão para `estacoes/{id}/mensagens`;
- a cada 15 s, procura comandos pendentes e os envia. Antes, confere o texto contra a lista de comandos permitidos. Depois acompanha a confirmação e a resposta, e retoma após um reinício os comandos que estavam a caminho;
- tem 25 testes automatizados (`dart test`).

## 6.5 Front end (site)

![Fluxograma do site (front end)](fluxogramas/site.png)

O site (https://rede-lora.web.app) é estático, em HTML, CSS e JavaScript sem *framework*, hospedado no Firebase Hosting. O acesso exige login (Firebase Authentication), e as **regras do Firestore** só liberam leitura a contas cadastradas em `/admins`. O site oferece:

- painel com indicadores, estado de cada estação (ativa, sem sinal, alerta) e alertas quando um valor sai dos limites configurados;
- gráficos interativos por variável, filtrando por período (6 h, 24 h, 7 dias, 30 dias) e por estação;
- **análise de dados** (seção 6.7) e **exportação CSV**;
- configuração da estação (nome e limites de alerta) e envio de comandos, com o estado de cada comando em tempo real;
- tema claro e escuro, layout para celular e um modo de demonstração (`?demo`).

## 6.6 Aplicativo mobile

![Fluxograma do aplicativo mobile da estação](fluxogramas/app.png)

O aplicativo da estação (Flutter, Android) usa **a mesma conta, o mesmo banco e as mesmas regras do site**. Ele acessa o Firebase pelas APIs REST (Identity Toolkit e Firestore), sem o SDK nativo, o que deixa o APK pequeno (18 MB). Funcionalidades:

- login com e-mail e senha, com a sessão guardada no aparelho (o *token* é renovado automaticamente);
- valores atuais da estação em destaque (cliques, luminosidade, número no display) e indicação de estação ativa ou sem sinal;
- botões de comando: número do display, zerar contagem (com confirmação), ler agora, LED, status. Cada comando mostra seu estado (na fila → enviado → entregue → respondido);
- análise do período (1 h, 6 h, 24 h, 7 dias): mínimo, máximo, média, desvio-padrão, tendência e um minigráfico por variável;
- atualização automática a cada 5 s e ao puxar a tela para baixo.

O grupo também desenvolveu o **aplicativo de mensagens** da rede (`flutter/rede_lora_v2`). Ele conecta o celular a um nó por BLE e troca mensagens individuais e em grupo, com criptografia ponta a ponta, código de contato por QR e envio de arquivos.

## 6.7 Análise de dados

A análise é feita no navegador e no aplicativo, sobre as leituras do período já baixadas para os gráficos, sem custo extra de leituras no banco. O código do site está em `site/public/analise.js`, com 7 testes (`node --test site/tool/analise.test.mjs`). Para cada variável:

| Indicador | Como é calculado | Para que serve |
|---|---|---|
| Mínimo e máximo, com horário | varredura das leituras | quando ocorreram os extremos |
| Média, mediana e desvio-padrão amostral | estatística descritiva | nível típico e dispersão |
| Tendência (unidades por hora) | regressão linear por mínimos quadrados (valor × tempo) | "subindo", "caindo" ou "estável" (limiar de 5 % da faixa) |
| Anomalia do último valor | escore z: (último − média) / desvio | alerta quando o último valor está a 2 desvios ou mais da média |
| Perfil por hora do dia | média das leituras de cada hora (0–23 h) | horário de pico e de vale (ex.: luminosidade) |
| Tempo fora do limite | soma do tempo entre leituras fora dos limites (cada leitura vale no máximo 15 min) | porcentagem do tempo em alerta e número de eventos |
| Correlação | coeficiente de Pearson entre pares de variáveis da mesma leitura | relação entre variáveis (fraca/moderada/forte, positiva/negativa) |

Com esses números, o site escreve **frases automáticas**, como "Luminosidade está caindo (−12 %/h)", "Último valor de Temperatura está fora do normal do período" ou "Umidade: maior média às 16h". O botão **Exportar CSV** baixa as leituras do período em formato que o Excel em português abre direto (separador `;`, vírgula decimal), para análises mais profundas.

## 6.8 Linguagens utilizadas e justificativa

| Linguagem / tecnologia | Onde | Justificativa |
|---|---|---|
| **C++ (Arduino + PlatformIO, FreeRTOS)** | firmware dos nós e da estação | Linguagem nativa do ESP32, com controle fino de memória e tempo (interrupções do rádio, tarefas do FreeRTOS). As bibliotecas do rádio (RadioLib) e do BLE (NimBLE) existem nela. O PlatformIO permite compilar o mesmo núcleo para o PC e rodar os testes sem hardware. |
| **Dart** | back end (receptor) e biblioteca do aplicativo | É a mesma linguagem do Flutter, então o protocolo e a criptografia foram escritos **uma vez** e usados no app e no servidor. Compila para um executável nativo pequeno, que roda num contêiner de ~150 MB. |
| **Flutter** | aplicativos mobile | Um código para Android, Linux e iOS, com interface nativa. Tem bom suporte a BLE e a HTTP, e permitiu testar a lógica no PC antes de ir para o celular. |
| **JavaScript (módulos ES), HTML e CSS** | site | Sem *framework* e sem etapa de compilação: o site é estático, carrega rápido e é publicado direto no Firebase Hosting. O SDK do Firebase para web dá login e atualização em tempo real. |
| **Python** | servidor de arquivos (API do IPFS), geração de diagramas | Rapidez de desenvolvimento para serviços pequenos e scripts. |
| **MQTT** | nó de internet ↔ nuvem ↔ receptor | Protocolo recomendado pela disciplina. Leve, com publicação e assinatura, sessões persistentes e suporte a TLS e controle de acesso por usuário. |
| **Docker e Docker Compose** | servidores na AWS | O mesmo ambiente no notebook e na nuvem; a implantação é um script (`servidor/aws/implantar.sh`). |

# 7. Custo do projeto

Valores pagos pelo grupo (notas de compra), com frete e importação incluídos.

| Item comprado para o projeto | Qtd. | Preço unitário (R$) | Total (R$) |
|---|---|---|---|
| Heltec WiFi LoRa 32 V3 (ESP32-S3 + SX1262, com antena), com importação | 2 | 125,34 | 250,68 |
| Bateria Li-Po 3,7 V 1000 mAh com proteção (PCM) | 2 | 59,90 | 119,80 |
| Cartão micro SD (kit com 4) | 1 kit | 107,90 | 107,90 |
| Módulo micro SD Eletrogate H8-003 | 4 | 4,50 | 18,00 |
| **Total de hardware comprado** | | | **496,38** |

Material que o grupo já tinha e foi reaproveitado (sem custo para o projeto): 2 placas ESP32 com rádio LoRa SX1276 915 MHz (nós RL-1E88 e RL-74B0), 1 ESP32 DevKit V1 (estação), display de 7 segmentos de catodo comum, botão, LDR, resistores de 150 Ω e 10 kΩ, protoboard, jumpers e o cabinho com conector SH1.25 da bateria.

| Serviço em nuvem | Plano | Custo |
|---|---|---|
| EMQX Cloud Serverless (broker MQTT) | gratuito: 1 milhão de minutos de sessão e 1 GB de tráfego por mês | R$ 0,00 |
| Google Firebase (Firestore, Authentication, Hosting) | Spark (gratuito) | R$ 0,00 |
| AWS EC2 t3.small + IP elástico + 20 GB de disco (us-east-1) | sob demanda, cerca de US$ 0,03 por hora | ~US$ 2 nos dias de demonstração (~R$ 12) |

**Custo total do projeto: cerca de R$ 508** (R$ 496,38 de hardware e cerca de R$ 12 de servidor AWS), dos quais R$ 250,68 são as duas Heltec.

Para uma instalação real, o custo por estação adicional é pequeno: uma estação com ESP32 e sensores sai por cerca de R$ 50 (o ESP32 DevKit custava R$ 39,36 em anúncio de 13/12/2026), e cada nó extra da rede por cerca de R$ 125 (Heltec importada) mais a bateria, de R$ 59,90. Os serviços de nuvem continuam gratuitos até dezenas de dispositivos, já que o plano do EMQX mantém cerca de 23 conexões ligadas o mês inteiro. Só o servidor AWS teria custo contínuo, de cerca de US$ 17/mês, e pode ser trocado por uma instância menor.

**Energia.** Cada nó fica ligado o tempo todo (rádio em recepção e Bluetooth) e consome cerca de 0,5 W; o nó de internet, com Wi-Fi, cerca de 0,75 W, e a estação cerca de 0,6 W (estimativas a partir dos datasheets). Com a tarifa residencial da Cemig de cerca de R$ 1,18/kWh, cada nó gasta de R$ 0,42 a R$ 0,64 por mês, e a rede inteira do projeto (5 dispositivos, 2,95 W) cerca de **R$ 2,51 por mês** (R$ 30 por ano). Na bateria de 1000 mAh, um nó Heltec dura cerca de 9 h (6 h no modo internet); o display mostra a carga e o tempo restante. O cálculo completo está em `docs/energia.md`.

# 8. Testes e resultados

| Teste | Resultado |
|---|---|
| Protocolo, criptografia e rede simulada (C++, `pio test -e native`) | 50 de 50 |
| Biblioteca Dart (protocolo, criptografia, arquivos) | 48 de 48 |
| Receptor (back end, `dart test`) | 25 de 25 |
| Análise de dados do site (`node --test`) | 7 de 7 |
| Aplicativo da estação (análise e conversão de dados) | 4 de 4 + teste de integração com o Firebase real |
| Segurança do servidor MQTT (anônimo e senha errada recusados, TLS, ACL) | 7 de 7 |
| Servidor de arquivos (IPFS) na AWS | 12 de 12 |
| Rede com hardware: 2 nós + notebook por BLE (mensagens curtas e longas, ACK, grupos, cifradas) | 16 de 16, nos dois sentidos, incluindo entre SX1262 e SX1276 |
| Nó de internet com Wi-Fi real e nós isolados no rádio (tudo pela internet) | 16 de 16 |
| Estação → nuvem: leitura chega ao Firestore e ao site | em segundos; ACK devolvido à estação |
| Comando do site → display da estação (`display 7`) | entregue em ~9 s, resposta `ok display 7` |
| Comando do aplicativo → estação (`display 3`) | entregue e respondido `ok display 3` |
| Botão "Zerar contagem" | `cont` foi de 12 para 0 em ~10 s |
| Sensor de luz com flash e sensor tampado | 83 % e 4 % (ambiente: 14–20 %) |
| Rede com 4 nós (Heltec E514 e AEA4 em modo internet; ESP32 + SX1276 1E88 e 74B0) | os nós se reconhecem como vizinhos e repassam mensagens e ACKs; celulares do grupo trocaram mensagens com entrega confirmada em 2–3 s |
| Ajuste de alcance (125 kHz, SF12, 20–22 dBm) | funcionou, mas ~3 s por mensagem congestionaram o canal; adotado SF10 (seção 5.3) |
| Estação ligada a um nó sem internet (1E88) | leituras e comandos (`display 5`) atravessaram o rádio até o nó de internet; comandos que esperavam na fila foram entregues ao reconectar |

**Falha observada e contornada.** Em 13/12/2026, a instância da AWS parou de responder. A estação continuou enviando, mas sem confirmação ("entregues 0"). O mesmo receptor foi ligado no computador do grupo como reserva, e o sistema voltou na hora, porque o estado dos comandos fica no Firestore, e não no servidor. O episódio mostrou o valor da arquitetura desacoplada pelo broker MQTT, em que qualquer instância do receptor pode assumir.

**Limitações conhecidas.**

- O cartão SD do nó ESP32 + SX1276 não respondeu; o nó funciona sem ele, usando a memória interna.
- Não houve medição de alcance em campo; o ganho de alcance da seção 5.3 é calculado pelo orçamento de enlace. Redes com muitos saltos foram testadas no simulador.
- Os nós guardam as mensagens só na memória enquanto não há cartão SD: um reinício apaga as mensagens pendentes daquele nó (as outras cópias na rede continuam).
- O sensor de temperatura e umidade previsto (DHT22) foi substituído pelo LDR na estação de demonstração.

**Fotos da montagem.** As fotos abaixo, de 14/12/2026, mostram o sistema funcionando. Os originais estão na pasta *Vídeo&Fotos*.

![Nó Heltec WiFi LoRa 32 V3 com antena, bateria LiPo e módulo de cartão SD](fotos/01_no_heltec_1.jpg){w=13cm}

![Display do nó AEA4: ligado ao broker MQTT, vizinho E514 a −30 dB e bateria em 60 % carregando pela USB](fotos/02_no_heltec_2.jpg){w=13cm}

![Estação de monitoramento: ESP32, botão, LDR e display de 7 segmentos mostrando 4](fotos/07_estacao_display_4.jpg){w=13cm}

![A mesma estação depois do comando "display 7", enviado pelo aplicativo e entregue pela rede LoRa](fotos/08_estacao_display_7.jpg){w=13cm}

![App da estação no tablet: última leitura, comandos, análise do período e últimas leituras](fotos/09_app_estacao.png){w=7cm}

![App de mensagens no celular: feed público com foto e vídeo recebidos pela rede LoRa](fotos/10_app_feed_celular.png){w=6cm}

![App de mensagens no tablet: post com foto recebido pela rede](fotos/11_app_feed_tablet_foto.png){w=7cm}

![Vídeo do feed reproduzido no tablet depois de baixado do servidor de arquivos](fotos/12_app_feed_tablet_video.png){w=7cm}

# 9. Conclusão

O trabalho implementou todos os blocos da arquitetura básica de IoT pedida na disciplina:

- um dispositivo com sensor e atuadores;
- comunicação em nuvem por MQTT com TLS;
- servidor em nuvem (AWS, EMQX e Firebase);
- back end que liga o MQTT ao banco de dados;
- front end e aplicativo mobile que visualizam os dados e enviam comandos;
- análise de dados;
- autenticação e criptografia em todas as camadas;
- uma análise de segurança do hardware.

O ponto de originalidade é que a estação **não precisa de internet**: seus dados e comandos atravessam uma **rede LoRa mesh própria**, construída do zero pelo grupo, até o primeiro nó que tiver internet. A mesma rede também serve a pessoas, como sistema de mensagens com criptografia ponta a ponta.

As principais lições foram:

- **Separar a lógica do hardware.** O núcleo do nó roda no PC, o que permitiu testar a rede inteira num simulador antes de gravar as placas, e trocar o rádio SX1262 pelo SX1276 mudando só o *driver*.
- **Desacoplar pelo broker MQTT.** Quando o servidor da AWS caiu, outro receptor assumiu sem mudar nada nos dispositivos.
- **Usar uma lista fechada de comandos.** Validada no banco e no back end, ela impede que a interface web vire uma porta para comandos arbitrários.
- **Alcance tem preço.** O ajuste de alcance máximo do LoRa (SF12) multiplica o tempo no ar; numa rede mesh com reenvios automáticos isso congestiona o canal. O equilíbrio escolhido (SF10 com 125 kHz e potência máxima) ganhou alcance sem perder a fluidez.
- **Planejar a segurança física com cuidado.** O *Secure Boot* e a criptografia da flash do ESP32 são irreversíveis e precisam de planejamento antes de um lote de produção.

**Trabalhos futuros:**

- ativar *Secure Boot* e *Flash Encryption* em placas de produção;
- testar o alcance em campo com vários saltos;
- usar sensores de temperatura, umidade e qualidade do ar;
- enviar notificações *push* no aplicativo quando houver alerta;
- fazer análises de séries longas no servidor (médias horárias pré-calculadas).

# 10. Anexos

- **Listagem dos programas:** pasta *Listagem dos Programas* (PDF com o código-fonte de todos os programas desenvolvidos pelo grupo). O código completo também está no repositório GitHub do grupo.
- **Diagramas elétricos:** pasta *Diagrama Elétrico* (SVG e PNG).
- **Fluxogramas:** incluídos neste relatório e, em alta resolução, na pasta *Relatório*.
- **Metodologia ágil:** pasta *Metodologia Ágil (SCRUM)*.
- **Vídeo e fotos:** pasta *Vídeo&Fotos*.
- **Documentação técnica de apoio** (no repositório, pasta `docs/`):
  - especificação do protocolo;
  - criptografia;
  - configuração;
  - testes;
  - integração com a AWS;
  - montagem da bateria.
