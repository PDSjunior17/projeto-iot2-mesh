# Estação de monitoramento: receptor, banco de dados e site

Esta é a aplicação prática da rede: uma **estação** (ESP32 com sensores) manda
leituras pela rede LoRa; elas chegam a um **receptor**, que as grava no
**Firestore**; um **site** mostra os dados em tempo real, com login.

```
sensores ─ ESP32 estação ──BLE──▶ nó ~~LoRa~~▶ nó de internet ══MQTT/TLS══▶ receptor ──▶ Firestore ◀── site
 (T, U, bat…)   (estacao_sensor)                                  (EMQX)       (Docker)   (Firebase)   (Hosting)
```

Estado em 2026-11-23: **receptor e site no ar e testados com leituras simuladas**
(a leitura entra no MQTT como se um nó de internet a tivesse publicado). O
receptor roda em Docker, com reinício automático, e está conectado ao EMQX.
**Falta** o teste com a estação real (ESP32 com `estacao_sensor`, ainda sem a
placa) e com sensores de verdade.

## 1. Papéis

| Peça | O que faz | Onde está |
|---|---|---|
| Estação | lê os sensores e envia `T=23.5;U=61.0;bat=87` ao ID do receptor; aceita comandos (`led on`, `intervalo 30`…) | exemplo `arduino/RedeLoRa/examples/estacao_sensor` |
| Nó de internet | publica no MQTT tudo o que transmite no rádio e injeta no rádio o que vem do MQTT | firmware do nó, `modo = internet` ([no_internet.md](no_internet.md)) |
| Receptor | é o **destinatário** da rede (tem um ID de usuário): monta as mensagens, descomprime, decifra, grava e **confirma a entrega** | `servidor/receptor` |
| Firestore | banco de documentos do Firebase (projeto `rede-lora-443a9`, banco com ID `(default)`) | nuvem |
| Site | lista as estações e desenha os gráficos; só lê | `site/`, publicado no Firebase Hosting |

Por que um receptor, e não o Firebase falando MQTT direto: o MQTT carrega os
**pacotes crus da rede** (blocos, compressão, criptografia), não leituras
prontas, e a rede exige a confirmação (ACK) para parar de reenviar. Alguém
precisa agir como destinatário; o receptor faz isso e só então grava.

## 2. Receptor (`servidor/receptor`)

Programa em Dart que reaproveita o protocolo e a criptografia da biblioteca
`flutter/rede_lora` (os mesmos arquivos do aplicativo). Fluxo para cada pacote
recebido do MQTT (`redelora/<rede>/p`, conteúdo `id_do_no(4) pacote`):

1. ignora o que ele mesmo publicou;
2. decodifica o pacote e remonta mensagens em blocos (`Remontador`);
3. se o destino não é o ID do receptor, ou é grupo: **ignora, sem confirmar**;
4. se a mensagem já foi vista (reenvio da rede): só **confirma de novo**;
5. decifra (nível 1, se houver chave da estação) e descomprime;
6. se for leitura (`chave=número;chave=número`), grava em `leituras`; senão, em `mensagens`;
7. **só depois de gravar com sucesso publica o ACK**. Se o Firestore falhar, não
   confirma: os nós guardam e reenviam (até 72 h), então nenhuma leitura se perde.

Avisos de arquivo (IDI 3) são confirmados e ignorados.

### Configuração (`servidor/receptor/.env`, modelo em `exemplo.env`)

