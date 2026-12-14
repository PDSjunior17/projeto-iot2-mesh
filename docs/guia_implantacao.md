# Guia de reprodução: do zero até onde o projeto chegou

Roteiro para quem quer **refazer este projeto do começo** e chegar ao estado de
2026-11-17: dois nós LoRa conversando, aplicativo no celular, nós ligados pela
internet a um servidor MQTT na nuvem, arquivos por IPFS, e uma estação de
monitoramento com receptor, banco de dados e site. Cada etapa diz o que fazer,
como conferir e o que costuma dar errado. Faça na ordem: cada uma usa a anterior.

> **Segurança antes de começar.** Faça as ligações elétricas com tudo
> **desligado** (sem USB e sem bateria). Módulos de 3,3 V não aceitam 5 V.
> Bateria LiPo: nunca inverta a polaridade nem a deixe em curto. Meça com o
> multímetro antes de ligar. Nunca ligue o rádio sem antena em potência alta
> (o padrão do projeto é 2 dBm).

## 0. O que você precisa

**Hardware**

| Item | Quantidade | Observação |
|---|---|---|
| Heltec WiFi LoRa 32 **V3** (V3.1 ou V3.2) | 2 | ESP32-S3 + rádio SX1262 + OLED. Os nós. |
| Cabos USB com dados | 2 | cabo só de carga não serve |
| Celular Android (e, de preferência, um segundo aparelho) | 1 ou 2 | usuários do aplicativo |
| Mini módulo micro SD (Eletrogate H8-003, 3,3 V) e cartão de até 32 GB | 1 | opcional: guarda as mensagens e a configuração |
| ESP32 DevKit (qualquer um com Bluetooth) e sensores | 1 | opcional: a estação de monitoramento real |
| Fios curtos (até 10 cm) e solda | | para o módulo SD |

**Software e contas** (testado em Arch Linux e num Ubuntu 24.04 limpo; ver [testes_reproducao.md](testes_reproducao.md))

| Ferramenta | Para quê |
|---|---|
| Python 3.10+ e git | `configurar.py`, que instala o PlatformIO e o Flutter se faltarem |
| PlatformIO (`pio`) | compilar e gravar o firmware |
| Compilador C++ e zlib (`sudo apt install build-essential zlib1g-dev`) | testes do firmware no PC |
| Flutter 3.47 (inclui o Dart) e Android SDK | aplicativo, bibliotecas Dart, receptor |
| Docker e Docker Compose | servidores (IPFS, receptor, túnel) |
| Node.js 18 ou mais novo (`npx`) | testes do site e publicação no Firebase |
| BlueZ | Bluetooth do computador (testes com BLE real) |
| Conta no **EMQX Cloud** (plano Serverless) | servidor MQTT gratuito |
| Conta no **Firebase** (plano Spark) | banco e site |
| Conta na **AWS** | receptor, servidor de arquivos e anunciador na nuvem ([roteiro_aws.md](roteiro_aws.md)); dá para rodar no notebook |

Obtenha o código e prepare o ambiente:

```bash
git clone https://github.com/PDSjunior17/projeto-iot2-mesh.git
cd projeto-iot2-mesh
python3 configurar.py --testar     # Windows: configurar.bat · Linux/macOS: ./configurar.sh
```

Todas as pastas citadas abaixo são relativas à pasta do projeto.

## 1. Conferir o ambiente com os testes do PC

Sem nenhum hardware ligado:

```bash
cd firmware_no && pio test -e native          # protocolo, criptografia, rede simulada
cd ../flutter/rede_lora && flutter test       # biblioteca Dart
cd example && flutter test                    # aplicativo
```

Resultados esperados na última medição completa (2026-11-13): 50 de 50, 48 de 48
e 15 de 19. As 4 falhas do aplicativo são comparações de imagem sensíveis à
fonte do computador (ver [testes.md](testes.md)); não indicam erro de código.
Se algum outro teste falhar, **pare aqui**: o ambiente está diferente do esperado.

## 2. Gravar os nós

```bash
pio device list                                # descubra as portas (ex.: /dev/ttyUSB0)
cd firmware_no
pio run -e no_lora -t upload --upload-port /dev/ttyUSB0
pio device monitor -p /dev/ttyUSB0             # logs (Ctrl+C sai)
```

