# Estação de monitoramento: tarefas do hardware e do software

Para **Charles** (hardware) e **Rafael** (software). Situação em 2026-11-23.

Este documento diz o que cada um deve implementar e configurar. Leia primeiro a
seção 1 (o que já existe) e a seção 2 (o contrato entre hardware e software).
Depois, a seção da sua parte. As seções 5 e 6 são de uso comum.

Para o funcionamento completo da estação, veja [estacao_monitoramento.md](estacao_monitoramento.md).
Para a biblioteca de comunicação, veja [bibliotecas.md](bibliotecas.md).

## 1. O que já existe

```
sensores ─ ESP32 estação ──BLE──▶ nó de internet ~~LoRa~~ ... ══MQTT/TLS══▶ receptor ──▶ Firestore ◀── site
           (Charles)            (nó já configurado)                      (Rafael)     (Firebase)  (Rafael)
```

| Peça | Estado | Onde |
|---|---|---|
| Lógica da estação (leituras periódicas, comandos, fila) | pronta e testada no PC | `arduino/RedeLoRa/examples/estacao_sensor/Estacao.h` |
| Programa da placa (`lerSensor()` ainda devolve valores de teste) | pronto para gravar; sensor ainda não escolhido | `arduino/RedeLoRa/examples/estacao_sensor/estacao_sensor.ino` |
| Nó de internet (`modo = internet`) | pronto e testado com EMQX Cloud | `firmware_no/`, configuração em `docs/configuracao.md` |
| Receptor (Dart, Docker) | pronto, testado com leituras simuladas | `servidor/receptor/` |
| Site (login, gráficos, tempo real) | pronto, testado com leituras simuladas | `site/public/` |
| Simulador de estação (sem placa) | pronto | `servidor/receptor/tool/simular_estacao.dart` |

Os dois podem trabalhar **sem a placa**: o simulador publica leituras como se
fossem da estação real.

## 2. O contrato entre hardware e software

Esta é a parte que os dois precisam acordar e respeitar. Mudança aqui afeta os dois.

### 2.1 Identificação

| Item | Valor |
|---|---|
| ID da estação real | a definir; sugestão `0x000000E6` (o `0x000000E5` é dos dados de teste) |
| ID do receptor (`ID_CENTRAL`) | `0x000000C0` |
| Nome da rede | `campus` (`REDE` no receptor e `internet.rede` nos nós) |

### 2.2 Leitura (estação → receptor)

Texto `chave=número` separado por `;`. Hoje:

```
T=23.5;U=61.0
```

- `T` é temperatura em °C e `U` é umidade em %.
- A chave tem até 16 caracteres (`[A-Za-z_][A-Za-z0-9_]*`). Cada chave nova vira
  um campo no Firestore e aparece no site com o próprio nome.
- Valores sem ponto decimal são aceitos (`bat=87`).

Cada leitura é gravada em `estacoes/{ID}/leituras` e atualiza o resumo
`estacoes/{ID}`. Veja a seção 3 de `estacao_monitoramento.md`.

### 2.3 Comandos (receptor → estação)

Enviados pelo site (Configurar estação › Comandos, via receptor), pelo
aplicativo ou por outro dispositivo, como mensagem de texto para o ID da estação:

| Comando | Resposta | Efeito |
|---|---|---|
| `ler` | leitura no momento | manda uma leitura agora |
| `led on` / `led off` | `ok led on` / `ok led off` | liga ou desliga a saída (LED ou relé) |
| `intervalo <s>` | `ok intervalo <s>` | muda o intervalo; de 10 a 86400 s; fica salvo na placa |
| `status` | `led=on;intervalo=60;enviadas=12;entregues=11` | estado atual |

Comando desconhecido responde `erro: comando desconhecido`.

### 2.4 Mudanças que precisam ser combinadas

Qualquer um dos itens abaixo muda o contrato. Antes de implementar, Charles e
Rafael combinam por escrito (uma mensagem no grupo basta, mas registre no
documento):

- trocar `T` e `U` por outras grandezas, ou acrescentar campos;
- mandar a **hora da medição** (número de sequência ou idade da leitura);
- novos comandos, ou mudar o formato de resposta.

## 3. Charles: hardware

