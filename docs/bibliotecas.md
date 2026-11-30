# Bibliotecas para aplicações

Duas bibliotecas falam com a rede, com as mesmas funções:

| | Para | Pasta |
|---|---|---|
| **RedeLoRa** (C++ Arduino) | ESP32 com Bluetooth | `arduino/RedeLoRa/` |
| **rede_lora** (Dart/Flutter) | Android e Linux | `flutter/rede_lora/` |

O dispositivo **não tem rádio LoRa**: ele conversa por Bluetooth (BLE) com um
nó próximo, e o nó cuida do resto. O que a aplicação precisa saber:

- Cada usuário tem um **ID de 4 bytes** (diferente de 0). Mensagens vão para
  um ID de usuário ou de grupo.
- A rede é **assíncrona**: a mensagem é guardada nos nós até o destinatário
  aparecer (até 72 h). `enviar` retorna na hora; a confirmação de entrega
  chega depois, por um evento.
- É lenta e estreita: pense em textos curtos. Até 114 bytes vão num pacote
  só; o máximo é 30 855 bytes; acima disso use [arquivos](arquivos_ipfs.md).
- A biblioteca comprime, cifra (se houver chave), divide em blocos, remonta e
  confirma. A aplicação só vê mensagens inteiras.

## Biblioteca Arduino (ESP32)

### Instalação
- **PlatformIO**: `lib_extra_dirs = <caminho>/arduino` e
  `lib_deps = RedeLoRa, h2zero/NimBLE-Arduino@1.4.3` (veja `firmware_usuario/platformio.ini`).
- **Arduino IDE**: copie `arduino/RedeLoRa` para a pasta `libraries` e instale
  a NimBLE-Arduino 1.4.x pelo gerenciador de bibliotecas.

### O mínimo (`examples/ola_rede`)
```cpp
#include <RedeLoRa.h>
ClienteRedeLoRa rede;

void setup() {
  rede.iniciar(0x10);                                   // meu ID
  rede.aoReceberMensagem([](const ClienteRedeLoRa::Mensagem& m) {
    Serial.printf("de %08lX: %s\n", (unsigned long)m.remetente, m.texto().c_str());
  });
  rede.conectar();                                      // nó de melhor sinal
}
void loop() {
  rede.loop();                                          // obrigatório: processa e reconecta
}
// em qualquer lugar: rede.enviarTexto(0x20, "ola");
```

### Referência
| Função | O que faz |
|---|---|
| `iniciar(id, nomeBle)` | liga o BLE e define o ID |
| `conectar(filtroNome, tempoBuscaS)` | procura nós e conecta ao de melhor sinal (ou cujo nome contém o filtro); registra o usuário |
| `desconectar()`, `conectado()`, `nomeNo()`, `ultimoErro()` | estado da conexão |
| `reconectarSozinho(s)` | intervalo das tentativas automáticas (padrão 15 s; 0 desliga) |
| `loop()` | chamar sempre no `loop()` |
| `enviarTexto(destino, texto, grupo)` / `enviar(destino, dados, tam, grupo)` | devolve o ID da mensagem, ou 0 se não pôde enviar |
| `adicionarGrupo(id)` | entra num grupo público (até 8 grupos) |
| `enviarArquivo(destino, ref, grupo)` | avisa de um arquivo no servidor IPFS |
| `aoReceberMensagem(f)` | mensagem recebida (`remetente`, `destino`, `grupo`, `dados`, `texto()`, `cifrada`, `ilegivel`, `ipfs`) |
| `aoAceitar(f)` | o nó recebeu a mensagem inteira e vai transmitir |
| `aoEntregar(f)` | o destinatário confirmou (só chega se eu estiver conectado quando o ACK voltar) |
| `aoErro(f)` | erro do nó: 1 não registrado, 2 pacote inválido, 3 sem espaço (mensagem apagada) |
| `aoMudarConexao(f)` | conectou / perdeu o nó |
| `nucleo()` | criptografia: `definirIdentidade`, `adicionarContato`, `entrarEmGrupoPrivado`, `exigirCriptografia` ([criptografia](criptografia.md)) |

### Exemplos
| Exemplo | Mostra |
|---|---|
| `ola_rede` | o mínimo: conectar, enviar, receber |
| `chat_serial` | todos os recursos pelo monitor serial (ID, grupos, mensagens longas, criptografia, grupo privado) |
| `estacao_sensor` | uma aplicação completa: leituras periódicas, comandos remotos, fila quando não há nó, criptografia opcional |