Repita para a segunda placa. Na serial deve aparecer, nesta ordem:

```
Iniciando No AEA4            (os 4 caracteres variam: vêm do endereço da placa)
Sem cartao SD                (normal sem o módulo)
Config: padrao
Radio 917.0MHz SF10 BW500
BLE RL-AEA4
Tabela (RAM): 0 msgs
```

Quando as duas placas estiverem ligadas e a menos de poucos metros uma da
outra, cada uma mostra `VIZINHO <ID> -nn dB` em até ~20 s: elas se ouviram pelo
rádio. O display OLED mostra o mesmo; o botão **PRG** troca as páginas
(LOG, STATUS, TABELA).

**Cuidados**

- Abrir a porta serial pode **reiniciar a placa** (sinais DTR/RTS), o que apaga a
  tabela de mensagens que está na RAM. Para acompanhar um teste, abra o monitor
  antes e não o feche.
- A numeração `/dev/ttyUSBn` muda conforme a ordem em que os cabos são ligados.
- Se a gravação falhar, entre no modo de gravação do ESP32-S3: segure **PRG**,
  aperte e solte **RST** e solte o PRG; depois repita o comando. (Nas placas
  deste projeto a gravação automática funcionou sem isso.)

## 3. Configurar os nós (`config.ini`)

O nó lê `/config.ini` do cartão SD ou, sem cartão, da memória interna. Sem
cartão, configure pela serial (o monitor aberto):

```
config limpar
config+ [no]
config+ nome = Sala
config+ [radio]
config+ potencia_dbm = 2
reiniciar
```

`config` mostra a configuração em uso (senhas ocultas) e de onde ela veio
(`Config: memoria interna`). Valor inválido não trava o nó: aparece
`CONFIG linha N: ...` e vale o padrão. A lista completa de chaves está em
[configuracao.md](configuracao.md). **Todos os nós de uma rede precisam dos
mesmos valores de `[radio]`.**

## 4. Cartão SD (opcional)

Sem o cartão tudo funciona, mas **reiniciar o nó apaga as mensagens**. Com ele,
cada mensagem vira um arquivo em `/rede` e volta ao ligar.

1. **Solde** a barra de pinos no módulo. Só encaixada, ela dá contato
    intermitente: o multímetro mede 3,3 V (a ponta de prova pressiona o pino) e o
    nó diz `Sem cartao SD` num reinício e acha no seguinte.
2. Ligue **com tudo desligado**:

    | Módulo | Heltec V3 (header J3) |
    |---|---|
    | 3V3 | 3V3 |
    | GND | GND |
    | CS | GPIO 4 |
    | CLK | GPIO 5 |
    | MOSI | GPIO 6 |
    | MISO | GPIO 7 |

    Confira os números na serigrafia da placa. Fios de até 10 cm.
3. Formate o cartão em **FAT32** (`mkfs.vfat -F 32`, pacote `dosfstools`, se o
    cartão ainda não estiver assim) e copie `cartao_sd/config.ini` para a raiz.
4. Encaixe o cartão **até travar** (soquete de empurrar) e ligue a placa. Deve
    aparecer `Cartao SD 3840MB` (o tamanho varia) e `Config: cartao SD`.
5. Grave e confira: envie uma mensagem para um usuário ausente, reinicie o nó e
    veja `Tabela (SD): N msgs`.

Se o cartão não for achado e a alimentação estiver correta (3,3 V entre 3V3 e
GND do módulo), o problema é quase sempre contato (item 1) ou fio de sinal.
Dica de diagnóstico: um programa de teste que tenta o cartão em várias
velocidades e ordens de fios mostra se há resposta; sem resposta nenhuma, é
contato físico.

## 5. Primeira conversa entre dois nós

Com o aplicativo (seção 6) ou com o roteiro automático, que usa o Bluetooth do
notebook como dois usuários ligados um a cada nó:

```bash
cd flutter/rede_lora/example
flutter run -d linux -t lib/teste_ble.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514
```

