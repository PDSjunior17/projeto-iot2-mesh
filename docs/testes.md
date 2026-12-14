# Testes

Os números da seção 1 foram obtidos rodando os comandos indicados em
2026-11-13. Os resultados com hardware têm a data em que foram feitos. Quando
um número mudar, rode o comando de novo e atualize esta página.

## 1. Como rodar tudo

| O quê | Comando | Resultado em 2026-11-13 |
|---|---|---|
| Protocolo, criptografia, rede simulada e exemplo ESP32 (C++) | `cd firmware_no && pio test -e native` | 50 de 50 |
| Biblioteca Dart (protocolo, criptografia, arquivos) | `cd flutter/rede_lora && flutter test` | 48 de 48 |
| Aplicativo (serviço e telas, sem hardware) | `cd flutter/rede_lora/example && flutter test` | 15 de 19 (ver nota na seção 2.3) |
| Servidor MQTT (segurança) | `cd servidor/mqtt && docker compose up -d && ./testar.sh` | 7 de 7 |
| Servidor IPFS | `cd servidor/ipfs && docker compose up -d --build && ./testar.sh` | 12 de 12 |
| IPFS ponta a ponta (Dart + servidor real) | `dart run tool/teste_ipfs.dart http://localhost:8090 <token>` | 5 de 5 (2026-11-14) |
| Firmware do nó e exemplos ESP32 | `pio run -e no_lora`; `pio run -e firmware_usuario` | compilam |

Os testes de hardware (seção 3) precisam das placas ligadas e não rodam no PC.

Os testes do PC rodam sem hardware. Os servidores precisam estar no ar
(`docker compose up -d`) antes do `testar.sh`; o script cria usuários de teste
no próprio servidor.

## 2. Testes no PC

### 2.1 Protocolo e criptografia — C++

```bash
cd firmware_no && pio test -e native
```

Vetores válidos e inválidos, NACK em bitmap, fragmentação (0 B a 30 855 B, fora
de ordem e com duplicatas), compressão (ida e volta conferida com a zlib do
sistema) e criptografia nível 1 (vetores gerados pela libsodium).

### 2.2 Protocolo e criptografia — Dart

```bash
cd flutter/rede_lora && flutter test
```

Os mesmos vetores (`test_vectors/vetores.json`), fragmentação, compressão
(inclusive leitura de deflate cru gerado pela zlib) e criptografia.

Se mudar o formato: edite `tools/gerar_vetores.py`, rode
`python3 tools/gerar_vetores.py` e rode os dois testes.

### 2.3 Aplicativo de mensagens

```bash
cd flutter/rede_lora/example && flutter test
```

Dezenove testes: 13 de serviço e fluxo (`test/app_test.dart`) e 6 de telas
(`test/imagens_test.dart`), que comparam as telas com as imagens de
`docs/imagens/`.

**Nota (2026-11-13):** 4 das 6 comparações de imagem falham neste computador,
com diferença de 0,02% a 0,05% dos pixels (`app_conversas.png`,
`app_conversa.png`, `app_conversa_escuro.png`, `app_grupo.png`). As fontes vêm
do cache do Flutter instalado aqui, e a diferença costuma ser de renderização,
não de código. As imagens **não foram regeneradas**: regerar com
`flutter test test/imagens_test.dart --update-goldens` só se a tela tiver
mudado de propósito, e no mesmo computador que gerou as imagens originais.

### 2.4 Rede simulada

```bash
cd firmware_no && pio test -e native            # inclui o simulador
SIM_SO=internet SIM_LOG=1 .pio/build/native/program   # um cenário, com o log de cada nó
```

`lib/simulador` roda **a mesma lógica do firmware** (`lib/nucleo`) e do
dispositivo de usuário (`cliente_nucleo` da biblioteca Arduino). Só o que é
hardware é simulado: rádio (alcance entre pares de nós, tempo no ar pela
fórmula do LoRa, colisões, meio-duplex, perdas aleatórias), BLE, cartão SD e
a internet. O relógio é virtual: 7 dias de rede passam em ~2 s.