| Variável | Para quê |
|---|---|
| `MQTT_SERVIDOR`, `MQTT_PORTA` | servidor MQTT dos nós de internet (porta 8883 com TLS) |
| `MQTT_USUARIO`, `MQTT_SENHA` | usuário **próprio do receptor** no servidor (não reutilize o de um nó) |
| `REDE` | nome da rede: tem de ser igual ao `internet.rede` dos nós |
| `ID_RECEPTOR` | ID de usuário em hexadecimal; as estações mandam para ele (`C0` no exemplo) |
| `FIREBASE_CHAVE` | caminho do arquivo `.json` da chave de serviço (guarde **fora do repositório**) |
| `FIREBASE_BANCO` | ID do banco Firestore; `(default)` é o padrão, mas o console deixa escolher outro (aqui: `(default)`) |
| `ARQUIVO_CHAVE` | opcional (nível 1): arquivo onde o receptor guarda a chave privada; o ID passa a vir da chave |
| `CONTATOS` | opcional (nível 1): códigos de contato (`RL1:…`) das estações, separados por vírgula |
| `EXIGIR_CRIPTOGRAFIA` | `sim` descarta (confirmando) o que chegar sem cifra |
| `COMANDOS`, `COMANDOS_INTERVALO_S` | fila de comandos do site: `nao` desliga; consulta a cada 15 s por padrão |
| `COMANDO_VALIDADE_H` | sem ACK da estação nesse tempo (24 h), o comando vira `erro` |
| `MQTT_TLS` | `nao` só para teste com um servidor MQTT local sem TLS |

Variáveis de ambiente valem mais que o arquivo `.env` (é como o Docker troca o
caminho da chave dentro do contêiner).

### Rodar

```bash
cd servidor/receptor
cp exemplo.env .env              # preencha
./iniciar.sh                     # compila o executável e sobe o contêiner
docker compose logs -f           # acompanhar
docker compose down              # parar
```

O contêiner usa `debian:stable-slim` com só o executável compilado; roda com o
seu usuário (sem privilégios), sistema de arquivos somente leitura, sem
capacidades extras e reinicia sozinho se o processo cair. A chave do Firebase
entra montada como volume só para leitura.

Para testar **sem placas**:

```bash
dart run tool/simular_estacao.dart "T=23.0;U=63.0;bat=90"
# enviado ... CONFIRMADO pelo receptor   (e a leitura aparece no site)
```

O simulador publica no MQTT, como um nó de internet, uma leitura da estação
`000000E5` para o receptor e espera o ACK. Com `--escutar` ele fica no ar como a
estação: manda leituras de tempos em tempos e responde aos comandos do site.

Testes do núcleo (protocolo, gravação, ACK, comandos), sem rede: `dart test`.

### Ferramentas (`servidor/receptor/tool`)

| Comando | Faz |
|---|---|
| `dart run tool/simular_estacao.dart [texto]` | publica uma leitura falsa e espera a confirmação |
| `dart run tool/autorizar.dart` | lista as contas do Firebase Authentication e quem já está autorizado |
| `dart run tool/autorizar.dart <uid>` | autoriza a conta a ver o site (cria `/admins/<uid>`) |
| `dart run tool/autorizar.dart --remover <uid>` | retira a autorização |
| `dart run tool/simular_estacao.dart --escutar` | simula a estação respondendo aos comandos do site |
| `dart run tool/publicar_regras.dart` | publica `site/firestore.rules` pela API de regras |
| `dart run tool/contato.dart` | mostra o ID e o código de contato do receptor (nível 1) |

### Comandos para a estação

O site (Configurar estação › Comandos) cria `comandos/{id}` com `estado:
pendente`. O receptor lê a fila, grava `enviado` e publica a mensagem para a
estação, reenviando com o mesmo `msgId` até o ACK (1, 2, 4, 8, 16 e depois a
cada 32 min). Com o ACK, `entregue`; quando a estação responde (`ok led on`,
`erro: …`, o status ou a leitura do `ler`), `respondido` com a `resposta`. Sem
ACK em 24 h, `erro`. A estação só obedece ao ID que está em `ID_CENTRAL`, que tem
de ser o do receptor. Detalhes em `servidor/receptor/README.md`.

## 3. Dados no Firestore

```
estacoes/{ID}                  id, vistoEm, ultima{T,U,bat…}, ultimaEm, ultimaMensagem, (nome), (limites)
  leituras/{msgId}             recebidoEm, texto, cifrada, valores{T,U,bat…}
  mensagens/{msgId}            recebidoEm, texto, cifrada, (ilegivel)
comandos/{id}                  estacao, texto, estado, criadoPor, criadoEm, msgId, enviadoEm, entregueEm, resposta, respondidoEm
admins/{uid}                   autorizadoEm            ← quem pode ler o site
```

- `{ID}` é o ID da estação com 8 dígitos hexadecimais (`000000E5`); `{msgId}`, o
  ID da mensagem (também hexadecimal), então um reenvio da rede **regrava o mesmo
  documento** em vez de duplicar.
