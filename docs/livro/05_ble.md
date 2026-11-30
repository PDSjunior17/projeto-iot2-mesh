# Bluetooth Low Energy (BLE)

O dispositivo do usuário (celular, computador, ESP32) **não tem rádio LoRa**. Ele conversa com o nó por **Bluetooth Low Energy**, um padrão de baixo consumo para curtas distâncias (dezenas de metros). Este capítulo explica o BLE o bastante para entender o contrato entre o nó e o dispositivo.

## Conceitos

### Papéis e fases

- **Periférico** (servidor): anuncia que existe. O **nó** é o periférico.
- **Central** (cliente): procura, conecta e consome. O **celular** é a central.
- **Anúncio** (*advertising*): pacotes curtos (até 31 bytes na forma clássica) que o periférico transmite sem parar. O nó anuncia o nome `RL-XXXX` e o UUID do serviço **dentro** do próprio anúncio.
- **Conexão:** depois que a central conecta, os dois trocam dados em intervalos regulares.

### GATT: serviços e características

Depois de conectados, os dados são organizados pelo **GATT** (*Generic Attribute Profile*) como uma árvore:

- **Serviço:** um grupo de funções relacionadas, identificado por um **UUID** (um número de 128 bits).
- **Característica:** um valor dentro do serviço, com propriedades: **read** (ler), **write** (escrever), **notify** (o servidor avisa quando o valor muda, sem a central perguntar).

### MTU

O **MTU** é o maior pacote que o BLE leva numa operação. Descontados 3 bytes de cabeçalho do protocolo de atributos (ATT), sobram `MTU − 3` bytes de dados. O padrão é 23 (20 bytes úteis), pequeno demais para um pacote de 128 bytes da rede; por isso o dispositivo **negocia** um MTU maior: o projeto exige **no mínimo 131** (128 + 3) e pede 185.

## O serviço do nó

{{fig:gatt|O servidor GATT do nó: um serviço, três características}}

Serviço `6e4c0001-7b3a-4c8e-9f2a-1a2b3c4d5e6f`. O nome anunciado é `RL-` mais o nome configurado, ou os 2 últimos bytes do MAC.

| Característica | UUID | Propriedades | Conteúdo |
|---|---|---|---|
| Pacote entrada | `6e4c0002-…` | write | um pacote da rede (capítulo 4), do dispositivo para o nó |
| Pacote saída | `6e4c0003-…` | notify | um pacote da rede, do nó para o dispositivo |
| Controle | `6e4c0004-…` | write + notify | comandos e eventos |

O pacote tem o **mesmo formato** do que viaja pelo rádio: o nó só repassa; um único *parser* serve para os dois lados (decisão D-21).

### Comandos (dispositivo → nó)

| Código | Nome | Dados |
|---|---|---|
| `0x01` | **REGISTRAR** | `id(4) n(1) grupos(4·n)`, n ≤ 8 |
| `0x02` | **CONFIRMAR** | `msg_id(4)` |

### Eventos (nó → dispositivo)

| Código | Nome | Dados |
|---|---|---|
| `0x81` | REGISTRADO | `pendentes(1)`: quantas mensagens guardadas vêm a seguir |
| `0x82` | ACEITA | `msg_id(4)`: o nó recebeu a mensagem inteira e vai transmitir (✓) |
| `0x83` | ENTREGUE | `msg_id(4)`: chegou o ACK do destinatário (✓✓) |
| `0x8F` | ERRO | `código(1) msg_id(4)`: 1 não registrado, 2 pacote inválido, 3 sem espaço |

### O ciclo de uma conexão

1. O dispositivo **procura** nós (pelo UUID do serviço ou pelo prefixo `RL-`) e escolhe o de melhor sinal.
2. **Conecta**, negocia o MTU e descobre o serviço.
3. Envia **REGISTRAR** com o seu ID e os grupos. O nó responde **REGISTRADO** com o número de mensagens guardadas e as **entrega**, uma a uma, pela característica de saída.
4. Para cada mensagem recebida, o dispositivo remonta, descomprime, decifra e envia **CONFIRMAR**.
5. Para enviar, escreve os pacotes (cabeçalho e blocos) na característica de entrada, **com resposta** (controle de fluxo). O nó avisa **ACEITA** e, mais tarde, **ENTREGUE**.

