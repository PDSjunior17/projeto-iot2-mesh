# Testes de reprodução (14/12/2026)

Objetivo: confirmar que alguém que **só tem o repositório** consegue preparar o ambiente, compilar tudo e passar nos testes. O roteiro também confere se a nuvem do projeto (AWS, EMQX e Firebase) está funcionando de ponta a ponta. O `configurar.py` está incluído: ele é o programa que prepara tudo.

## 1. Clone novo no computador do grupo

Clone do GitHub numa pasta vazia, sem nada do repositório de trabalho:

```bash
git clone https://github.com/PDSjunior17/projeto-iot2-mesh.git
cd projeto-iot2-mesh
python3 configurar.py --testar --compilar
```

Ambiente: Arch Linux, Python 3.14, PlatformIO, Flutter, Node.js, Docker. Resultado: **30 ok, 3 avisos, 0 erros**.

| Etapa | Resultado |
|---|---|
| Dependências dos 4 firmwares (plataforma ESP32, RadioLib, NimBLE, Monocypher etc.) | baixadas |
| Compilar `firmware_no` (Heltec, `no_lora`) | ok (9 min, com o download da plataforma) |
| Compilar `firmware_no_esp32` (ESP32 + SX1276) | ok |
| Compilar `estacao_display` (estação) | ok |
| Compilar `firmware_usuario` (`chat_serial`) | ok |
| Testes do protocolo no PC (`pio test -e native`) | 50 de 50 |
| Biblioteca Dart `flutter/rede_lora` | 48 de 48 |
| App de mensagens `flutter/rede_lora_v2` | 76 de 76 |
| App da estação `flutter/estacao_app` | 4 de 4 (teste de integração pulado, sem a senha) |
| Receptor `servidor/receptor` | 25 de 25 |
| Anunciador `servidor/anunciador` | 3 de 3 |
| Análise de dados do site (`node --test`) | 7 de 7 |
| `.env` do IPFS e do anunciador | criados com o mesmo TOKEN aleatório |
| `.env` do receptor | criado do modelo, com aviso para preencher |

Os 3 avisos são esperados: Android SDK ausente (só serve para gerar APK; os APKs estão na release) e os dois `.env` que dependem das contas de quem implanta.

## 2. Ubuntu 24.04 limpo (container)

Para ver o que falta num computador sem nada instalado, o mesmo clone rodou num container `ubuntu:24.04` só com `python3`, `python3-venv` e `git`, usando `configurar.py --sem-flutter --testar`.

**Primeira rodada:** o script instalou sozinho o PlatformIO (em `.ferramentas/pio-venv`), baixou as dependências e criou os `.env`. Os testes do firmware no PC falharam com `gcc: not found`.

Correção: o `configurar.py` agora procura um compilador C++ e, se não achar, avisa com o comando de instalação de cada sistema e pula só esses testes, em vez de dar erro. O guia de implantação lista `build-essential` e `zlib1g-dev` como pré-requisitos dos testes no PC.

**Segunda rodada** (com `build-essential`, `zlib1g-dev` e `nodejs`): os 50 testes do protocolo passaram. Os testes do site falharam no **Node.js 18**, a versão do Ubuntu 24.04, que não reconhece `site/public/analise.js` como módulo ES.

Correção: `site/package.json` com `"type": "module"`. Conferido no Node 18 (7 de 7) e no Node atual (7 de 7). O arquivo fica fora do site publicado, porque o Firebase Hosting só publica `site/public/`.

## 3. Nuvem de ponta a ponta

Feito com a AWS religada (o mesmo IP elástico; os containers voltaram sozinhos, por terem `restart: unless-stopped`).

| Verificação | Resultado |
|---|---|
| `dart run tool/simular_estacao.dart --estacao F7 "T=24.5;U=55.0;bat=88"` | "CONFIRMADO pelo receptor" (estação simulada → EMQX → receptor na AWS → Firestore) |
| `dart run tool/limpar_testes.dart` | encontrou a leitura da estação 000000F7 e apagou os 2 documentos de teste |
| Servidor de arquivos: `GET /saude` por HTTPS | `{"ok": true}` |
| Envio sem token | recusado (401) |
| Envio com token e download | bytes iguais |
| Site https://rede-lora.web.app | 200, com a configuração do projeto |
| Anunciador | publicou `https://34-196-221-113.sslip.io` em `redelora/campus/arquivos` |
| Disco da instância EC2 | 29 % usado |

## 4. Receptor a partir do clone

No clone novo, o receptor compilou e subiu com `./iniciar.sh` (Docker), usando um `.env` copiado do servidor. No log: "MQTT conectado" e "retomado(s) 29 comando(s)" da fila do Firestore. Depois do teste, o receptor foi parado e o `.env` copiado foi apagado.

## 5. Hardware (mesmo dia)

| Verificação | Resultado |
|---|---|
| Firmware novo (bateria no display) gravado nos dois Heltec (AEA4 e E514) | ok |
| Comando `bateria` pela serial | os dois nós indicaram "no USB (carregando)", com +8,2 e +8,5 mV/min, 53 % e 31 % |
| Rede com os dois Heltec e o broker | AEA4 ligado ao EMQX; vizinho E514 a −30 dB (foto na entrega) |
| Estação → app → estação (`display 7`) | gravado no vídeo de apresentação |

## 6. O que fica para quem reproduzir

- **Contas próprias:** Firebase ([roteiro_firebase.md](roteiro_firebase.md)), AWS ([roteiro_aws.md](roteiro_aws.md)) e um broker MQTT (EMQX Cloud gratuito ou o Mosquitto de `servidor/mqtt`).
- **Hardware:** gravar as placas com `pio run -t upload` e preparar o `config.ini` ([configuracao.md](configuracao.md)).
- **Pré-requisitos mínimos:** Python 3.10+ e git. O `configurar.py` instala o PlatformIO e, sem `--sem-flutter`, o Flutter. Para os testes no PC: compilador C++ e zlib. Para os servidores: Docker.
