# Revisão da biblioteca FileLinkBLE (`Libraries/`)

Para o Charles. Escrito pelo Paulo, com ajuda do Claude, depois de ler o commit
`c7c2b71` ("Biblioteca para compressão e envio de dados via Bluetooth").

Este documento não é uma bronca. O código que você escreveu está bem feito por
dentro (explico o que aproveitar na seção 3). O problema é de **encaixe**: ele
resolve um problema parecido com o do projeto, mas não o mesmo, e por isso não
conversa com o resto. A ideia é que você chegue à versão integrada **alterando o
que já fez**, não começando de novo. Não há código pronto aqui de propósito: o
que há é o que mudar, por quê, e como saber que ficou certo.

> Limite desta revisão: li os arquivos, mas não compilei nem rodei a biblioteca
> (o commit não traz exemplo nem teste). Se algum ponto abaixo estiver errado
> porque o código se comporta de outro jeito na prática, me avise.

---

## 1. O que era esperado

A sua frente no grupo era a **biblioteca C++ para ESP32** (`arduino/RedeLoRa/`).
Pelo documento original do projeto (`docs/ideias/Bilbiotecas.md`), essa
biblioteca faz as operações pesadas para quem escreve uma aplicação:

1. **comprimir** a mensagem;
2. **criptografar** (ou, para teste, deixar sem criptografia);
3. **dividir** em blocos;
4. **conectar o dispositivo a um nó da rede por BLE**;
5. enviar a mensagem, receber as que chegam, confirmar entrega;
6. enviar e baixar arquivos grandes pelo IPFS.

O ponto central: o ESP32 do usuário **não fala LoRa**. Ele fala BLE com um **nó**
(a Heltec), e o nó cuida do resto. Por isso, a biblioteca tem de obedecer ao
**protocolo** (`docs/especificacao_protocolo.md`), que é o contrato entre três
implementações: o firmware do nó, a biblioteca C++ e a biblioteca Dart. As regras
de trabalho do grupo (`docs/documentacao_projeto.md`, seção 10.2) dizem que a
mudança de formato começa na especificação e que os testes com os vetores de
`test_vectors/` precisam passar antes de qualquer merge.

Resumindo o esperado: **uma biblioteca em que o aplicativo chama `enviar(...)` e
o nó da rede recebe pacotes que ele entende.**

## 2. O que foi feito

Você entregou uma biblioteca separada, o FileLinkBLE, com quatro peças:

| Peça | Arquivos | O que faz |
|---|---|---|
| Compressão | `FileCompressor` + `lz4.c/.h` | comprime com LZ4, num contêiner `FL` de 8 bytes |
| Divisão e remontagem | `BlockCodec` (`BlockSplitter`, `BlockAssembler`) | fatia em blocos com cabeçalho de 22 bytes, CRC16 por bloco, CRC32 total |
| Emissor BLE | `BleBlockSender` | procura um receptor pelo UUID, conecta, negocia MTU até 517, escreve os blocos |
| Receptor BLE | `BleBlockReceiver` | servidor GATT que recebe os blocos e guarda o arquivo completo |

Ou seja: **um ESP32 manda um arquivo para outro ESP32 por BLE**, com compressão.

## 3. O que está bom e deve ser mantido

- A **validação do cabeçalho** (`parseBlockHeader`) é rigorosa: confere magic,
  versão, coerência entre contagem, tamanho e payload. Esse hábito é exatamente o
  que o projeto precisa.
- O **remontador** aceita blocos fora de ordem e duplicados, tem limite de
  tamanho para proteger a RAM e usa um bitmap de blocos recebidos. A mesma ideia
  é usada no nosso `Remontador`.
- O **`ByteBuffer`** com RAII e a **proteção da descompressão** contra tamanho
  absurdo (`maxOriginalSize`) são boas práticas.