Troque `RL-AEA4` e `RL-E514` pelos nomes que as suas placas anunciam
(`RL-` mais o nome ou os 4 caracteres do log). O resultado esperado termina em
`RESULTADO: tudo passou` (16 verificações: curta, longa de 2930 B, confirmação,
resposta, grupo, e as versões cifradas). Requer BlueZ ligado; no Linux o
Bluetooth tem particularidades (ver [testes.md](testes.md), seção 3.1).

## 6. Aplicativo no celular

```bash
cd flutter/rede_lora/example
flutter build apk --release          # pode levar de minutos a mais de 40 min
# arquivo: build/app/outputs/flutter-apk/app-release.apk
```

Copie o `.apk` para o celular e instale (permita "fontes desconhecidas" se
pedir). No primeiro uso:

1. Aceite as permissões de Bluetooth (e câmera, para ler QR).
2. Em **Perfil**, escreva seu nome. Ali estão seu QR e seu código `RL1:…`.
3. Troque o código de contato com a outra pessoa (QR ou copiar e colar):
    isso liga a criptografia ponta a ponta entre vocês.
4. Abra uma conversa e escreva. O aplicativo se conecta sozinho ao nó mais
    próximo; ✓ = o nó aceitou, ✓✓ = o destinatário recebeu.

Mais em [aplicativo.md](aplicativo.md). Um arquivo anexado (clipe) precisa do
servidor de arquivos (seção 8).

## 7. Nós ligados pela internet (MQTT)

### 7.1 Servidor MQTT gerenciado (EMQX Cloud)

1. Crie uma conta no EMQX Cloud e um *deployment* do tipo **Serverless**.
    Confira que o **limite de gasto** está em **0**; se alguma tela pedir cartão
    de crédito, pare.
2. Anote o **endereço** do deployment (ex.: `xxxx.ala.us-east-1.emqxsl.com`) e a
    porta TLS, **8883**.
3. Em *Access Control → Authentication*, crie **um usuário por nó** e **um
    usuário para o receptor** (seção 10). Guarde as senhas num gerenciador.
4. Descubra quem assina o certificado do servidor e obtenha o `.pem` da raiz:

    ```bash
    echo | openssl s_client -connect <endereço>:8883 -servername <endereço> -showcerts 2>/dev/null | grep -E "s:|i:"
    ```

    No teste deste projeto a raiz era a **DigiCert Global Root G2**. Copie o
    arquivo da raiz do repositório de certificados do seu sistema (no Arch:
    `/etc/ca-certificates/extracted/cadir/DigiCert_Global_Root_G2.pem`) para uma
    pasta vazia, por exemplo `dados_no/ca.pem`.
5. Teste do computador (`mosquitto_pub` no Docker serve):

    ```bash
    docker run --rm --network host -v <caminho do ca.pem>:/ca.pem:ro eclipse-mosquitto:2 \
     mosquitto_pub -h <endereço> -p 8883 --cafile /ca.pem -u <usuario> -P <senha> -t teste -m oi
    ```

    Senha errada deve ser recusada (`bad user name or password`).

> Alternativa sem depender de terceiros: o Mosquitto do repositório
> (`servidor/mqtt`, com `preparar.sh`, `usuario.sh`, ACL por rede e `testar.sh`),
> numa máquina com endereço fixo. Ver [no_internet.md](no_internet.md).

### 7.2 Configurar cada nó

Grave o certificado na memória interna da placa:

```bash
cd firmware_no
PLATFORMIO_DATA_DIR=<pasta com ca.pem> pio run -e no_lora -t uploadfs --upload-port /dev/ttyUSB0
```

Depois, pela serial (o Wi-Fi **tem de ser de 2,4 GHz**; o ESP32 não usa 5 GHz):

```
config limpar
config+ [no]
config+ modo = internet
config+ [wifi]
config+ nome = <nome do Wi-Fi>
config+ senha = <senha do Wi-Fi>
config+ [internet]
config+ servidor = <endereço do deployment>
config+ porta = 8883
config+ tls = sim
config+ usuario = <usuario deste nó>
config+ senha = <senha deste nó>
config+ rede = campus
config+ certificado = ca.pem
reiniciar
```