- Uma leitura é um texto `chave=número` separado por `;`. A chave tem até 16
  caracteres (`[A-Za-z_][A-Za-z0-9_]*`). Qualquer outra forma vira "mensagem".
- `nome` e `limites` são opcionais e editados pelo site (botão "Configurar
  estação"); o site mostra o nome no lugar do ID. `limites` tem a forma
  `{T: {min: 10, max: 35}, bat: {min: 20}}`. O receptor precisa gravar o resumo
  da estação com `merge` (como já faz), para não apagar esses dois campos.
- `recebidoEm` é a hora de **chegada ao receptor**, não a da medição. Leituras
  que a rede entregou com atraso aparecem na hora em que chegaram. Para ter a
  hora da medição, a estação precisaria mandar um número de sequência e há
  quanto tempo mediu (melhoria planejada). O site já está pronto para isso:
  usa `medidoEm` (Timestamp) se o receptor gravar; senão, se a leitura trouxer
  `_idade=<segundos>`, calcula `recebidoEm − _idade`. Chaves que começam com `_`
  (`_idade`, `_seq`) são de controle e não viram gráfico. A mudança no
  `Estacao.h` ainda precisa ser combinada (ver `equipe_estacao.md`, seção 2.4).
- Cada leitura gasta 2 gravações (a leitura e o resumo da estação). No plano
  gratuito (Spark) a cota diária de gravações é da ordem de 20 mil (**confira o
  valor atual** na documentação do Firebase): uma leitura por minuto de uma
  estação usa cerca de 2,9 mil por dia.

## 4. Site (`site/`)

Páginas estáticas em JavaScript, sem etapa de compilação, publicadas no
**Firebase Hosting** (`https://rede-lora-443a9.web.app`). O projeto `rede-lora`
(https://rede-lora.web.app) foi só o teste inicial.

| Arquivo | Papel |
|---|---|
| `public/index.html`, `estilo.css` | página, temas claro e escuro, layout para celular |
| `public/config.js` | configuração do app web do Firebase e o ID do banco |
| `public/dados.js` | acesso ao Firebase (login, estações, leituras em tempo real) ou dados de demonstração |
| `public/grafico.js` | gráfico de linha em SVG, sem biblioteca: escala, mira, dica, teclado |
| `public/app.js` | login, lista de estações, valores atuais, filtros de período, tabela, `VARIAVEIS`, alertas e configuração da estação |
| `firestore.rules` | regras de acesso ao banco |
| `firebase.json`, `.firebaserc` | publicação (Hosting e regras) |

- **Modo demonstração:** `…/index.html?demo` mostra dados inventados, sem login
  (com aviso na tela). Teste local: `cd site/public && python3 -m http.server 8765`.
- **Períodos:** 6 h, 24 h, 7 e 30 dias; a consulta filtra por `recebidoEm` no
  período e traz no máximo as 1500 leituras mais recentes de cada estação;
  atualização em tempo real (`onSnapshot`).
- **Um gráfico por variável**, todos com um eixo só, linha de 2 px, quebrada onde
  a estação ficou muito mais tempo calada que o normal naquele trecho. A cor
  segue a variável (`T` laranja, `U` azul, `bat` verde-água, `P` violeta). Em
  "Todas as estações", cada estação é uma linha, com legenda. O eixo X é tempo
  real; passe o mouse (ou toque, ou use ← → Home End) para ver os valores.
- **Limites e alertas:** com uma estação selecionada, "Configurar estação" muda
  o nome e os limites mínimo e máximo de cada variável. Quando o último valor
  fica fora da faixa, o site mostra o alerta no topo, a estação fica vermelha
  na lista e o gráfico mostra a faixa tracejada. Hoje o alerta é calculado no
  navegador; alertas que avisam fora do site (e-mail, Telegram) ficam para o
  receptor.
- **Celular:** a lista lateral some; a estação se escolhe pela caixa "Estação".
- **Estação "ativa" ou "sem sinal":** sem sinal se a última vez vista passou de 30 min.
- Variáveis novas aparecem sozinhas, com o nome da chave. Para dar nome e unidade
  bonitos, acrescente-as ao objeto `VARIAVEIS` em `public/app.js`.

### Segurança

- A chave do `config.js` (`apiKey`) **não é segredo**: só identifica o projeto.
- As regras (`firestore.rules`) liberam a leitura só para quem fez login **e**
  tem um documento em `/admins/<uid>`. Criar uma conta nova pelo site não dá
  acesso. O site só grava `nome` e `limites` de uma estação que já existe (as
  regras recusam qualquer outro campo, criar ou apagar); as leituras e o
  resumo são do receptor, com a chave de serviço (que ignora as regras).
- A **chave de serviço** dá acesso total ao banco: nunca vai ao git, ao site ou
  ao chat. Se vazar, revogue no console (IAM → Contas de serviço) e gere outra.
- Cabeçalhos do Hosting: `X-Content-Type-Options`, `X-Frame-Options: DENY`,
  `Referrer-Policy: no-referrer`.
- Verificado: sem login, leitura, gravação e a listagem de `/admins` voltam 403.

## 5. Publicar o site e as regras

```bash
cd site
# Hosting (a chave do receptor tem permissão para isso):
GOOGLE_APPLICATION_CREDENTIALS=<chave.json> \
  npx firebase-tools@15.36.0 deploy --only hosting --project rede-lora-443a9

# Regras (o firebase deploy dá 403 com essa chave; use o script da API de regras):
cd ../servidor/receptor && dart run tool/publicar_regras.dart
```

Com o seu próprio login (`npx firebase-tools login`) o `firebase deploy` publica
tudo, inclusive `--only firestore:rules`.

## 6. Problemas e causas

| Sintoma | Causa provável | Como resolver |
|---|---|---|
| Receptor: `Firestore 404 … database (default) does not exist` | o banco foi criado com outro ID | veja o ID no console e ponha em `FIREBASE_BANCO` (e em `firestoreDatabaseId` no `config.js`) |
| Receptor não confirma, log `ERRO ao gravar` | Firestore recusou (permissão, cota, rede) | leia a mensagem; a leitura não se perde, a rede reenvia |
| Simulador: `SEM CONFIRMACAO em 20 s` | receptor parado, `REDE` ou `ID_RECEPTOR` diferentes | `docker compose logs`; confira o `.env` |
| Site: "Esta conta não tem permissão" | conta fora de `/admins` | `dart run tool/autorizar.dart <uid>` |
| Site: "E-mail ou senha incorretos" | credenciais ou provedor E-mail/Senha desligado | confira no Authentication |
| Site entra mas a lista fica vazia | nenhuma leitura gravada, ou ID do banco errado no `config.js` | rode o simulador e confira o banco no console |
| `docker kill` não reinicia o contêiner | o Docker trata como parada manual | `docker start …`; quedas reais reiniciam sozinhas |
| Receptor: `MQTT caiu; reconectando...` seguido de `MQTT conectado` | queda da conexão com o EMQX (`Connection reset`, `timed out`, `Network is unreachable`) | é normal em pequenas quedas: ele reconecta sozinho e as mensagens pendentes são reenviadas pela rede. Se ficar sem conectar, veja a internet do notebook e o EMQX |
| Túnel: `Register tunnel error ... Tunnel not found` e o anunciador repete `ainda não responde em /saude` | o túnel rápido da Cloudflare perdeu o registro e a URL antiga parou de responder | `docker restart tunel-rede-lora`; a URL nova aparece em `curl -s localhost:20241/quicktunnel`. O anunciador a publica sozinho em ~1 min; o aplicativo precisa da URL nova digitada |

## 7. Implementar a estação (passo a passo)

A estação é um ESP32 que lê os sensores e manda `T=..;U=..` para o receptor
pela rede. Ela não tem rádio LoRa: fala com um **nó** por Bluetooth, e o nó
(em `modo = internet`) leva a leitura ao receptor pelo MQTT. Código de
referência: `arduino/RedeLoRa/examples/estacao_sensor` (`estacao_sensor.ino` e
`Estacao.h`). Biblioteca e comandos em [bibliotecas.md](bibliotecas.md).

### 7.1 O que você precisa

- Um ESP32 DevKit com Bluetooth e cabo USB de dados.
- Um notebook com a **Arduino IDE 2.x** e o Docker (para o receptor).
- Pelo menos um **nó em `modo = internet`**, ligado e com Wi-Fi, e perto da
  estação (ela conecta ao nó de melhor sinal).
- O receptor no ar (seção 10 do [guia de implantação](guia_implantacao.md)).
- Sensores: opcional. Sem eles a estação envia a temperatura interna do chip,
  que já serve para testar a cadeia inteira.

### 7.2 Conferir o receptor

```bash
cd servidor/receptor
grep -E '^(REDE|ID_RECEPTOR)=' .env   # REDE=campus, ID_RECEPTOR=C0 (é o ID_CENTRAL da estação)
docker compose logs --tail=3          # esperado: "MQTT conectado"
```

### 7.3 Escolher o ID da estação

Cada estação precisa de um ID único de 4 bytes, diferente de `C0` (receptor)
e do ID dos nós. Em `estacao_sensor.ino`, a constante `ID_ESTACAO` vem como
`0x000000E5`, que é o ID usado pela **leitura simulada** de teste. Para a
estação real, use outro ID (por exemplo `0x000000E6`), para que os dados reais
não se misturem com os de teste. Ajuste também `ID_CENTRAL` se o receptor tiver
outro ID.

### 7.4 Gravar o firmware pela Arduino IDE

**a) Instalar o suporte ao ESP32 (uma vez).** Em *Arquivo › Preferências*, no
campo *URLs adicionais do gerenciador de placas*, não é preciso nada: o suporte
sai do *Gerenciador de placas*. Procure por **esp32** (autor: Espressif Systems)
e instale a série **2.x** (a mesma base do `espressif32 7.0.1` que o projeto usa
no PlatformIO; a série 3.x não foi verificada aqui).

**b) Instalar a biblioteca NimBLE-Arduino.** No *Gerenciador de bibliotecas*,
procure **NimBLE-Arduino** e instale a versão **1.4.3** (a série 1.4.x, como
indica `docs/bibliotecas.md`).