| Cenário | O que valida |
|---|---|
| dois nós, curta + ACK | caminho básico; depois de entregue só sobram os anúncios de presença |
| longa com 15% de perda | NACK e resposta até completar 3000 B |
| 6 nós em linha | **múltiplos saltos** (5), curta e longa, ACK volta e limpa o caminho |
| 10 nós em linha | o TTL 7 limita o alcance |
| losango com nós escondidos | caminhos redundantes sem duplicar, colisões recuperadas |
| destinatário offline 3 h | guardar e entregar ao conectar, `REGISTRADO` com pendentes |
| afastar e aproximar | o defeito de campo: presença → reenvio antecipado em menos de 45 s |
| ACK perdido | o remetente recebe a confirmação quando o enlace volta |
| sem eco | pacote perdido no primeiro salto: a origem repete em ~12 s; com eco ou sozinha, não repete |
| resumo: só o que falta | 5 mensagens em comum não voltam ao ar; cada nó manda a única que o outro não tem |
| resumo como ACK, rede parada | ACK perdido sem perder o vizinho: a conferência periódica avisa a entrega |
| resumo em partes | 70 mensagens (3 pacotes de resumo); depois de iguais, nada é retransmitido |
| grupo em 3 nós | membros no mesmo nó e em outros, sem eco, sem repetir, quem chega depois recebe |
| 3 conexões BLE | limite, entrega separada, mensagem local sem rádio |
| BLE travado | a conexão é derrubada e a mensagem continua guardada |
| regras do BLE | mensagem para si mesmo; dispositivo que não confirma |
| nível 1 (3 cenários) | cifrada por 3 nós que só veem bytes cifrados; intruso com ID clonado; remetente sem chave; grupo privado |
| cartão SD (3 cenários) | desligar/ligar, mensagem incompleta, `.tmp`, arquivo cortado, cartão com defeito |
| `config.ini` (4 cenários) | arquivo válido muda o nó; inválido usa padrões e avisa; gerar e ler de volta; modelo do repositório em dia |
| 72 horas | reenvios em 2/12/42 min e a cada 2 h; expiração da pendente |
| 7 dias + virada do `millis()` | registro de entregue; relógio dá a volta em 49,7 dias no meio do teste |
| tabela cheia | erro 3 ao remetente; entregues saem antes das pendentes |
| nó de internet (2 cenários) | duas regiões sem rádio entre si; ACK volta; servidor fora do ar; redes separadas |

O simulador achou quatro defeitos que a bancada de 2 nós não mostrava, todos
corrigidos: anúncio de presença sem atraso aleatório, manutenção de 1 s em
fase entre os nós, e nós que ouviam o mesmo pacote saindo juntos do silêncio
de 500 ms (colisão certa quando não se ouvem). O quarto: pacotes de controle
esperavam atrás de dezenas de mensagens na fila de transmissão e chegavam
com informação velha; agora passam à frente dos dados.

### 2.5 Aplicação de exemplo no simulador

```bash
cd firmware_no && pio test -e native -f test_exemplo_estacao
```

A classe `Estacao` do exemplo `estacao_sensor` (a mesma que vai para o ESP32)
ligada a 3 nós simulados — 6 cenários (ver [bibliotecas](bibliotecas.md)). O
teste achou uma falha no próprio exemplo: comando em claro com o ID da central
forjado era aceito mesmo com a criptografia ligada. Corrigido na biblioteca
(`exigirCriptografia` agora também descarta o que chega sem cifra).

### 2.6 Servidores

```bash
cd servidor/mqtt && docker compose up -d && ./testar.sh   # 7 de 7
cd servidor/ipfs && docker compose up -d --build && ./testar.sh   # 12 de 12
```

- **MQTT**: anônimo e senha errada são recusados; certificado de outra
  autoridade é recusado; o nó da mesma rede recebe a mensagem; quem é de
  outra rede não recebe nem publica.