No log: `NET <servidor> rede campus`, depois `NET ligada ao servidor`.
Códigos de erro: `NET sem Wi-Fi` (nome/senha/5 GHz), `NET sem servidor (4|5)`
(usuário ou senha), `(-2)` (rede ou TLS), `NET certificado nao encontrado`.

### 7.3 Provar que a mensagem passa pela internet

Os nós lado a lado se ouvem pelo rádio e isso contamina o teste. Isole um deles:
mude **`frequencia_mhz` e também `spreading_factor`** (ex.: 925 e SF7); só a
frequência não basta. Rode o roteiro da seção 5: tudo tem de passar com
`NET>` nos logs e nenhum pacote recebido pelo rádio. Ao terminar, devolva o
nó à configuração normal (917 MHz, SF10).

## 8. Arquivos grandes (IPFS) e HTTPS por túnel

```bash
cd servidor/ipfs
cp exemplo.env .env              # troque o TOKEN (ex.: openssl rand -hex 24)
docker compose up -d --build
./testar.sh                      # 12 de 12
```

Para ter um endereço HTTPS público sem abrir portas no roteador, use um túnel
rápido da Cloudflare:

```bash
docker run -d --name tunel-rede-lora --network host cloudflare/cloudflared:latest \
  tunnel --no-autoupdate --url http://localhost:8090
docker logs tunel-rede-lora 2>&1 | grep trycloudflare.com      # o endereço
```

O endereço **muda sempre que o túnel é recriado**, e o notebook precisa ficar
ligado: serve para demonstração. No aplicativo, em Perfil, informe o endereço
(sempre `https://`) e o token. Teste de ponta a ponta:

```bash
cd flutter/rede_lora
dart run tool/teste_ipfs.dart https://<endereço do túnel> <token>      # 5 de 5
```

## 9. Firebase: banco e site

Roteiro completo, passo a passo, com conferência e problemas comuns:
**[roteiro_firebase.md](roteiro_firebase.md)**. Resumo:


1. **Criar o projeto** no plano gratuito **Spark**. Nunca aceite mudar para o Blaze.
2. **Firestore Database → Create database.** Modo de produção (regras fechadas),
    região `southamerica-east1` (a região não muda depois). Se o console deixar
    escolher o **ID do banco**, anote-o: outro que não `(default)` exige
    configurar `FIREBASE_BANCO` (receptor) e `firestoreDatabaseId` (site).
3. **Authentication → Get started → E-mail/senha**, e crie **seu usuário** na aba Users.
4. **Hosting → Get started** (basta avançar; a publicação é pela linha de comando).
5. **Configurações do projeto → Seus apps → `</>` (Web)**: registre o app e
    copie o bloco `firebaseConfig`. Ele **não é segredo**; vai em `site/public/config.js`.
6. **Contas de serviço → Gerar nova chave privada.** O `.json` baixado **é segredo
    total**: guarde fora do repositório (ex.: `~/.config/rede-lora/firebase.json`,
    permissão 600) e nunca o cole em lugar nenhum.

## 10. Receptor, regras e site

Para deixar o receptor, o servidor de arquivos e o anunciador ligados o tempo
todo numa máquina na nuvem, siga **[roteiro_aws.md](roteiro_aws.md)**. Abaixo,
o receptor rodando no próprio notebook (bom para testar):

```bash
cd servidor/receptor
cp exemplo.env .env              # preencha: MQTT_* (usuário do receptor), REDE=campus,
                                 # FIREBASE_CHAVE=<caminho do .json>, FIREBASE_BANCO, ID_RECEPTOR=C0
./iniciar.sh                     # compila e sobe o contêiner
docker compose logs -f           # esperado: "MQTT conectado"
dart run tool/simular_estacao.dart "T=23.0;U=63.0;bat=90"     # CONFIRMADO pelo receptor
```

Autorize a sua conta e publique as regras e o site:

```bash
dart run tool/autorizar.dart                 # lista as contas (copie o uid da sua)
dart run tool/autorizar.dart <uid>
dart run tool/publicar_regras.dart
cd ../../site
# edite public/config.js com o firebaseConfig e o firestoreDatabaseId
GOOGLE_APPLICATION_CREDENTIALS=<chave.json> \
  npx firebase-tools@15.36.0 deploy --only hosting --project <id do projeto>
```