**c) Instalar a biblioteca RedeLoRa.** Copie a pasta `arduino/RedeLoRa`
(com `library.properties`, `src/` e `examples/`) para a pasta `libraries` do
Arduino IDE, que fica em:

- Linux: `~/Arduino/libraries/`
- Windows: `Documentos\Arduino\libraries\`
- macOS: `~/Documents/Arduino/libraries/`

Reinicie a Arduino IDE. Ela deve listar **RedeLoRa** em *Sketch › Incluir
biblioteca*.

**d) Abrir o exemplo.** Em *Arquivo › Exemplos › RedeLoRa › estacao_sensor*. Ele
abre `estacao_sensor.ino` junto com `Estacao.h`. Para não alterar o repositório
ao editar, salve uma cópia (*Arquivo › Salvar como*) em outra pasta, por
exemplo `~/Arduino/estacao_sensor/`.

**e) Configurar a placa.** Em *Ferramentas*:

| Opção | Valor |
|---|---|
| Placa | **ESP32 Dev Module** |
| Upload Speed | 921600 (se falhar, use 115200) |
| Partition Scheme | padrão (*Default 4MB with spiffs*) |
| Porta | a porta que aparece quando o ESP32 é ligado por USB |

Em Linux, a porta é algo como `/dev/ttyUSB0`; se não aparecer, confira se o
usuário está no grupo `dialout` (`sudo usermod -aG dialout $USER`, depois sair
e entrar de novo).

**f) Gravar.** Clique em **Carregar** (seta para a direita). Quando aparecer
`Connecting........`, mantenha o botão **BOOT** pressionado até o upload começar
(depende da placa; algumas gravam sem isso). Ao final, a IDE mostra
`Hard resetting via RTS pin...`.

**g) Ver a saída.** Abra o *Monitor Serial* (ícone da lupa) com a velocidade
**115200 baud**. O esperado é algo como:

```
Estacao 000000E6 -> central 000000C0, leitura a cada 60 s
Conectado ao no
[30s] enviadas 0, entregues 0, na fila 1
```

Enquanto não houver nó por perto, aparece `Sem no: guardando leituras`; as
leituras ficam na fila (até 20) e saem quando o nó aparecer.

No monitor serial, o esperado é algo como:

```
Estacao 000000E6 -> central 000000C0, leitura a cada 60 s
Conectado ao no
[30s] enviadas 0, entregues 0, na fila 1
```

### 7.5 Verificar ponta a ponta

1. Em até 1 minuto, o receptor grava a leitura (`docker compose logs -f` mostra
   a chegada) e o site mostra a nova estação, com o ID escolhido.
2. Pelo aplicativo ou por outro ESP32 com `chat_serial`, mande comandos para a
   estação: `msg E6 status`, `msg E6 ler`, `msg E6 led on`, `msg E6 intervalo 30`.
   A resposta chega como mensagem ao remetente.
3. Desligue o nó por alguns minutos e religue: as leituras guardadas chegam.

### 7.6 Ligar os sensores de verdade

- Troque o conteúdo de `lerSensor()` em `estacao_sensor.ino` pela leitura do
  seu sensor (um DHT22, um BME280 etc.), instalando a biblioteca do sensor pelo
  *Gerenciador de bibliotecas* da Arduino IDE e incluindo-a com `#include` no
  topo do `.ino`. Os pinos vão em `const`, no topo do arquivo.