Gravar um exemplo com o projeto `firmware_usuario`:
```bash
cd firmware_usuario
pio run -t upload --upload-port /dev/ttyUSB2                       # chat_serial
PLATFORMIO_SRC_DIR=../arduino/RedeLoRa/examples/estacao_sensor pio run -t upload --upload-port /dev/ttyUSB2
pio device monitor -p /dev/ttyUSB2
```

### Como estruturar (e testar sem hardware)
O exemplo `estacao_sensor` separa a **lógica** (`Estacao.h`, C++ puro, usa
`redelora::NucleoCliente`) do que é da placa (`estacao_sensor.ino`: pinos,
sensor, memória). Com isso a mesma classe roda no simulador do PC, ligada a
nós simulados que executam a lógica real do firmware:

```bash
cd firmware_no && pio test -e native -f test_exemplo_estacao
```
O teste (`firmware_no/test/test_exemplo_estacao`) cobre: leituras chegando à
central por dois saltos, cada comando, comandos de um estranho ignorados,
estação sem nó (guarda e envia depois, fila limitada), central desligada (a
rede guarda) e a versão cifrada, em que um impostor com o ID da central não
consegue comandar. Copie esse teste como ponto de partida para o da sua aplicação.

### Roteiro para testar o `estacao_sensor` na bancada
1. Dois nós ligados (qualquer um serve; a estação conecta ao de melhor sinal).
2. ESP32 com `estacao_sensor`: no monitor serial aparece `Estacao 000000E5 ->
   central 000000C0` e `Conectado ao no`.
3. A central pode ser o aplicativo (meu ID = `C0`) ou outro ESP32 com
   `chat_serial` (`id C0`, `conectar`).
4. Em até 1 minuto a central recebe `T=...;U=...`.
5. Da central, mande para `E5`: `status`, `led on` (o LED da placa acende),
   `intervalo 30`, `ler`.
6. Desligue os nós por alguns minutos e religue: as leituras guardadas chegam.

### Limites no ESP32
- RAM: comprimir usa ~33 kB temporários; a criptografia de grupo (Argon2id)
  usa 32 kB só ao entrar no grupo.
- Um dispositivo conecta a um nó por vez; um nó aceita até 3 dispositivos.
- Sem a criptografia nível 1, **o ID do remetente pode ser forjado**: não
  aceite comandos sensíveis em claro. Com `exigirCriptografia(true)` a
  biblioteca descarta o que chegar sem cifra.

## Biblioteca Dart/Flutter

```yaml
dependencies:
  rede_lora:
    path: ../rede_lora
```

```dart
final cliente = ClienteRedeLoRa(id: 0x20);
cliente.mensagens.listen((m) => print('${m.remetente}: ${m.texto}'));
cliente.entregues.listen((id) => print('entregue $id'));
final nos = await ClienteRedeLoRa.procurarNos();
await cliente.conectar(nos.first);
final id = await cliente.enviarTexto(0x10, 'olá');
```

| Membro | O que faz |
|---|---|
| `procurarNos()` | nós ao alcance, do melhor para o pior sinal |
| `conectar(no)`, `desconectar()`, `conectado`, `conexao` (stream) | conexão |
| `enviarTexto`, `enviar`, `enviarArquivo` | envio (devolvem o ID da mensagem) |
| `mensagens`, `aceitas`, `entregues`, `registrado`, `erros` | streams de eventos |
| `adicionarGrupo(id)` | grupo público |
| `definirIdentidade`, `adicionarContato`, `entrarEmGrupoPrivado`, `exigirCriptografia` | [criptografia](criptografia.md) |
| `ServidorArquivos`, `ReferenciaArquivo` | [arquivos](arquivos_ipfs.md) |

Android: permissões de Bluetooth já estão no `AndroidManifest.xml` do app.
Linux: precisa do BlueZ. O `flutter_blue_plus` 2.x exige licença; a
biblioteca usa `License.nonprofit` (uso pessoal, educacional e sem fins
lucrativos) — uso comercial requer licença paga.

## Compatibilidade entre as duas

As duas implementações são testadas com os mesmos vetores
(`test_vectors/vetores.json` e `cripto.json`): pacotes, fragmentação,
compressão, criptografia e referências de arquivo dão os mesmos bytes. Uma
mensagem enviada por um ESP32 é lida pelo aplicativo e vice-versa.
