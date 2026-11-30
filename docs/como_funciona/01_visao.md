# Visão geral do sistema

## O que é

A **Rede LoRa** é um sistema de mensagens que funciona **sem depender da internet**. Pessoas trocam mensagens de texto, fotos e arquivos usando o celular, que se liga por **Bluetooth** a um pequeno aparelho chamado **nó**. Os nós conversam entre si por **rádio LoRa**, de longo alcance e baixo consumo, e repassam as mensagens uns aos outros até chegarem ao destinatário. Se o destinatário ainda não está ao alcance, a mensagem **fica guardada nos nós** e é entregue quando ele aparecer. Por isso a rede é chamada de *assíncrona*.

Quando há internet, ela ajuda: um **nó de internet** liga duas regiões distantes por MQTT, e um servidor de arquivos permite mandar fotos e vídeos que seriam grandes demais para o rádio.

## As peças

| Peça | O que é | Papel |
|---|---|---|
| **Aplicativo** (celular Android ou Linux) | Flutter/Dart | interface do usuário; guarda as conversas; cifra, comprime e divide as mensagens |
| **Nó** | Heltec WiFi LoRa 32 V3 (ESP32-S3 + rádio SX1262) | liga ao celular por BLE; transmite, recebe e repassa pacotes LoRa; guarda mensagens pendentes |
| **Nó de internet** | o mesmo nó, com `modo = internet` | além de tudo o que o nó faz, publica e recebe pacotes por Wi-Fi e MQTT |
| **Servidor MQTT** | EMQX Cloud (TLS, usuário e senha) | leva os pacotes entre nós de internet e dá o canal de "descoberta" do servidor de arquivos |
| **Servidor de arquivos** | IPFS (kubo) + API em Docker, atrás de um túnel Cloudflare | guarda fotos, vídeos e arquivos **já cifrados** |
| **Anunciador** | programa Dart em Docker | publica no MQTT o endereço atual do servidor de arquivos |
| **Estação** | ESP32 com sensores | manda leituras ao receptor pela rede |
| **Receptor** | programa Dart em Docker | age como destinatário da rede, confirma a entrega e grava as leituras |
| **Firestore e site** | Firebase | banco de dados e painel (rede-lora.web.app) |

{{fig:geral|Visão geral: do celular ao destinatário, com os caminhos opcionais pela internet}}

## Os dois mundos: rádio e internet

O desenho central é este: **o rádio é o caminho principal**, e a internet é um reforço opcional.

- **Pelo rádio (LoRa):** serve para texto curto. Um pacote tem no máximo 128 bytes e leva cerca de 0,3 s no ar. O alcance é de centenas de metros a quilômetros, e a taxa é de poucos kbit/s.
- **Pela internet:** serve para o que o rádio não aguenta: arquivos grandes (até 200 MB) e a ligação entre regiões distantes.

Nenhuma conversa depende da internet para funcionar localmente: texto, grupos e confirmações de entrega seguem pelo rádio mesmo sem Wi-Fi.

## Os dois aplicativos em um

O aplicativo (versão 2) tem duas telas principais, no estilo do X (antigo Twitter):

- **Conversas:** mensagens individuais e grupos, com confirmação de entrega, criptografia ponta a ponta e envio de arquivos.
- **Feed:** uma linha do tempo pública. Todo mundo que instala o app participa de um grupo público único. Há posts de texto, foto e vídeo, comentários, curtidas e moderação.

Existe ainda uma versão **administrativa** do mesmo aplicativo, usada só pelo moderador do feed.
