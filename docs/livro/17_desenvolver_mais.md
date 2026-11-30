# Como desenvolver mais

Este capítulo traz **receitas** para estender o projeto e **projetos de desenho** para o que ainda não foi feito. As receitas descrevem passos reais do código; os projetos de desenho estão marcados como **planejados** (não implementados).

## Fluxo de trabalho

1. Crie um ramo a partir de `tarefas-finais` (ou da `master`, depois do merge).
2. Mude o código e escreva o teste primeiro, quando possível (no simulador, se for da rede).
3. Rode os testes: `pio test -e native`, `flutter test` (nos dois pacotes), `dart test` (receptor).
4. Atualize a documentação (`docs/`) no mesmo commit.
5. Um commit por tarefa, com mensagem que diz o **porquê**.
6. Teste na bancada com várias rodadas antes de considerar pronto.

## Receitas

### R1. Acrescentar um sensor à estação

No exemplo `arduino/RedeLoRa/examples/estacao_sensor/estacao_sensor.ino`, a função `lerSensor()` devolve a temperatura e a umidade. Troque seu conteúdo pela leitura do seu sensor (por exemplo, a biblioteca de um DHT22 ou BME280) e mande o texto no formato `chave=número;chave=número`:

```cpp
// exemplo: acrescentar pressão e bateria
snprintf(b, sizeof b, "T=%.1f;U=%.1f;P=%.1f;bat=%d", t, u, p, bateriaPct);
```

Regras do formato: separador `;`, chaves de até 16 caracteres (`[A-Za-z_][A-Za-z0-9_]*`), valores numéricos com ponto decimal. Qualquer outra forma o receptor trata como "mensagem", não como leitura. Mantenha o texto curto: cada byte a mais custa tempo de ar.

### R2. Mostrar uma variável nova no site

O site desenha **um gráfico por chave** que aparecer nas leituras, com o nome da chave. Para ter nome e unidade bonitos, acrescente a variável ao objeto `VARIAVEIS` em `site/public/app.js`:

```js
const VARIAVEIS = {
  T: { nome: 'Temperatura', unidade: '°C', decimais: 1, slot: 2 },
  P: { nome: 'Pressão', unidade: 'hPa', decimais: 1, slot: 7 },
  // nova:
  CO2: { nome: 'CO₂', unidade: 'ppm', decimais: 0, slot: 4 },
};
```

`slot` escolhe a cor (1 azul, 2 laranja, 3 verde-água, 4 amarelo, 5 magenta, 6 verde, 7 violeta, 8 vermelho); a cor segue a variável, não a posição. Depois, publique o site (capítulo 13).

### R3. Acrescentar uma chave ao `config.ini`

1. Declare o campo e o **padrão** na estrutura de configuração (`firmware_no/lib/nucleo/configuracao.h`).
2. Leia e **valide a faixa** em `carga_config.cpp` (valor fora da faixa gera `CONFIG linha N: ...` e mantém o padrão).
3. Use o campo na lógica (`no.cpp`).
4. Atualize o modelo `cartao_sd/config.ini`: ele é **gerado** pelo firmware e um teste falha se divergir (veja o teste do `config.ini` no simulador para saber como gerar).
5. Documente em `docs/configuracao.md` e rode `pio test -e native`.

### R4. Mudar os parâmetros do rádio

Mude `[radio]` no `config.ini` de **todos** os nós ao mesmo tempo. Cuidados: o canal inteiro tem de caber em 902–907,5 ou 915–928 MHz; abaixo de 500 kHz a norma exigiria salto (o nó avisa no log); mudar o SF muda o tempo no ar (capítulo 3) e, portanto, todos os tempos práticos do protocolo; potência acima de 10 dBm só com antena.

### R5. Acrescentar um tipo de pacote

Os **8 valores de IDI estão todos em uso** (capítulo 4). Um tipo novo exige uma decisão de protocolo: (a) reaproveitar os 2 bits reservados do byte de controle como extensão do IDI; ou (b) criar a **versão 2** do protocolo. Em qualquer caso: atualize `docs/especificacao_protocolo.md`, `tools/gerar_vetores.py` (e regenere `test_vectors/`), o C++ (`arduino/RedeLoRa/src/protocolo.*`) e o Dart (`flutter/rede_lora/lib/src/protocolo.dart`), e os testes das duas linguagens. A especificação é o contrato: **mudança exige acordo**.