- O **mutex** no receptor, porque o callback do BLE roda em outra task.
- A **API pequena e legível** (`begin`, `connect`, `send`, códigos de resultado
  com nome).

Tudo isso pode ficar. O que muda é o formato dos dados e com quem ele conversa.

## 4. O que está errado e por quê

### 4.1. Fala com outro ESP32, não com o nó

O `BleBlockSender` procura o serviço `b2a30001-...` e escreve numa
característica `b2a30002-...`. **O nó não tem esse serviço.** O nó anuncia o
serviço `6e4c0001-7b3a-4c8e-9f2a-1a2b3c4d5e6f`, com três características (entrada,
saída, controle) e o nome `RL-XXXX` (`docs/especificacao_protocolo.md`, seção 6).
O resultado: o emissor nunca encontra um nó, e os blocos não chegam à rede.

Falta também todo o diálogo de controle com o nó: **REGISTRAR** o ID do usuário
antes de enviar (sem isso o nó responde erro 1), receber **ACEITA** e
**ENTREGUE**, e **CONFIRMAR** o que foi entregue por BLE. Não existe o papel de
"receptor" nesse desenho: quem recebe mensagens é o próprio dispositivo, por
notificação do nó.

### 4.2. O formato do pacote não é o do protocolo

Seu bloco tem cabeçalho de 22 bytes, com `transferId`, `count` de 16 bits,
`totalSize`, CRC32 total e CRC16 por bloco. O protocolo é outro:

- o primeiro byte é o **byte de controle** (IDI, nível, grupo, comprimido);
- há `ttl` e `msg_id` de 4 bytes;
- mensagem até **114 bytes** vai num pacote só (IDI 0);
- acima disso, um pacote de **cabeçalho** (IDI 2) com o número de blocos,
  seguido de blocos IDI 1 com **121 bytes** de dados e número de bloco de **1
  byte** (máximo de 255 blocos, ou 30 855 bytes);
- cada pacote cabe em **128 bytes**, porque o rádio LoRa transmite pacotes
  pequenos. Seu bloco de até 514 bytes não passaria pelo rádio.

O motivo de não haver CRC no protocolo é que o próprio LoRa já descarta pacote
corrompido (seção 1 da especificação). Seus CRC16 e CRC32 são redundantes aqui e
gastam bytes preciosos num pacote de 128. Os `docs/especificacao_protocolo.md`
explicam as perdas: quando um bloco falta, o destinatário manda um **NACK** com
um bitmap, e o remetente reenvia só aquele bloco. Sua remontagem por
`transferId` não tem esse mecanismo.

### 4.3. A compressão é incompatível

O protocolo manda comprimir com **deflate cru (RFC 1951)** e marca isso no bit
"Comprimido" do byte de controle. Seu LZ4 usa outro algoritmo e um contêiner
próprio (`FL`). O aplicativo Dart usa `ZLibCodec(raw: true)` e o nó usa a
descompressão da ROM do ESP32 (`tinfl`); nenhum dos dois entende LZ4. Uma
mensagem comprimida pela sua biblioteca chegaria ao destinatário como lixo.

Não é que LZ4 seja ruim: é rápido e leve. Mas o formato é parte do contrato, e
trocá-lo exigiria mudar os três lados e os vetores de teste. Pelo ganho
esperado em mensagens de poucas centenas de bytes, não compensa.

Além disso, o `lz4.c` entrou no repositório sem o arquivo de licença (BSD 2
cláusulas, que exige manter o aviso). Se ele sair da biblioteca, o problema
desaparece.

### 4.4. Usa outra pilha de BLE

O código usa `BLEDevice.h`, a pilha BLE que vem com o núcleo Arduino-ESP32. O nó
e a biblioteca `RedeLoRa` usam **NimBLE** (`h2zero/NimBLE-Arduino@1.4.3`). As duas
pilhas não devem ser misturadas no mesmo programa: ocupam bastante RAM e
disputam o controlador Bluetooth. Em geral, uma aplicação que usa sua biblioteca
mais a `RedeLoRa` não compilaria ou travaria.

