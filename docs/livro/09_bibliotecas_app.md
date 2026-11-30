# Bibliotecas e aplicativo

O dispositivo do usuário fala com a rede por duas bibliotecas com as mesmas funções, e um aplicativo completo usa a de Dart. Este capítulo mostra as APIs, o aplicativo de mensagens e o exemplo da estação.

## O que a aplicação precisa saber

- Cada usuário tem um **ID de 4 bytes** (diferente de 0). Mensagens vão para um ID de usuário ou de grupo.
- A rede é **assíncrona**: `enviar` retorna na hora; a confirmação de entrega chega depois, por um evento.
- É **lenta e estreita**: pense em textos curtos. Até 114 bytes vão num pacote só; o máximo é 30 855 bytes.
- A biblioteca **comprime, cifra** (se houver chave), **divide em blocos, remonta e confirma**. A aplicação só vê mensagens inteiras.

## Biblioteca C++ (ESP32): `RedeLoRa`

```cpp
#include <RedeLoRa.h>
ClienteRedeLoRa rede;

void setup() {
  rede.iniciar(0x10);                                    // meu ID
  rede.aoReceberMensagem([](const ClienteRedeLoRa::Mensagem& m) {
    Serial.printf("de %08lX: %s\n", (unsigned long)m.remetente, m.texto().c_str());
  });
  rede.conectar();                                       // nó de melhor sinal
}
void loop() { rede.loop(); }                             // obrigatório: processa e reconecta
// em qualquer lugar: rede.enviarTexto(0x20, "ola");
```

| Função | O que faz |
|---|---|
| `iniciar(id, nomeBle)` | liga o BLE e define o ID |
| `conectar(filtroNome, tempoBuscaS)` | procura nós, conecta ao de melhor sinal e registra |
| `reconectarSozinho(s)` | intervalo das tentativas automáticas (padrão 15 s; 0 desliga) |
| `loop()` | chamar sempre no `loop()` |
| `enviarTexto(destino, texto, grupo)` / `enviar(...)` | devolve o ID da mensagem, ou 0 se não pôde enviar |
| `adicionarGrupo(id)` | grupo público (até 8) |
| `enviarArquivo(destino, ref, grupo)` | avisa de um arquivo no servidor IPFS |
| `aoReceberMensagem`, `aoAceitar`, `aoEntregar`, `aoErro`, `aoMudarConexao` | eventos |
| `nucleo()` | criptografia: `definirIdentidade`, `adicionarContato`, `entrarEmGrupoPrivado`, `exigirCriptografia` |

Instalação: no PlatformIO, `lib_extra_dirs = <caminho>/arduino` e `lib_deps = RedeLoRa, h2zero/NimBLE-Arduino@1.4.3` (veja `firmware_usuario/platformio.ini`).

Limites no ESP32: comprimir usa ~33 kB temporários; o Argon2id de grupo usa 32 kB só ao entrar no grupo; um dispositivo conecta a **um** nó por vez.

## Biblioteca Dart: `rede_lora`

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
| `conectar(no)`, `desconectar()`, `conectado`, `conexao` | conexão |
| `enviarTexto`, `enviar`, `enviarArquivo` | envio (devolvem o ID da mensagem) |
| `mensagens`, `aceitas`, `entregues`, `registrado`, `erros` | *streams* de eventos |
| `definirIdentidade`, `adicionarContato`, `entrarEmGrupoPrivado`, `exigirCriptografia` | criptografia |
| `ServidorArquivos`, `ReferenciaArquivo` | arquivos grandes |

Em Dart, um *stream* é uma sequência de eventos no tempo (como um canal): `listen` registra quem quer ser avisado. É a forma natural de modelar "chegou uma mensagem".

## Compatibilidade entre as duas

As duas implementações são testadas com os mesmos vetores (`test_vectors/vetores.json` e `cripto.json`): pacotes, fragmentação, compressão, criptografia e referências de arquivo dão os **mesmos bytes**. Uma mensagem enviada por um ESP32 é lida pelo aplicativo e vice-versa.

## O aplicativo de mensagens (`flutter/rede_lora/example`)

### Flutter e Dart em poucas linhas

**Dart** é a linguagem; **Flutter** é a biblioteca de interface. Uma interface é uma árvore de **widgets** (blocos de tela imutáveis). Quando o estado muda, os widgets afetados são reconstruídos. No aplicativo, o estado vive numa classe que estende `ChangeNotifier` e chama `notifyListeners()` quando algo muda; as telas escutam e se redesenham. O código assíncrono usa `async`/`await` e `Future`.

### Estrutura

| Arquivo (`example/lib/`) | Papel |
|---|---|
| `modelo.dart` | contatos, grupos, mensagens e a gravação em JSON |
| `rede.dart` | interface `Rede`; `RedeBle` usa a biblioteca `rede_lora` |
| `servico.dart` | a classe `Servico`: conexão automática, fila de saída, estados, recebimento, arquivos |
| `arquivos.dart`, `telas/arquivo.dart` | tipo do arquivo, nome curto, visualizador e cópia para `Download/Rede Lora` |
| `tema.dart`, `telas/` | aparência e telas (início, conversa, novo contato ou grupo, perfil) |
| `teste_ble.dart`, `teste_app.dart` | roteiros com BLE real |