Abra `https://<id do projeto>.web.app`, entre com o seu usuário: a estação
`000000E5` da leitura simulada deve aparecer, com gráficos. `…/index.html?demo`
mostra o painel com dados inventados, sem login. Detalhes e dados guardados em
[estacao_monitoramento.md](estacao_monitoramento.md).

## 11. A estação de monitoramento

A estação do projeto é um ESP32 DevKit com botão (GPIO 23), LDR (GPIO 34) e display
de 7 segmentos (GPIO 13, 14, 27, 26, 25, 33, 32); ligações em [pinagem.md](pinagem.md).
Ela fala com o nó mais próximo por Bluetooth e manda as leituras ao receptor.

```bash
cd estacao_display
pio run -e esp32 -t upload        # código em arduino/RedeLoRa/examples/estacao_botao_display
pio device monitor                # esperado: "Conectado ao no", "Enviado: ..." e "entregues N"
```

Em até 1 minuto a leitura aparece no site e no app da estação (`App_Estacao_LoRa.apk`,
na release do GitHub). O app manda comandos à estação: `display 7`, `zerar`, `ler`,
LED e `status`. Detalhes em [estacao_monitoramento.md](estacao_monitoramento.md).

## 12. Operação do dia a dia

| Quero | Faço |
|---|---|
| Ver o que o receptor está fazendo | `cd servidor/receptor && docker compose logs -f` |
| Parar / religar o receptor | `docker compose down` / `./iniciar.sh` |
| Ver/baixar o servidor de arquivos e o túnel | `docker ps`; `docker rm -f tunel-rede-lora` |
| Descobrir o novo endereço do túnel | `docker logs tunel-rede-lora 2>&1 \| grep trycloudflare.com` |
| Autorizar outra pessoa a ver o site | crie a conta no Authentication; `dart run tool/autorizar.dart <uid>` |
| Trocar a senha de um nó | mude no EMQX e depois `config+ senha = …` no nó (`reiniciar`) |
| Ver a configuração de um nó | `config` pela serial |

## 13. Problemas comuns

| Sintoma | Causa | Solução |
|---|---|---|
| `Sem cartao SD` com 3,3 V no módulo | pinos sem solda, cartão não travou | soldar a barra; empurrar o cartão até travar |
| `Radio ERRO -2` depois de ligar o SD | rádio e cartão no mesmo barramento SPI | cartão em GPIO 4–7 (barramento próprio) |
| Mensagens somem ao reiniciar o nó | sem cartão SD, tabela só na RAM | usar o cartão; evitar abrir a serial durante testes |
| Nós lado a lado "vazam" pelo rádio no teste de internet | só a frequência foi mudada | mude também o SF |
| `NET sem Wi-Fi` | rede de 5 GHz ou senha errada; roteador de celular desligou | rede de 2,4 GHz; manter o celular carregado e ativo |
| `NET sem servidor (4/5)` | usuário/senha do MQTT | recriar a credencial |
| App não vê o nó | permissão de Bluetooth negada; nó longe | conceder; aproximar |
| Arquivo recebido "não abre" | versão antiga do aplicativo | instalar o APK novo (visualizador e pasta `Download/Rede Lora`) |
| Site: lista vazia | ID do banco errado no `config.js` ou nada gravado | conferir o ID; rodar o simulador |
| `flutter`/`pio` falham dentro de uma sandbox | acesso a USB e Bluetooth negado | rodar fora da sandbox |

## 14. Onde o projeto parou

Tudo o que está neste guia foi feito e testado em dezembro de 2026: dois nós Heltec
(internet) e dois ESP32 + SX1276, cartão SD, estação com botão, LDR e display,
aplicativos de mensagens (com feed de fotos e vídeos) e da estação, receptor,
servidor de arquivos e anunciador na AWS, site no Firebase e bateria no display.
Os resultados da bateria de testes de reprodução estão em
[testes_reproducao.md](testes_reproducao.md). Ideias para continuar:
[proximos_passos.md](proximos_passos.md) (deep sleep, testes de campo longos,
endereço próprio para os servidores).