### 3.1 Objetivo

Ter uma estação física que lê sensores reais, manda as leituras pelo nó e
funciona com bateria.

### 3.2 Materiais

| Item | Observação |
|---|---|
| ESP32 DevKit com Bluetooth | a placa de teste ainda não está com o grupo |
| Sensor de temperatura e umidade **DHT22** (AM2302) | recomendado: o programa já espera `T` e `U`. Se for outro sensor, ver 3.6 |
| Resistor de 4,7 kΩ a 10 kΩ entre DATA e 3V3 | alguns módulos já têm; confira |
| Protoboard, jumpers, caixa | para a montagem de bancada e depois a caixa |
| Bateria LiPo e módulo de carga (TP4056 ou similar) | para o teste de autonomia |
| Multímetro | conferir tensões antes de ligar |

### 3.3 Ligação do DHT22 (sugestão)

| Sensor | ESP32 DevKit |
|---|---|
| VCC (+) | 3V3 (**não use 5 V**: o ESP32 não aceita 5 V nos pinos) |
| GND | GND |
| DATA | GPIO 4 |

O GPIO 4 foi escolhido por não ser pino de boot e por não estar em uso. **Não**
use o GPIO 2 (LED da placa, usado pelo programa).

Antes de ligar: confira com o multímetro que não há curto entre 3V3 e GND.

### 3.4 Programa da placa

O arquivo a alterar é `arduino/RedeLoRa/examples/estacao_sensor/estacao_sensor.ino`.
Use uma cópia em outra pasta (por exemplo `~/Arduino/estacao_sensor/`), como em
`docs/estacao_monitoramento.md`, seção 7.4.

1. Instale pelo Gerenciador de bibliotecas da Arduino IDE: **DHT sensor library**
   (Adafruit) e **Adafruit Unified Sensor**.
2. No topo do `.ino`, inclua e configure o sensor:

```cpp
#include <DHT.h>

const int PINO_DHT = 4;
DHT dht(PINO_DHT, DHT22);
```

3. Em `setup()`, antes de `estacao->...`, chame `dht.begin();`.
4. Substitua `lerSensor()`. Se a leitura falhar (o DHT22 às vezes falha), a
   função devolve a última leitura válida, para não mandar `nan`:

```cpp
Estacao::Leitura lerSensor() {
  static Estacao::Leitura ultima{0, 0};
  float t = dht.readTemperature();
  float u = dht.readHumidity();
  if (!isnan(t) && !isnan(u)) ultima = {t, u};
  return ultima;
}
```

5. Confirme `ID_ESTACAO` (seção 2.1) e `INTERVALO_S` (60 s por padrão).

**Atenção:** não altere `Estacao.h` sem combinar com o Rafael. Se precisar de
outra grandeza, veja a seção 2.4.

### 3.5 Nó de internet perto da estação

A estação conversa com um nó por Bluetooth. Esse nó precisa estar em
`modo = internet`, com Wi-Fi e a configuração do servidor, como em
`docs/configuracao.md` (seção `[wifi]` e `[internet]`). Hoje os dois nós de
teste já estão configurados. Se for usar outro nó:

- `modo = internet`;
- `internet.servidor`, `porta = 8883`, `tls = sim`;
- `internet.usuario` e `internet.senha` do **nó** (não use as credenciais do
  receptor);
- `internet.rede = campus`;
- `internet.certificado`: o `ca.pem` (DigiCert Global Root G2) no cartão SD ou na
  memória interna da placa.

### 3.6 Se o sensor não for o DHT22

Escolha um sensor que entregue temperatura e umidade (por exemplo BME280 pela
I2C; ele também dá pressão). Para outras grandezas, combine com o Rafael antes
(seção 2.4). A troca fica só em `lerSensor()` e nos `#include`/`begin()`.

### 3.7 Bateria (autonomia)

1. Ligue a LiPo ao módulo de carga (TP4056 ou similar, com proteção). A LiPo
   vai ao ESP32 por um **conversor elevador (boost) para 5 V**, ligado ao pino
   VIN ou 5V da placa. Não ligue a bateria direto nos pinos: a LiPo descarregada
   fica abaixo da faixa que o regulador da placa precisa, e a placa desliga ou
   não inicia. Confirme a tensão de entrada da sua placa na documentação dela.
