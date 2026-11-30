# O firmware do nó

O firmware (`firmware_no/`) é um programa C++ para a Heltec V3. Este capítulo mostra como ele é organizado, como inicia, como lê a configuração, como guarda as mensagens e como se acompanha o que ele faz.

## Arquitetura: lógica separada do hardware

A decisão mais importante do firmware: a **lógica da rede não conhece o hardware**. Ela fala com o resto por **interfaces**, e o mesmo código roda na placa e no simulador do PC.

{{fig:camadas_no|O núcleo conversa com o rádio, o BLE, o registro e a ponte por interfaces}}

| Interface | O que abstrai | Na placa | No simulador |
|---|---|---|---|
| `IRadio` | transmitir, receber, medir o canal | SX1262 (RadioLib) | rádio simulado: alcance, tempo no ar, colisões |
| `IBle` | conexões e pacotes dos dispositivos | NimBLE (servidor GATT) | usuários simulados |
| `IRegistro` | gravar e ler mensagens | cartão SD | memória do simulador |
| `IPonte` | enviar e receber pela internet | Wi-Fi + MQTT/TLS | internet simulada |

| Arquivo | Responsabilidade |
|---|---|
| `lib/nucleo/no.*` | a lógica do nó: flooding, remontagem, NACK, ACK, presença, entrega por BLE, reenvios, expiração, ponte de internet |
| `lib/nucleo/tabela.*` | tabela de mensagens (estado, blocos, tempos) e limite de memória |
| `lib/nucleo/configuracao.*`, `carga_config.*` | parâmetros do nó e leitura do `config.ini` |
| `lib/nucleo/persistencia.*` | formato do arquivo de mensagem e gravação |
| `lib/simulador/` | a rede simulada para os testes no PC |
| `src/main.cpp` | inicialização, botão, comandos pela serial |
| `src/radio_lora.*` | configura o SX1262, CRC, recepção por interrupção, RSSI + CAD, transmissão, auto-recuperação |
| `src/servidor_ble.*` | servidor GATT; os callbacks viram eventos de uma fila |
| `src/ponte_mqtt.*` | Wi-Fi e MQTT/TLS numa tarefa própria |
| `src/arquivos_fs.*` | arquivos no cartão SD e na memória interna (LittleFS) |
| `src/painel.*` | logs na serial e no OLED, páginas de status |
| `../arduino/RedeLoRa` | protocolo, fragmentação, compressão, criptografia e o núcleo do cliente (compartilhados com o ESP32 de usuário) |

## A inicialização (`main.cpp`)

Em ordem, ao ligar:

1. liga a serial e o display; mostra `Iniciando No AEA4` (os 4 caracteres vêm do MAC);
2. inicia o barramento do **cartão SD** (FSPI) e tenta montá-lo: `Cartao SD <n>MB` ou `Sem cartao SD`;
3. monta a **memória interna** (LittleFS);
4. carrega o **`config.ini`**: do cartão, senão da memória interna, senão os padrões (`Config: cartao SD | memoria interna | padrao`);
5. inicializa o **rádio** com os parâmetros da configuração: `Radio 917.0MHz SF10 BW500`;
6. inicia o **servidor BLE** com o nome `RL-<nome>`;
7. escolhe a **persistência**: com cartão e `gravar_no_cartao = sim`, as mensagens são lidas de `/rede` (`Tabela (SD): N msgs`); senão fica só a RAM (`Tabela (RAM): 0 msgs`);
8. se `modo = internet`, lê o certificado e inicia a **ponte** (`NET <servidor> rede <rede>`).

Cartão que falha com o nó ligado **não derruba** o nó: ele segue só com a RAM.

## A configuração (`config.ini`)

Tudo que pode mudar de um nó para outro fica num arquivo de texto, sem recompilar. O formato é INI:

```ini
# comentário
[radio]
frequencia_mhz = 917      # comentário no fim da linha também vale
spreading_factor = 10
```

Regras de leitura: maiúsculas e minúsculas tanto faz nas chaves; `sim`/`nao` nos liga-desliga; decimais com ponto ou vírgula; hexadecimal com `0x`; chave ausente = padrão; **chave desconhecida ou valor inválido não trava o nó**: o log mostra `CONFIG linha N: ...` e vale o padrão. Senhas com ` #` devem ir entre aspas.

As seções: `[no]` (nome, modo, display, log), `[radio]`, `[acesso]` (tempos de transmissão), `[mensagens]` (reenvios, expiração, NACK, eco), `[vizinhos]` (presença, resumo), `[memoria]`, `[ble]`, `[wifi]`, `[internet]`. O modelo comentado, com todas as chaves, está em `cartao_sd/config.ini` e é **gerado pelo próprio firmware**: um teste falha se ele ficar diferente do que o código produz, então não se edita à mão.

### Configurar sem cartão: a serial

| Comando | Efeito |
|---|---|
| `config` | mostra a configuração em uso (senhas ocultas) e a origem |
| `config+ <linha>` | acrescenta uma linha ao `config.ini` da memória interna |
| `config limpar` | apaga o `config.ini` da memória interna |
| `reiniciar` | reinicia o nó (a configuração só é lida ao ligar) |
| `perder <n>` | teste: descarta os próximos `n` blocos recebidos (força o NACK) |

O arquivo do cartão tem **prioridade**: se o cartão tiver `config.ini`, o da memória interna é ignorado.

## Guardar as mensagens (persistência)