### R6. Um cenário novo no simulador

Os cenários ficam em `firmware_no/test/test_simulacao/test_main.cpp`. Copie um parecido (por exemplo "destinatário offline 3 h"), mude a topologia, as perdas ou o tempo virtual, e afirme o resultado esperado. O simulador permite rodar um cenário com o log de cada nó: `SIM_SO=internet SIM_LOG=1 .pio/build/native/program`.

### R7. Mais um nó de internet, ou outra região

Crie um usuário MQTT para o nó, configure `modo = internet` com o mesmo `internet.rede` (para trocarem pacotes) e **frequência de rádio própria da região**, se as regiões se sobrepuserem. Nós de redes com nomes diferentes não trocam pacotes.

### R8. Trocar o servidor MQTT

Mude `internet.servidor`, `porta`, `usuario`, `senha` e `certificado` dos nós, e o `.env` do receptor. Se o novo servidor usa outra autoridade, grave o `ca.pem` correspondente (capítulo 11).

### R9. Autorizar mais gente no site

Crie a conta no console do Firebase (Authentication) e rode `dart run tool/autorizar.dart` para ver o `uid`, depois `dart run tool/autorizar.dart <uid>`.

## Projetos de desenho (planejados)

### P1. Hora da medição (planejado)

**Problema:** o site mostra a hora de **chegada** ao receptor; a rede pode entregar com horas de atraso.

**Desenho:** a estação envia, junto com a leitura, um **número de sequência** (`n=123`) e **há quanto tempo mediu** (`a=45`, em segundos, medido quando entrega ao nó). Com isso o receptor sabe a **ordem** e os **intervalos** entre as leituras. Para a **hora absoluta**, a estação precisaria de um relógio: um módulo RTC (por exemplo DS3231) ou a hora sincronizada pelo celular ao conectar. Sem relógio, a hora absoluta só pode ser estimada pela chegada. Considere também que o atraso entre o nó e o receptor não é conhecido.

### P2. Análise de dados e ações no receptor (planejado)

**Objetivo:** fechar o ciclo medir, decidir e agir.

**Desenho:** um arquivo de regras lido pelo receptor, por exemplo:

```json
[
  { "estacao": "000000E5", "variavel": "T", "operador": ">", "limite": 30,
    "histerese": 2, "acao": { "comando": "led on" }, "alerta": "Temperatura alta" },
  { "estacao": "*", "sem_sinal_min": 30, "alerta": "Estação sem sinal" }
]
```

- **Avaliação** a cada leitura gravada: compara com o limite; a **histerese** impede ficar ligando e desligando perto do limite; o estado da regra (disparada ou não) é guardado para só agir na **transição**.
- **Ação:** o receptor monta uma mensagem de texto para a estação (`led on`, `intervalo 30`) e a publica no MQTT como um nó de internet faria: `fragmentar` do pacote, envelope `id_do_nó + pacote`, com o ID do receptor como remetente. A rede a guarda e a reenvia até o ACK (o nó de internet a trata como qualquer mensagem). Para a estação aceitar o comando quando ela exige criptografia, o receptor precisa de uma identidade X25519 e a estação, do código de contato dele (variáveis `ARQUIVO_CHAVE` e `CONTATOS` já existem para o receptor).
- **Alerta no site:** gravar em `alertas/{id}` (estação, regra, hora, estado) e mostrar uma faixa no painel; a regra do Firestore precisa liberar a leitura de `/alertas` só para `/admins`.
- **Teste:** unitário no núcleo do receptor, com leituras simuladas; depois com o simulador de estação e o MQTT real.

### P3. Bateria no display (planejado)

**Leitura:** a placa tem um divisor de tensão da bateria num pino do conversor analógico (GPIO 1), habilitado por outro pino (GPIO 37). A polaridade desse pino e o fator do divisor **mudam entre as revisões V3.1 e V3.2**: confirme no esquemático da sua placa e valide com um multímetro na bateria. No ESP32-S3 use `analogReadMilliVolts` (calibrado de fábrica) e a **média de várias leituras**, feitas com o rádio ocioso (a transmissão derruba a tensão).