- **IPFS**: token obrigatório; envio devolve o CID; download pelo multihash e
  pelo CID devolve os mesmos bytes; limite de tamanho (413); arquivo vazio
  (400); arquivo fixado (pin); CID desconhecido e identificador inválido (404).

## 3. Testes com hardware

### 3.1 Biblioteca Dart com BLE real — 2 nós + notebook

```bash
cd flutter/rede_lora/example
flutter run -d linux -t lib/teste_ble.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514
```

O notebook faz dois usuários ao mesmo tempo: A1 ligado ao nó A e B2 ligado ao
nó B. O app fecha com código 0 se tudo passar.

| Etapa | Verifica |
|---|---|
| A envia curta e longa (2930 B) a B2, que está desconectado | registro, compressão, blocos, evento "aceita" |
| após 45 s, B conecta no nó B | entrega das guardadas por BLE, remontagem, descompressão |
| ACK volta ao nó A | evento "entregue" em A |
| B responde | entrega ao vivo para A conectado |
| B entra no grupo 47, A manda ao grupo | flag de grupo, entrega a membro em outro nó |

Resultados:
- 2026-10-26 (Linux, BlueZ 5.87): **3 de 3 rodadas sem falha**.
- 2026-11-14, firmware com criptografia nível 1: **16 de 16** (as 9 do nível 0 e 7 de criptografia).
- 2026-11-16, os dois nós em modo internet e sem se ouvirem pelo rádio: **16 de 16** (seção 4.1).
- 2026-12-13, nó novo ESP32 + SX1276 (`firmware_no_esp32`, `RL-1E88`, sem cartão SD)
  com a Heltec `RL-E514`, só pelo rádio (917 MHz, SF10, BW 500, 2 dBm):
  **16 de 16** com A no 1E88 e **16 de 16** com A na E514. No log do 1E88:
  40 TX, 35 RX, nenhum CRC inválido, 1 pedido de bloco (NACK) atendido.
  Confirma que o SX1276 conversa com o SX1262 com os mesmos parâmetros.

Problemas do `flutter_blue_plus` no Linux encontrados e contornados em
`cliente_ble.dart`:

| Sintoma | Causa | Correção |
|---|---|---|
| "MTU 23 pequeno demais" | o plugin Linux sempre informa 23; o BlueZ negocia o MTU sozinho | verificação do MTU só no Android |
| busca não acha nenhum nó | o filtro de UUID do BlueZ (`SetDiscoveryFilter`) não casa com o anúncio do nó | no Linux, busca sem filtro e filtra pelo UUID ou prefixo `RL-` no Dart |
| nó some da busca seguinte | o plugin só informa dispositivos novos; os que o BlueZ guarda em cache não aparecem | inclui os `systemDevices` com prefixo `RL-` |
| `Bad state: No element` ao conectar | o BlueZ esquece o dispositivo ~30 s após a busca | busca curta antes de conectar se o nó não estiver no BlueZ |
| `le-connection-abort-by-local` | falha intermitente do BlueZ (também no `bluetoothctl`) | até 3 tentativas de conexão |

Observação: abrir a porta serial pode reiniciar a placa (DTR/RTS), o que apaga
a tabela em RAM do nó. Para acompanhar o log durante um teste, abra a porta
antes e deixe-a aberta.

### 3.2 Aplicativo com BLE real — 2 nós

```bash
cd flutter/rede_lora/example
flutter run -d linux -t lib/teste_app.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514
```

Resultado em 2026-11-14 (Linux): **18 de 18**. Android não foi testado (seção 5).

### 3.3 Bancada — 2 nós + 1 ESP32 de usuário

```bash
python3 tools/teste_bancada.py --no-a /dev/ttyUSB0 --no-b /dev/ttyUSB1 --usuario /dev/ttyUSB2
```

Reinicia as três placas e roda o cenário pela serial, mostrando o log das três:

