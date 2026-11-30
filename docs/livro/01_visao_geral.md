# Visão geral do projeto

## O problema

Em lugares sem celular nem internet (zona rural, desastres, trilhas, campus grande), pessoas ainda querem trocar mensagens e sensores ainda precisam reportar dados. O rádio **LoRa** alcança quilômetros com pouquíssima energia, mas é muito lento: no padrão deste projeto, cerca de 4 kbit/s e no máximo 128 bytes por pacote. Ele serve para texto curto e leituras, não para voz nem fotos.

O projeto constrói, sobre esse rádio, uma **rede descentralizada de mensagens assíncronas**:

- **Descentralizada:** não há servidor central nem torre. Cada **nó** (uma placa pequena) faz parte da rede.
- **Assíncrona:** o remetente e o destinatário não precisam estar ligados ao mesmo tempo. A rede **guarda** a mensagem nos nós (até 72 h) e a entrega quando o destinatário aparece, como um correio.
- **Mensagens:** texto, leituras de sensores e, por um caminho especial, arquivos grandes.

{{fig:rede_local|A mensagem é espalhada de nó em nó; o destinatário pode aparecer depois em qualquer nó}}

## As peças

| Peça | O que é | Papel |
|---|---|---|
| **Nó** | placa Heltec WiFi LoRa 32 V3 (ESP32-S3 + rádio SX1262) | forma a rede: recebe, guarda, repassa, entrega |
| **Dispositivo do usuário** | celular, computador ou outro ESP32 | escreve e lê mensagens; fala com o nó por **Bluetooth Low Energy (BLE)** |
| **Nó de internet** | um nó com `modo = internet` | liga a rede LoRa de uma região a outras, pela internet (MQTT) |
| **Servidor MQTT** | EMQX Cloud (nuvem) | intermediário dos nós de internet |
| **Servidor de arquivos** | IPFS (kubo) + API, em Docker | guarda arquivos grandes cifrados |
| **Estação** | ESP32 com sensores | envia leituras (`T=23.5;U=61.0`) |
| **Receptor** | programa Dart em Docker | destinatário das leituras: grava no banco |
| **Firestore e site** | Firebase | guardam e mostram os dados, com login |

{{fig:visao_geral|Visão geral do sistema, do usuário ao site de monitoramento}}

## A vida de uma mensagem

1. O usuário escreve no aplicativo. O aplicativo **comprime** (se ajudar), **cifra** (se tem a chave do destinatário) e **divide em blocos** de até 121 bytes.
2. Ele envia os pacotes por BLE ao nó mais próximo. O nó confirma que **aceitou** (✓).
3. O nó **transmite** pelo rádio. Os vizinhos que ouvem **guardam** a mensagem e a **repassam**, com um contador de saltos (TTL) que diminui. A deduplicação impede laços.
4. O destinatário conecta o celular a um nó qualquer e **registra** seu ID. O nó entrega, por BLE, o que tem guardado para ele.
5. O destinatário **confirma**. O nó espalha um **ACK** pela rede; todos que o ouvem param de reenviar a mensagem e o remetente (se estiver conectado) recebe ✓✓.
6. Se nada disso acontecer, os nós **reenviam** periodicamente e a mensagem **expira** em 72 horas.

Cada um desses passos tem um capítulo: o rádio (3), o protocolo e a rede (4), o BLE (5), a criptografia (6) e a divisão em blocos (7).

## Decisões que moldam tudo

| Decisão | Consequência |
|---|---|
| Flooding com TTL, sem tabelas de rota | rede simples e robusta; gasta rádio com cópias; alcance limitado a 7 saltos |
| Guardar e reenviar (store-and-forward) | funciona com nós que aparecem e somem; precisa de memória e de expiração |
| Pacote de 128 bytes, 500 kHz, SF10 | cada pacote ocupa cerca de 0,3 s de ar; atende à norma da Anatel sem salto de frequência |
| Compressão, criptografia e divisão **no dispositivo do usuário** | o nó só repassa; na criptografia ponta a ponta o nó nunca vê o conteúdo |
| Lógica do nó **separada do hardware** | o mesmo código roda na placa e no simulador do PC |
| Arquivos **fora** do LoRa | só um aviso de ~60 bytes viaja pelo rádio; o arquivo cifrado vai pela internet |

A lista completa, com as alternativas descartadas, está na documentação do projeto (seção 7, decisões D-01 a D-39).

## O que está pronto e o que não está

| Área | Estado (2026-11-17) |
|---|---|
| Rede de nós, protocolo, sincronização | pronto; testado no simulador e em 2 placas |
| Criptografia nível 1 | pronta; C++ e Dart com os mesmos bytes (vetores) |
| Nó de internet | pronto; 2 nós com Wi-Fi real e servidor na nuvem, 16 de 16 |
| Arquivos por IPFS | pronto; servidor no notebook com túnel HTTPS |
| Aplicativo | usado num celular e num tablet; versão com visualizador de arquivos ainda não instalada |
| Receptor e site | prontos; testados com leituras simuladas |
| Cartão SD | testado nas duas placas (2026-11-18): config e tabela de mensagens recuperadas após reinício e corte de energia |
| Estação real com sensores | falta (sem a placa ESP32 por ora) |
| Análise de dados, bateria, deep sleep | planejados |
| Testes de campo e de longa duração | não feitos |

!!! exercicio "Exercício 1.1"
    Uma mensagem de 114 bytes sai do nó A com TTL 7. Quantos nós, no máximo, ainda podem repassá-la em linha reta? Por que um TTL "em saltos" é preferível a um TTL "em tempo" para limitar o alcance?

!!! exercicio "Exercício 1.2"
    Dê duas razões pelas quais o projeto comprime e cifra no dispositivo do usuário em vez de no nó.

!!! exercicio "Exercício 1.3"
    O destinatário só liga o celular amanhã. Em que ponto da vida da mensagem ele a recebe, e o que impede que ela fique circulando para sempre na rede?