2. Meça a tensão com o multímetro: a LiPo fica em 3,0 a 4,2 V e a saída do boost
   deve ficar em 5 V antes de ligar o ESP32.
3. Se quiser enviar a porcentagem (`bat=…`), é preciso um divisor de tensão para
   um pino ADC e uma conversão da tensão para porcentagem. Combine a grandeza
   com o Rafael (ela entra como `bat` na leitura).
4. Teste de autonomia: deixe a estação ligada com o intervalo padrão até a
   bateria acabar. Anote o tempo, a temperatura do ambiente e o número de
   leituras enviadas (o `status` mostra `enviadas` e `entregues`).

Deep sleep (dormir entre as leituras) é uma etapa posterior, prevista em
`docs/pendencias_projeto.md`. Não implemente antes de combinar.

### 3.8 Teste de bancada (passo a passo)

1. Monte o DHT22 conforme 3.3. Confira com o multímetro.
2. Grave o programa conforme `docs/estacao_monitoramento.md`, seção 7.4
   (Arduino IDE, ESP32 Dev Module).
3. No monitor serial (115200): deve aparecer `Estacao ... -> central 000000C0`
   e `Conectado ao no`.
4. Confirme no receptor (`docker compose logs -f`, na máquina do Paulo ou na
   AWS): a leitura chega em até 1 minuto.
5. Confirme no site (https://rede-lora-443a9.web.app, com login): a estação aparece
   com temperatura e umidade reais.
6. Mande comandos (de outro ESP32 com `chat_serial` ou pelo aplicativo):
   `status`, `ler`, `led on`, `intervalo 30`. Confira as respostas.
7. Desligue o nó por alguns minutos e religue: as leituras guardadas chegam.
8. Registre no documento de testes: data, temperatura de referência (termômetro
   comum), leituras recebidas e perdidas, fotos da montagem.

### 3.9 Entregáveis do Charles

- [ ] Montagem do sensor documentada (fotos, ligação, pinos)
- [ ] `lerSensor()` com o sensor real, combinado com o Rafael
- [ ] Teste de bancada (3.8) com resultado registrado
- [ ] Bateria ligada e autonomia medida (3.7)
- [ ] Caixa ou suporte da estação (opcional, para o teste de campo)
- [ ] Lista de materiais com preço e onde comprar

## 4. Rafael: software

### 4.1 Objetivo

Fazer as leituras da estação virarem informação útil: análises, alertas,
comandos de volta e uma visualização clara no site.

### 4.2 Ambiente

| Para quê | Como |
|---|---|
| Receptor | Dart. Estrutura: `servidor/receptor/bin/receptor.dart`, `lib/nucleo.dart` (protocolo) e `lib/firestore.dart` (gravação); testes em `test/nucleo_test.dart` |
| Simulador de estação | `cd servidor/receptor && dart run tool/simular_estacao.dart "T=23.0;U=63.0"` |
| Site | `site/public/`: `app.js` (lógica e `VARIAVEIS`), `dados.js` (Firebase), `grafico.js` (gráfico SVG), `index.html` e `estilo.css` |
| Site local sem login | `cd site/public && python3 -m http.server 8765`, depois `http://localhost:8765/index.html?demo` |
| Firmware de teste | `firmware_no/test/test_exemplo_estacao` (simulador do PC, sem placa) |

Credenciais: a chave de serviço do Firebase **não** vai para o repositório nem
para o chat. Peça ao Paulo o arquivo; o receptor a lê de um caminho definido no
`.env`. Não copie a chave para o computador de forma que ela vá para o git.

### 4.3 Tarefas, em ordem sugerida

**a) Entender o fluxo (1 a 2 dias).** Rode o simulador e confira a leitura no
site (modo local e modo com login). Leia `estacao_monitoramento.md` seções 2 a 4.

**b) Estação nova no site.** Quando a estação real estiver no ar, o ID aparece
sozinho. Acrescente um nome amigável para ele. Hoje o nome se coloca à mão no
console do Firestore; o objetivo é ter isso no site (ideia em
`docs/pendencias_projeto.md`, seção 4.2, item 7 e nome editável na seção 9 de
`estacao_monitoramento.md`).