| # | Etapa | O que valida |
|---|---|---|
| 1 | usuário 1 conecta no nó A | busca BLE, MTU, registro |
| 2 | mensagem curta A → B | IDI 0 pelo LoRa, guardar no nó B |
| 3 | mensagem longa (1500 B) com 1 bloco descartado no nó B | compressão, IDI 2 + blocos, **NACK** e resposta |
| 4 | o ESP32 vira usuário 2 e conecta no nó B | entrega das guardadas, remontagem e descompressão no usuário |
| 5 | ACK volta ao nó A | confirmação, ACK pelo LoRa, marcação de entregue |
| 6 | usuário 2 manda para si mesmo | entrega local sem passar pelo rádio |

Resultado em 2026-10-19: **10 de 10 rodadas sem falhas** (cada rodada reinicia
as 3 placas). Esse teste **não foi repetido** depois das mudanças de
2026-11 (presença, resumo, criptografia); antes de considerar o nível 1 pronto
na bancada, rode-o de novo.

Problemas encontrados pelo teste e corrigidos no caminho:

| Sintoma | Causa | Correção |
|---|---|---|
| Nó B perdia o cabeçalho e os blocos | B retransmitia a mensagem anterior enquanto A mandava a nova; o CAD de B abortava a recepção em andamento | RSSI instantâneo antes do CAD; pausa de 2–3,5 s entre mensagens diferentes na origem; atraso aleatório 100–1200 ms |
| Os dois nós reenviavam juntos | mesmo intervalo de reenvio | variação de ±20% e adiamento ao ouvir o reenvio de outro |
| Conexão BLE falhava às vezes | nome do nó só ia na resposta ao scan, que às vezes se perdia | nome curto `RL-XXXX` e UUID no próprio anúncio; filtro de duplicatas desligado; 3 tentativas de conexão |
| Teste acusava erro com o firmware certo | mensagens guardadas chegam em qualquer ordem; NACK podia pedir também o cabeçalho | script aceita qualquer ordem e qualquer quantidade no NACK |

Numa das rodadas os dois nós transmitiram exatamente ao mesmo tempo: o nó B
perdeu o cabeçalho **e** o bloco, pediu os dois no NACK (`falta 1+cab`) e
completou a mensagem — a recuperação funcionou também nesse caso.

### 3.4 Configuração na placa

Em 2026-11-14, com 2 nós: `config.ini` gravado na memória interna pela serial
(nome `RL-Sala` e potência aplicados; valor fora da faixa e chave desconhecida
avisados no log).

## 4. Outros testes com hardware

### 4.1 Nó de internet com Wi-Fi real — 2026-11-16

Os dois nós em `modo = internet`, ligados por Wi-Fi a um servidor MQTT
gerenciado na nuvem (EMQX Cloud Serverless, porta 8883 com TLS, um usuário
por nó, certificado da autoridade na memória interna do nó). Detalhes em
[no_internet.md](no_internet.md).

Servidor, conferido do notebook com `mosquitto_pub`/`mosquitto_sub`:

| Verificação | Resultado |
|---|---|
| Certificado TLS do servidor | válido |
| Publicar e assinar com usuário e senha | mensagem enviada e recebida |
| Senha errada | recusado |
| Sem usuário | recusado |
| Porta 1883 (sem TLS) | sem resposta |

Rede: o roteiro `teste_ble.dart` (seção 3.1) com os nós **isolados no rádio**
— um em 917 MHz / SF10 e o outro em 925 MHz / SF7 — passou **16 de 16**. No
log dos dois nós não houve nenhum pacote recebido pelo rádio durante o teste;
todos chegaram pela internet (`NET> ...`): mensagem curta, longa de 2930 B,
confirmação de entrega de volta, resposta ao vivo, grupo, mensagens cifradas
e grupo privado.

Observações:

- **Frequências diferentes não bastam para isolar placas lado a lado.** Com
  917 e 925 MHz e o mesmo SF, parte dos pacotes ainda chegou pelo rádio
  (−109 a −120 dBm, muitos com CRC inválido). Só com o SF também diferente o
  rádio ficou mudo.