A lógica fica em `Servico`, que só conhece a interface `Rede`: nos testes entra uma rede falsa e tudo roda sem Bluetooth. É a mesma ideia da separação do firmware.

### O que o aplicativo faz

| Função | Como |
|---|---|
| Conversas e estados | fila → enviada → ✓ (aceita pelo nó) → ✓✓ (entregue); erro "sem espaço" com reenvio |
| Fila sem nó | dá para escrever sem nó por perto; as mensagens saem quando um nó aparecer |
| Identidade | no primeiro uso gera o par de chaves; o ID vem da chave |
| Contatos | pelo código de contato (colar ou QR) → conversa cifrada; ou só pelo ID (ex.: um ESP32) → em claro |
| Grupos | privado (nome + senha, cifrado) ou público (só o ID) |
| Arquivos | o clipe envia o arquivo cifrado ao servidor IPFS e o aviso pela rede; quem recebe toca e o arquivo **abre no aplicativo** (foto com zoom, vídeo); o botão de baixar copia para `Download/Rede Lora` |
| Só cifradas | opção que recusa enviar e receber em claro |
| Guardado no aparelho | contatos, grupos, mensagens e a chave num arquivo JSON do aplicativo |

### Arquivos recebidos

O nome do arquivo viaja pela rede em **até 15 bytes**. O aplicativo corta o **meio** do nome e mantém a extensão (`IMG_20261116_203015.jpg` vira `IMG_2026111.jpg`); se o nome chegar sem extensão, o tipo é descoberto pelos primeiros bytes do conteúdo (JPEG, PNG, GIF, WebP, MP4, PDF…). No Android, a cópia para `Download/Rede Lora` usa o `MediaStore` (a API do sistema para a pasta pública; no Android 10 ou mais novo não precisa de permissão).

### Compilar e instalar no Android

```bash
cd flutter/rede_lora/example
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk
```

A compilação do APK pode levar de minutos a mais de 40 minutos, dependendo da máquina e do cache do Gradle. Copie o `.apk` para o celular e instale; atualizações por cima mantêm os dados (mesma assinatura).

### Testes do aplicativo

| Teste | O que cobre |
|---|---|
| `test/app_test.dart` (13) | identidade, fila, estados, erro "sem espaço", queda de conexão, repetidas, grupos, contatos, grupo privado, persistência, arquivo estragado, só cifradas |
| `test/imagens_test.dart` (6) | telas comparadas com imagens de `docs/imagens/` (*golden tests*) |
| `test/arquivos_test.dart` (3) | nome curto com extensão; tipo pelo nome e pelo conteúdo |
| `lib/teste_app.dart` | 18 verificações com BLE real e dois nós, no Linux |

!!! aviso "Aviso: testes de imagem sensíveis ao computador"
    Em 2026-11-13, 4 das 6 comparações de imagem falhavam neste computador por diferenças de renderização de fonte (0,02 a 0,05 % dos pixels). As imagens são **geradas** pelo código: não edite à mão; regenere (`--update-goldens`) só se a tela mudou de propósito, e no mesmo computador que gerou as originais.

## O exemplo `estacao_sensor`

É uma aplicação completa de ESP32 que serve de base para a estação de monitoramento (capítulo 14). Ele separa a **lógica** (`Estacao.h`, C++ puro, usa `redelora::NucleoCliente`) do que é da placa (`estacao_sensor.ino`: pinos, sensor, memória). Por isso a mesma classe roda no simulador, ligada a nós simulados que executam a lógica real do firmware:

```bash
cd firmware_no && pio test -e native -f test_exemplo_estacao
```

O que a estação faz: lê o sensor a cada intervalo e envia `T=..;U=..` à central; guarda as leituras (fila limitada) quando não há nó e as envia quando a conexão volta; **obedece comandos** da central:

| Comando | Efeito |
|---|---|
| `ler` | faz uma leitura agora |
| `led on` / `led off` | liga ou desliga a saída |
| `intervalo <s>` | muda o intervalo (10 a 86 400 s) |
| `status` | responde com o estado atual |

Respostas e leituras são texto: `T=23.5;U=61.0`, `ok led on`, `erro: ...`. Sem sensor nenhum, usa o sensor de temperatura interno do chip. Com `CONTATO_CENTRAL` preenchido, tudo vai cifrado e um impostor com o ID da central não consegue comandar.

!!! exercicio "Exercício 9.1"
    Por que a classe `Servico` do aplicativo depende de uma interface `Rede` em vez de usar diretamente a biblioteca BLE? Que tipo de teste isso permite?

!!! exercicio "Exercício 9.2"
    Um arquivo chamado `relatório de campo final.pdf` é enviado. Que nome o destinatário vê na mensagem? (Regra: até 15 bytes UTF-8, mantendo a extensão.)

!!! exercicio "Exercício 9.3"
    Escreva, em linguagem natural, o que a estação faz com a leitura quando o celular da central está desligado por 2 horas.