### 4.5. Não tem criptografia

O protocolo tem o nível 1 de segurança (ponta a ponta, `docs/criptografia.md`) e
a ordem das operações é fixa: **comprimir, criptografar, dividir**. Sua
biblioteca só comprime e divide. Isso a deixa de fora de qualquer mensagem
privada, e qualquer um que ache o serviço pode escrever nele.

### 4.6. Sem arquivos grandes (IPFS) e sem grupos

A mensagem máxima do protocolo é 30 855 bytes. Acima disso, a biblioteca precisa
enviar o arquivo ao servidor IPFS e mandar só a **referência** (IDI 3). Sua
biblioteca aceita até 128 KB comprimidos por BLE direto, o que a rede não
carrega. Também não há grupos (até 8 por usuário) nem destino por ID.

### 4.7. Detalhes de robustez

- `connect()` e o scan são **bloqueantes**; em um dispositivo que também precisa
  tratar mensagens recebidas, isso trava o `loop()`. A biblioteca atual
  (`ClienteRedeLoRa::loop`) é não bloqueante e reconecta sozinha.
- Depois de pedir o MTU, o código espera até 2 s e **segue mesmo que o MTU não
  tenha subido**, e então o bloco de 514 bytes falha na escrita.
- Os contadores `_accepted` e `_rejected` são lidos sem o mutex.
- Não há **exemplo nem teste**. Num projeto em que o contrato é validado por
  vetores, uma biblioteca sem teste não pode ser integrada.
- A pasta não é uma biblioteca do PlatformIO ou do Arduino: faltam
  `library.properties` (ou `library.json`), a pasta `src/` e `examples/`.

## 5. O que fazer agora

Faça por etapas, **uma de cada vez, com teste no fim de cada uma**. Trabalhe numa
branch sua e abra o PR só ao terminar.

### Etapa 0. Entender o contrato (meio dia)

1. Leia `docs/especificacao_protocolo.md` inteira, principalmente as seções 2, 3,
   6 e 7, e `docs/criptografia.md`.
2. Leia `docs/bibliotecas.md` e os exemplos em `arduino/RedeLoRa/examples/`
   (`ola_rede` e `chat_serial`) para ver como uma aplicação usa a biblioteca.
3. Rode o que já existe, para ter uma base que funciona:
   `cd firmware_no && pio test -e native` e `cd firmware_usuario && pio run`.

### Etapa 1. Colocar sua biblioteca no lugar certo

- Mova o que for código seu para dentro de `arduino/RedeLoRa/src/` (ou crie um
  módulo ao lado, no mesmo formato), com `library.properties` e `examples/`.
- Apague o `lz4.c/.h`, depois de decidir a etapa 2.
- **Critério:** `cd firmware_usuario && pio run` compila com seu código incluído.

### Etapa 2. Compressão compatível

- Troque o algoritmo para **deflate cru** e adapte o `FileCompressor` à regra:
  se o resultado não for menor, enviar sem comprimir e deixar o bit
  "Comprimido" em 0. O contêiner `FL` deixa de existir: a informação vai no byte
  de controle.
- Leia como `compressao.cpp` resolve o limite de RAM do ESP32 (o compressor da
  ROM não serve) e escolha: reaproveitar aquela função ou escrever a sua própria
  e comparar. Se escrever a sua, a descompressão deve usar a mesma da ROM.
- **Critério:** o "exemplo de deflate cru" de `test_vectors/vetores.json` é
  descomprimido por você e o seu resultado é descomprimido pelo Dart
  (`flutter test` em `flutter/rede_lora`).

### Etapa 3. Divisão e remontagem no formato do protocolo