- Duas rodadas falharam na confirmação de entrega porque a rede Wi-Fi
  (roteador de celular) saiu do ar no meio do teste. Um nó que ficou cerca de
  30 min sem Wi-Fi conectou sozinho quando a rede voltou.
- **Não observado:** queda do Wi-Fi com reconexão no meio de uma conversa.

### 4.2 Cartão SD — 2026-11-16 e 2026-11-18

Módulo H8-003 ligado na placa AEA4 (CS 4, SCK 5, MOSI 6, MISO 7).

**2026-11-16 (parcial).** Com contato firme o nó mostrou `Cartao SD 3840MB` e
`Config: cartao SD`. O contato era intermitente porque a barra de pinos estava
só encaixada, sem solda (ver [hardware.md](hardware.md)).

**2026-11-18 (pinos soldados).** Firmware regravado e ligação MOSI no GPIO 6 e
MISO no GPIO 7:

| Verificação | Resultado |
|---|---|
| Boot: `Cartao SD 3840MB`, `Config: cartao SD`, `Tabela (SD): 0 msgs` | passou |
| Teste BLE entre AEA4 e E514 (curta, longa de 2930 B, ACK, grupo, cifradas) | passou, 112 s (1ª tentativa falhou com `le-connection-abort-by-local`, do BlueZ) |
| Reinício por software da AEA4 | `Tabela (SD): 9 msgs` (recuperadas) |
| Reinício da E514, sem SD | `Tabela (RAM): 0 msgs` (perde tudo) |
| Energia da AEA4 cortada e religada (USB desligada) | `Tabela (SD): 9 msgs` (recuperadas) |
| SD também na E514, com `config.ini` de nó de internet e `ca.pem` | `Config: cartao SD`, `NET ligada ao servidor` em 6 s |
| Teste BLE completo com as duas placas com SD e em modo internet | passou, 135 s; A teve 25 e B 26 pacotes `NET>` |

Neste último teste o rádio **não** foi isolado, então ele confirma o SD junto
com a internet, mas não prova sozinho o caminho pela internet (isso foi
provado em 2026-11-16, seção 4.1). Com cartão, a config do cartão tem
prioridade e `config+` (memória interna) não muda nada; para mudar frequência
ou SF num nó com cartão é preciso editar o `config.ini` do cartão.

### 4.3 Servidor de arquivos com endereço público — 2026-11-16

Servidor IPFS local (`testar.sh`: 12 de 12) publicado por um túnel da
Cloudflare com HTTPS (ver [arquivos_ipfs.md](arquivos_ipfs.md)). Pelo
endereço público: `teste_ipfs.dart` **5 de 5** (200 kB cifrados, enviados com
token, baixados sem token e conferidos) e envio sem token recusado (401). O
teste partiu do próprio notebook que hospeda o servidor; outro aparelho
(celular, ESP32) ainda não foi usado.

### 4.4 Receptor e site das estações — 2026-11-17

Detalhes em [estacao_monitoramento.md](estacao_monitoramento.md).

| Verificação | Resultado |
|---|---|
| Núcleo do receptor (`dart test`, sem rede): leitura curta, repetida, longa em blocos fora de ordem, nível 1 (com e sem a chave, e em claro com a criptografia exigida), outro destino ou grupo | 6 de 6 |
| Leitura simulada publicada no MQTT (EMQX) → receptor → Firestore → confirmação | CONFIRMADO; documento conferido de volta pela API |
| Receptor em contêiner: leitura confirmada; processo morto por fora do Docker | voltou em segundos e voltou a confirmar |
| Usuário MQTT próprio do receptor (trocado no `.env`) | conectou e confirmou |
| Site publicado, sem login: leitura, gravação e listagem de `/admins` | os três recusados (403) |
| Site: tela de entrada e senha errada | mensagem correta; sem erros de página |
| Site com dados de demonstração (desktop e celular, claro e escuro, dica, períodos, tabela, estação sem sinal) | conferido por capturas de tela com Chromium controlado pelo protocolo de depuração |
| Login real e painel com a leitura de teste | feito pelo responsável, a estação apareceu |