A tabela fica em RAM. Com o cartão SD, **cada mensagem é um arquivo** `/rede/<msgId>.msg`, regravado a cada mudança de estado e lido de volta ao ligar. O formato (RLM2):

```
"RLM2"(4) estado(1) idi(1) flags(1) ttl(1) msgId(4) destino(4) remetente(4)
temCabecalho(1) nBlocos(1) origemLocal(1) reenvios(1) idadeMs(4)
nGrupo(1) usuariosGrupo(4·nGrupo)
qtdBlocos(2) { tam(1) dados(tam) } × qtdBlocos      // tam 0 = bloco faltando
soma(4)                                             // FNV-1a de tudo que vem antes
```

Pontos de projeto:

- **Escrita atômica:** grava num `.tmp` e depois **renomeia**; desligar no meio não corrompe a versão anterior.
- **Verificação:** ao ligar, arquivos `.tmp`, cortados ou com a soma errada são **apagados**.
- **Sem relógio:** a placa não tem data. O arquivo guarda a **idade** da mensagem; a contagem de 72 h e 7 dias continua de onde estava na última gravação.
- Mensagens **incompletas** também são guardadas; o que falta é pedido por NACK.

## Acompanhar o nó: display, log e status

O título do display tem o ID curto do nó. O botão **PRG** alterna as páginas:

| Página | Conteúdo |
|---|---|
| LOG | as últimas 5 linhas do log (as mesmas da serial) |
| STATUS | rádio, contagens de mensagens (P pendentes, I incompletas, E entregues), contadores RX/TX/CRC, fila, RSSI/SNR, usuários BLE, estado da internet |
| TABELA | as 5 mensagens mais recentes: `id estado rem>dest recebidos/total` |

As linhas do log (serial com hora `[hh:mm:ss]`):

| Log | Significado |
|---|---|
| `RX MSG 932D t7 -13dB` | recebeu pelo rádio: tipo, 2 últimos bytes do `msgId`, TTL, RSSI |
| `TX BLK E501 b0 346ms` | transmitiu (com o tempo no ar) |
| `RX CRC invalido` | pacote corrompido descartado pelo CRC do LoRa |
| `VIZINHO 5A3C -40dB` | ouviu a presença de um nó novo ou que voltou |
| `RESUMO envio P3 E5` | mandou a lista do que tem: 3 pendentes e 5 entregues |
| `RESUMO de 5A3C: mando 1, soube de 2 entregues` | comparou com o vizinho |
| `ANTECIPA 2 pendentes` | plano B: reenvia todas as pendentes |
| `NACK E501 falta 1` / `NACK E501: envio 1` | pediu / respondeu blocos faltantes |
| `OK 932D 1>2 28B` | mensagem completa (remetente > destino, bytes) |
| `BLE> MSG 3A68` / `BLE< 3A68 para 2` | pacote vindo do / indo para o dispositivo |
| `REG 2 g0 pend 2` | usuário 2 registrou, 0 grupos, 2 mensagens guardadas |
| `ENTREGUE 932D` | o destinatário confirmou (ou chegou o ACK) |
| `REENVIO D903 #1` | reenvio periódico de pendente |
| `RADIO nao responde` / `RADIO recuperado` | o SX1262 foi reiniciado |
| `BLE travado: derrubo 2` | as notificações não saem; a conexão foi encerrada |
| `NET ligada ao servidor` / `NET sem Wi-Fi` / `NET sem servidor (4)` | estado da ponte de internet |
| `NET> MSG 1A2B t6` | pacote vindo da internet |

## O nó de internet (`ponte_mqtt`)

Com `modo = internet`, uma **tarefa própria** do FreeRTOS cuida de Wi-Fi e MQTT e conversa com o núcleo por duas filas de 24 itens. Ela:

1. conecta ao Wi-Fi (tenta de novo a cada 15 s);
2. pede a **hora** por NTP (necessária para conferir o certificado do servidor) e espera até 10 s;
3. conecta ao servidor MQTT com TLS (certificado da autoridade lido de `ca.pem`), usuário e senha, e assina o tópico;
4. a cada pacote transmitido pelo rádio, publica `id_do_nó(4) pacote`; o que chega do servidor entra na fila de entrada, como se tivesse vindo do rádio.

Se o Wi-Fi ou o servidor caem, o nó continua como nó normal; as mensagens ficam guardadas e atravessam no próximo reenvio. Mais no capítulo 11.

## Dicas de desenvolvimento no firmware

!!! dica "Dica: desenvolva no simulador"
    Qualquer mudança em `lib/nucleo` pode ser testada no PC com `pio test -e native`, com dezenas de nós e tempo virtual. Só depois grave na placa. Foi assim que se achou a maioria dos defeitos de temporização.

!!! dica "Dica: o log é a sua instrumentação"
    Para entender um comportamento, ligue o log em dois nós (dois monitores seriais) e leia em paralelo com o capítulo 4. Se uma linha nova do log for útil, acrescente-a em `no.cpp` e documente em `docs/firmware_no.md`.

!!! exercicio "Exercício 8.1"
    Descreva, em ordem, o que o nó faz entre ligar e estar pronto para receber mensagens. O que muda se não houver cartão?

!!! exercicio "Exercício 8.2"
    Por que o arquivo de uma mensagem é gravado em `.tmp` e depois renomeado? Que problema isso evita?

!!! exercicio "Exercício 8.3"
    Você quer um novo parâmetro no `config.ini` (por exemplo, o intervalo de presença). Liste os lugares do código e da documentação que precisam mudar. (Dica: leia o capítulo 17.)