- A estrutura `Estacao::Leitura` tem só **temperatura e umidade**. Para mandar
  outra variável (por exemplo `bat`), altere `textoDaLeitura()` em `Estacao.h`
  e o teste correspondente em `firmware_no/test/test_exemplo_estacao`.
- Variáveis novas aparecem no site com o nome da chave; para nome e unidade
  bonitos, veja a seção 4 deste documento.

### 7.7 Criptografia (opcional, nível 1)

Sem criptografia, qualquer um com o ID da central pode se passar por ela e
mandar comandos. Para a estação aceitar comandos só da central:

1. Na estação, defina `CONTATO_CENTRAL` com o código de contato da central
   (`RL1:…`). Com ele preenchido, a estação gera a própria chave na primeira
   inicialização e imprime o **seu** código de contato no monitor serial.
2. No receptor, coloque esse código em `CONTATOS` (`.env`), e ative
   `ARQUIVO_CHAVE` e, se quiser, `EXIGIR_CRIPTOGRAFIA=sim`.
3. Reinicie o receptor (`./iniciar.sh`).

Esse é o fluxo descrito em `docs/criptografia.md`. **Não verifiquei** como o
receptor mostra o próprio código de contato (o que a central precisa passar à
estação para `CONTATO_CENTRAL`); confira em `docs/criptografia.md` antes de
configurar.