- Reescreva o `BlockSplitter` para gerar **pacotes do protocolo**: IDI 0 até 114
  bytes; acima disso, IDI 2 + blocos IDI 1 de 121 bytes. Mantenha a ideia de
  montar cada pacote sob demanda, que é boa.
- Reescreva o `BlockAssembler` para ler esses pacotes, com **tempo limite** e
  **NACK** (bitmap de 32 bytes; o bit 255 significa "falta o cabeçalho").
- Mantenha sua validação rigorosa dos campos, adaptada ao novo formato.
- Remova os CRCs: o rádio já garante a integridade.
- **Critério:** os pacotes válidos de `vetores.json` são aceitos com os campos
  esperados, e os inválidos são rejeitados. Reaproveite o formato dos testes de
  `firmware_no/test/test_protocolo/`.

### Etapa 4. Falar com o nó por BLE

- Troque os UUIDs e as características pelas da seção 6 da especificação (nome
  `RL-XXXX`, serviço `6e4c0001-...`, entrada, saída, controle).
- O emissor deixa de ser "um programa que escreve blocos": vira o
  **cliente do nó**. Ele conecta ao nó de melhor sinal, **registra** o ID,
  escreve cada pacote **com resposta** e trata os eventos 0x81, 0x82, 0x83 e 0x8F.
- **Elimine o `BleBlockReceiver`.** O recebimento é por notificação do nó.
- **Passe da pilha do Arduino para a NimBLE 1.4.3**, a mesma do nó.
- Faça `connect` e o envio **não bloqueantes**, dentro de um `loop()`.
- **Critério:** com um nó ligado (use o `firmware_no`), seu código registra o ID,
  envia uma mensagem e recebe o evento ACEITA. Se você não tiver duas placas
  agora, o simulador em `firmware_no/lib/simulador/` cobre a lógica; o teste de
  bancada (`tools/teste_bancada.py`) usa dois nós e um usuário.

### Etapa 5. Criptografia (nível 1)

- A ordem é **comprimir, criptografar, dividir**. Leia `docs/criptografia.md` e
  `cripto.cpp` antes: a cifra é **Monocypher** e há vetores em
  `test_vectors/cripto.json`.
- Ligue o bit "Nível" no byte de controle quando cifrar.
- **Critério:** os vetores de `cripto.json` passam (`pio test -e native` em
  `firmware_no` roda o `test_cripto`).

### Etapa 6. Arquivos grandes e grupos

- Se a mensagem passar de 30 855 bytes depois de comprimida e cifrada, envie o
  arquivo ao servidor IPFS e mande a **referência** num pacote IDI 3. Veja
  `docs/arquivos_ipfs.md` e `arquivo.cpp`.
- Adicione os grupos (bit "Grupo", até 8 por usuário, sem ACK).
- **Critério:** um arquivo de uns 100 KB é enviado e baixado de volta e confere.

### Etapa 7. Exemplo e documentação

- Escreva um exemplo mínimo, no estilo do `ola_rede`, que use a sua biblioteca.
- Atualize `docs/bibliotecas.md` com o que mudou.

### Como saber que terminou

1. `pio test -e native` passa em `firmware_no` e `flutter test` passa em
   `flutter/rede_lora`.
2. Uma mensagem enviada pelo seu código chega ao aplicativo Flutter e vice-versa,
   pelo mesmo nó.
3. Uma mensagem cifrada só é lida pelo destinatário.
4. A mensagem passa de 114 bytes e é remontada corretamente, mesmo com um bloco
   perdido de propósito.
5. Há um exemplo e a documentação está atualizada.

## 6. Dúvidas e ajuda

- Se faltar uma informação do contrato, **pergunte antes de mudar o formato**:
  qualquer mudança no protocolo afeta o firmware do nó, o Dart e os vetores.
- O arquivo `docs/guia_implantacao.md` mostra como montar o ambiente do zero.
- Ao terminar cada etapa, faça um commit pequeno. Fica fácil revisar e voltar atrás.