**c) Limites e alertas no receptor.** Definir limites por grandeza (por exemplo,
temperatura acima de 35 °C) e gravar um alerta quando forem ultrapassados.
Sugestão: o receptor grava em `estacoes/{ID}/analises` e o site mostra o alerta
no cartão da estação. Cuidado com a cota de gravações do Firestore (ver seção 3
de `estacao_monitoramento.md`).

**d) Comandos de volta.** O receptor manda `ler`, `led on|off`, `intervalo <s>`
para a estação. O receptor precisa montar a mensagem como a rede espera e
enviar pelo MQTT (o simulador já faz o caminho inverso, publicando como um nó).
Confirme a resposta da estação (`ok …` ou `erro: …`) e grave o resultado.
Restrinja quem pode mandar comandos (só contas autorizadas no site).

**e) Hora da medição** (combinar com o Charles, seção 2.4). A estação passa a
mandar há quanto tempo mediu (ou um número de sequência). O receptor usa esse
dado para gravar a hora real da medição, em vez da hora de chegada.

**f) Blocos personalizáveis no site** (ideia em `docs/pendencias_projeto.md`,
seção 4.2, item 7). Etapa 1: o usuário escolhe estação, grandeza e tipo de
exibição (último valor, média, mínimo, máximo, tendência). Etapas 2 e 3 ficam
para depois. Antes de começar, defina com o Paulo as análises da etapa 1.

**g) Testes.** Acrescente testes para cada mudança: no receptor (`test/`), e no
firmware de teste (`firmware_no/test/`) quando mudar o formato. Rode os testes
antes de cada commit.

### 4.4 Regras do projeto

- **Um commit por tarefa**, com mensagem clara. Use a branch que o Paulo indicar
  (hoje `feed-publico`; o merge na `master` é do Paulo).
- **Nada de segredo no git:** `.env`, chave do Firebase e `chave.hex` ficam fora
  do repositório.
- **Cota do Firestore:** cada leitura grava 2 documentos. Teste com poucas
  leituras e intervalos longos.
- **Mudanças de formato** (seção 2.4) só depois de combinar com o Charles.

### 4.5 Entregáveis do Rafael

- [ ] Simulador rodando e leitura vista no site (a)
- [ ] Nome amigável das estações no site (b)
- [ ] Limites e alertas no receptor e no site (c)
- [ ] Comandos de volta com resposta registrada (d)
- [ ] Hora da medição (e), combinada com o Charles
- [ ] Blocos personalizáveis, etapa 1 (f)
- [ ] Testes passando e documentação atualizada (`estacao_monitoramento.md`)

## 5. Ordem e dependências entre os dois

```
Rafael (a) ───────────────────────────▶ (b) (c) (d) (f)
                                              │
Charles 3.4 (DHT22) ─▶ 3.8 (bancada) ─▶ 3.7 (bateria)
                 │
                 └──▶ combinar grandezas (2.4) ──▶ Rafael (e)
```

- Charles e Rafael combinam o contrato (seção 2) **antes** de cada mudança.
- Rafael não espera o hardware: o simulador cobre as tarefas b a d.
- Charles não espera o software: a leitura chega ao site com o simulador, e a
  placa só precisa seguir o contrato.

## 6. Comunicação e registro

- **Um canal de conversa** para os dois (o grupo do projeto). Decisões de
  contrato, por escrito.
- **Um registro de testes** por tarefa: data, o que foi feito, o resultado, e
  fotos ou logs quando houver.
- **Dúvidas sobre o sistema geral** vão para o Paulo.
- **Antes do merge na `master`**, o Paulo revisa e testa.

## 7. Critério de pronto da estação

A estação está pronta quando, num teste de pelo menos 24 horas:

1. a placa envia leituras reais de temperatura e umidade;
2. as leituras chegam ao site com a hora certa;
3. os comandos (`status`, `ler`, `led`, `intervalo`) são respondidos;
4. nenhuma leitura é perdida quando o nó fica desligado por alguns minutos;
5. o alerta de limite aparece no site quando um valor passa do limite;
6. a estação tem bateria e o tempo de autonomia está medido.