## 8. Verificar se está funcionando

```bash
docker ps                                      # receptor, anunciador, ipfs-api, ipfs-ipfs, tunel-rede-lora: "Up"
curl -s localhost:8090/saude                   # servidor de arquivos: {"ok": true}
curl -s localhost:20241/quicktunnel            # URL pública atual do túnel
curl -s -o /dev/null -w '%{http_code}\n' "$(curl -s localhost:20241/quicktunnel | sed -E 's/.*"hostname":"([^"]+)".*/https:\/\/\1/')/saude"   # 200
docker logs --tail=5 anunciador-anunciador-1   # deve dizer "anunciado <URL> em redelora/campus/arquivos"
docker logs --tail=5 receptor-receptor-1       # deve terminar em "MQTT conectado"
docker inspect -f '{{.RestartCount}}' receptor-receptor-1   # reinícios desde a última subida do contêiner
```

Um contêiner com `RestartCount` alto merece olhar o log: em 2026-11-23 o receptor
já tinha reiniciado 3 vezes sem causa aparente no log (saída com código 0, sem
falta de memória; uso de memória ~5 MiB).

## 9. O que falta

- Testar com a estação real (ESP32 com `estacao_sensor`) e sensores de verdade.
- Mandar a hora da medição junto com a leitura: falta só a estação mandar
  `_idade=<s>` (`Estacao.h`, combinar antes). O receptor já grava `medidoEm` e o
  site já usa.
- Alertas fora do site (avisar por e-mail ou mensagem), no receptor.
- Feito em 2026-12-07: receptor reescrito (`servidor/receptor`), comandos de
  volta pelo site, nome editável e limites com alerta no site.