Não testado: a estação real enviando pelo rádio; sensores; carga com muitas leituras.

### 4.5 Aplicativo: visualizador de arquivos — 2026-11-17

Foto e vídeo abrem na própria conversa e o botão baixa para `Download/Rede Lora`
(código nativo para o Android). Em PC: `flutter analyze` sem avisos; 3 testes
novos (nome curto com extensão, tipo pelo nome e pelo conteúdo) passam; as 4
comparações de imagem de antes continuam falhando pelo mesmo motivo (seção 2.3).
O APK compilou, mas **a versão nova ainda não foi instalada num aparelho**.

O aplicativo novo (`flutter/rede_lora_v2`) foi instalado depois num celular
Samsung M15 e num tablet Tab S6 Lite e usado na apresentação (seção 4.6).

### 4.6 Sistema completo — dezembro de 2026

Com a estação real, os quatro nós e os servidores na AWS (resultados também no
Relatório Final, seção 8):

| Verificação | Resultado |
|---|---|
| Rede com 4 nós: Heltec E514 e AEA4 (modo internet), ESP32 + SX1276 1E88 e 74B0 | vizinhos reconhecidos; mensagens e ACKs repassados; celulares trocaram mensagens com entrega confirmada em 2–3 s |
| Mensagens entre SX1262 (Heltec) e SX1276 (ESP32) | 16 de 16, nos dois sentidos |
| Estação (botão, LDR, display) → nó → nuvem | leitura no Firestore e no site em segundos; ACK devolvido à estação |
| Comando do site → display da estação (`display 7`) | entregue em ~9 s, resposta `ok display 7` |
| Comando do app da estação (`display 7`, gravado em vídeo em 14/12) | enviado 16:59:42Z, entregue 16:59:44Z, respondido 16:59:46Z |
| Três cliques no botão | contagem de 8 para 11 no app em segundos |
| Sensor de luz com lanterna / tampado | 72–83 % / 4 % (ambiente 14–20 %) |
| Estação ligada a um nó sem internet (1E88) | leituras e comandos atravessaram o rádio até o nó de internet; comandos em fila entregues ao reconectar |
| Feed com mídia, tablet ↔ celular (14/12) | duas fotos e um vídeo de 8,5 s (comprimido para 540p) publicados e recebidos; vídeo reproduzido no outro aparelho |
| 125 kHz com SF12 e 20–22 dBm | funcionou, mas ~3 s por mensagem congestionaram o canal; adotado SF10 |
| Queda da AWS (13/12) | receptor ligado no notebook assumiu na hora |
| Bateria no display (14/12) | tensão, carga e estado lidos nos dois nós Heltec; carga detectada pela subida da tensão (+8 mV/min) |
| Reprodução a partir do GitHub (14/12) | ver [testes_reproducao.md](testes_reproducao.md) |

**Limitações conhecidas:** o cartão SD do nó ESP32 + SX1276 não respondeu (o nó
usa a memória interna); não houve medição de alcance em campo com distância
registrada (o ganho é calculado pelo orçamento de enlace); muitos saltos só no
simulador.

## 5. O que ainda não foi testado

- Mais de dois saltos de rádio com hardware (só no simulador).
- Alcance em campo com a distância medida e registrada.
- Longa duração real (dias ligado): os prazos de 72 h e de 7 dias só foram
  testados no relógio virtual do simulador.
- HTTP de arquivos direto no ESP32 (o feed usa o aplicativo).
- Wi-Fi que cai e volta no meio de uma conversa pelo nó de internet.
- Autonomia real na bateria (o firmware mede sozinho depois de 30 min; ver [energia.md](energia.md)).
- Conferência do texto oficial do Ato 14.448 (ver [regulamentacao.md](regulamentacao.md)).