**Porcentagem:** a tensão de uma LiPo não cai em linha reta. Uma tabela aproximada (típica; varia com a bateria e a corrente) para interpolar:

| Tensão (V) | 4,20 | 4,00 | 3,85 | 3,75 | 3,65 | 3,50 | 3,30 |
|---|---|---|---|---|---|---|---|
| Carga (%) | 100 | 80 | 55 | 30 | 15 | 5 | 0 |

**Casos especiais:** com o USB ligado a tensão lida é a do carregador: mostre "USB" ou "carregando". **Onde mostrar:** página STATUS do display, no log, e (junto da leitura da estação) como `bat=87`, que o site já desenha.

**Segurança:** LiPo exige polaridade correta, sem curto-circuito, e proteção contra descarga profunda (abaixo de ~3,0 V danifica a célula).

### P4. Deep sleep configurável (planejado)

**Objetivo:** reduzir o consumo de estações e de nós de ponta. No `config.ini`:

```ini
[energia]
deep_sleep = nao        ; sim para estações e nós de ponta
acordado_s = 40         ; janela acordada
dormindo_s = 600        ; tempo dormindo
```

**Estação:** acorda, lê os sensores, conecta ao nó por BLE, envia, espera o evento **ACEITA** (não precisa esperar o ENTREGUE), e dorme. Os comandos que a central mandar ficam guardados no nó e chegam no próximo despertar.

**Nó de ponta (só para quem nenhum outro nó usa como repasse):**

- Dormindo, o nó **não ouve o rádio** e derruba o BLE. Um nó que repassa para outros **não** pode dormir.
- A **RAM é perdida**: a tabela de mensagens precisa estar no **cartão SD**.
- O contador `millis()` **volta a zero** ao acordar: some o tempo dormido (guardado em memória RTC, `RTC_DATA_ATTR`) à idade das mensagens, ou a expiração de 72 h e os reenvios ficam errados.
- A **janela acordada** tem de caber a presença (20 s) e o resumo (1 a 4 s depois de achar um vizinho): comece com 30 a 40 s.
- Se a estação e o nó dormem, as janelas precisam coincidir: a estação deve tentar conectar algumas vezes, ou um acorda o outro por um pino.

**API do ESP32:** `esp_sleep_enable_timer_wakeup(microssegundos)` e `esp_deep_sleep_start()`. O consumo real da **placa** inclui o regulador e o display; **meça**, não confie só no do chip. O rádio SX1262 também pode alternar escuta e repouso sozinho (*RX duty cycle*), mas isso exige preâmbulos longos, que custam tempo de ar.

**Teste:** a lógica de tempo (idade das mensagens com o tempo dormido) dá para testar no **simulador**, antes da placa.

### P5. Outras evoluções

- **Ponte para LoRaWAN** (gateways, redes públicas): exigiria um nó que fale os dois protocolos.
- **iOS:** o `flutter_blue_plus` suporta iOS; compilar exige um Mac.
- **Chave privada no cofre do sistema** (Android Keystore) em vez do arquivo do aplicativo.
- **Atualização de firmware pelo ar (OTA)**, para nós em campo.
- **Painel solar e caixa externa** para nós fixos; **antenas externas** e teste de alcance em campo.
- **Teste de longa duração** (dias ligado) para validar reenvios, expiração e a virada do contador.
- **Roteamento melhor que flooding** (por exemplo, mensagens de "fofoca" limitadas), se a rede crescer.

!!! exercicio "Exercício 17.1"
    Você quer enviar também a pressão e a bateria. Que linha do código da estação muda, e o que acontece sozinho no site?

!!! exercicio "Exercício 17.2"
    Descreva as peças necessárias para o receptor ligar um LED na estação quando a temperatura passar de 30 °C, e por que uma histerese é necessária.

!!! exercicio "Exercício 17.3"
    Um nó entra em deep sleep por 10 minutos a cada 11 minutos. Que dois problemas surgem na contagem do tempo das mensagens e na recepção de mensagens, e como o projeto os tratará?