Regras: é preciso REGISTRAR antes de enviar; o `remetente` dos pacotes tem de ser o ID registrado; ACK e NACK vindos do dispositivo são rejeitados (são só entre nós).

Um nó aceita até **3 dispositivos** ao mesmo tempo (`max_conexoes`). Se as notificações para um dispositivo param de sair, o nó **derruba** a conexão (`BLE travado: derrubo 2`) e a mensagem continua guardada.

## Implementações

### No nó: NimBLE

O nó usa a biblioteca **NimBLE-Arduino 1.4.3** como servidor. Dois detalhes que custaram tempo: a API não notifica uma conexão específica, então o projeto usa `ble_gattc_notify_custom` diretamente; e os callbacks rodam em outra tarefa do FreeRTOS, então viram eventos numa fila processada no `loop()`.

### No dispositivo: duas bibliotecas

- **ESP32** (C++): `ClienteRedeLoRa` em `arduino/RedeLoRa`, com reconexão automática (`reconectarSozinho`, padrão 15 s) e o cliente BLE por baixo.
- **Flutter** (Dart): `ClienteRedeLoRa` em `flutter/rede_lora`, usando o pacote **`flutter_blue_plus`** 2.x. Esse pacote exige uma licença; o projeto declara `License.nonprofit` (uso pessoal, educacional e sem fins lucrativos); uso comercial exige licença paga. O BLE fica isolado num único arquivo (`cliente_ble.dart`) para poder trocar de pacote.

### Android e permissões

No Android 12 ou mais novo são necessárias as permissões `BLUETOOTH_SCAN` (declarada com `neverForLocation`) e `BLUETOOTH_CONNECT`; no Android 11 ou anterior, `BLUETOOTH`, `BLUETOOTH_ADMIN` e a localização. A câmera é pedida só para ler QR de contato. Tudo isso já está no `AndroidManifest.xml` do aplicativo.

### Linux e BlueZ

No Linux o BLE passa pelo **BlueZ**, e o plugin é mais limitado que no Android. Problemas encontrados e contornados em `cliente_ble.dart`:

| Sintoma | Causa | Correção |
|---|---|---|
| "MTU 23 pequeno demais" | o plugin Linux sempre informa 23; o BlueZ negocia sozinho | verifica o MTU só no Android |
| a busca não acha nenhum nó | o filtro de UUID do BlueZ não casa com o anúncio do nó | no Linux, busca sem filtro e filtra pelo UUID ou prefixo `RL-` no Dart |
| nó some da busca seguinte | o plugin só informa dispositivos novos; os do cache do BlueZ não aparecem | inclui os `systemDevices` com prefixo `RL-` |
| `Bad state: No element` ao conectar | o BlueZ esquece o dispositivo ~30 s depois da busca | busca curta antes de conectar |
| `le-connection-abort-by-local` | falha intermitente do BlueZ | até 3 tentativas |

!!! dica "Dica: o roteiro de teste com BLE real"
    `flutter run -d linux -t lib/teste_ble.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514` faz o notebook agir como dois usuários, um em cada nó, e roda 16 verificações. É o melhor teste de que o BLE, o protocolo e a criptografia funcionam juntos.

!!! exercicio "Exercício 5.1"
    Por que o MTU padrão de 23 bytes não serve ao projeto? Qual é o mínimo exigido e por quê?

!!! exercicio "Exercício 5.2"
    O celular está conectado ao nó A e outro usuário envia uma mensagem para ele pelo nó B. Descreva o caminho até o celular e o que acontece se ele só se conectar ao nó A 5 horas depois.

!!! exercicio "Exercício 5.3"
    O nó anuncia o nome e o UUID dentro do próprio anúncio. Que problema isso evita?
