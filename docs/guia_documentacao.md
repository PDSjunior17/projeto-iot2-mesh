# Guia para finalizar a documentação

> **Atualização de 2026-11-17:** a maior parte deste guia foi cumprida. O estado atual
> e o que falta estão em [proximos_passos.md](proximos_passos.md); como refazer o
> projeto, em [guia_implantacao.md](guia_implantacao.md); e o material de estudo
> completo, em `guia_completo_rede_lora.pdf`. O que segue é o roteiro original.

Para quem (pessoa ou modelo) for revisar e completar a documentação. O código
e os testes estão prontos no branch `tarefas-finais`; este guia diz **o que já
existe, o que falta escrever e onde conferir cada fato**. Não invente números:
todos os resultados abaixo têm um comando que os reproduz.

## 1. Estado dos documentos

| Arquivo | Estado | O que fazer |
|---|---|---|
| `README.md` | atualizado (estrutura e links) | revisar o "Começo rápido"; citar o aplicativo e o simulador |
| `docs/especificacao_protocolo.md` | atualizado (IDI 6 presença, IDI 7 resumo, eco, fila de transmissão) | revisar a ordem das seções; conferir com `arduino/RedeLoRa/src/protocolo.h` |
| `docs/configuracao.md` | novo, completo | conferir a tabela de chaves com `cartao_sd/config.ini` (gerado pelo firmware) |
| `docs/hardware.md` | atualizado (SD em FSPI, rádio 917/500/SF10) | acrescentar foto/esquema da ligação do SD quando o módulo for montado |
| `docs/firmware_no.md` | atualizado (módulos, logs, persistência RLM2) | revisar a lista de logs (`grep -n 'painel_.log' firmware_no/lib/nucleo/no.cpp`) |
| `docs/regulamentacao.md` | novo | **conferir no texto oficial da Anatel** (o portal estava em manutenção; fontes no fim do arquivo) |
| `docs/no_internet.md` | atualizado em 2026-11-16 (teste com Wi-Fi real, servidor gerenciado) | revisão de texto |
| `docs/criptografia.md` | novo, completo | revisão de texto |
| `docs/arquivos_ipfs.md` | atualizado em 2026-11-16 (túnel com HTTPS) | completar quando houver um servidor em endereço fixo |
| `docs/bibliotecas.md` | reescrito | revisão de texto |
| `docs/aplicativo.md` | novo | completar depois do teste no celular |
| `docs/testes.md` | atualizado em partes | **reorganizar**: virou uma colagem; ver seção 3 deste guia |
| `docs/plano.md` | atualizado em partes | conferir cada fase com a seção 2 deste guia |
| `docs/documentacao_projeto.md` | **desatualizado** | é o documento principal do trabalho; ver seção 4 |
| `docs/proximos_passos.md` | notas de trabalho | apagar ou resumir depois de a documentação estar pronta |
| `cartao_sd/LEIA-ME.txt` | pronto | — |

## 2. O que foi implementado nesta etapa (um commit por item)

Ver `git log --oneline f98b500..tarefas-finais`.

1. **Presença (IDI 6)**: nós se anunciam a cada 20 s; vizinho novo dispara a sincronização. Corrige o defeito "afastar e aproximar".
2. **Núcleo sem hardware** (`firmware_no/lib/nucleo`) e **simulador** (`firmware_no/lib/simulador`).
3. **`config.ini`** no cartão SD ou na memória interna; **cartão SD** guarda as mensagens (formato RLM2); aviso de "sem espaço" (erro 3).
4. **Nó de internet**: Wi-Fi + MQTT (`firmware_no/src/ponte_mqtt.*`), servidor em `servidor/mqtt`.
5. **Anatel**: padrão do rádio 917 MHz / 500 kHz / SF10; salto de frequência não é necessário com 500 kHz.
6. **Sincronização (IDI 7)**: resumo de IDs; controle com prioridade na fila de transmissão.
7. **Criptografia nível 1** em C++ (Monocypher) e Dart (`cryptography`).
8. **Arquivos por IPFS**: `servidor/ipfs`, `arquivo.*` nas duas bibliotecas.
9. **Exemplos ESP32**: `ola_rede`, `chat_serial` (com criptografia), `estacao_sensor`; **eco** (repetição rápida na origem).
10. **Aplicativo de mensagens** (`flutter/rede_lora/example`).

Correções de protocolo encontradas pelo simulador (vale destacar em "lições aprendidas"):
anúncios de presença sincronizados; manutenção de 1 s em fase; saída simultânea do
silêncio de 500 ms; controle preso atrás de dados na fila; perda no primeiro salto só
recuperada em 2 min; `exigirCriptografia` aceitava mensagem em claro; biblioteca Dart
dizia "conectado" antes do registro; rádio e cartão SD no mesmo barramento SPI.

## 3. Resultados de teste (com o comando que reproduz)

| O quê | Resultado em 2026-11-14 | Comando |
|---|---|---|
| Protocolo, criptografia, rede simulada e exemplo ESP32 (C++) | 50 de 50 | `cd firmware_no && pio test -e native` |
| Biblioteca Dart (protocolo, criptografia, arquivos) | 48 de 48 | `cd flutter/rede_lora && flutter test` |
| Aplicativo (serviço e telas, sem hardware) | 19 de 19 | `cd flutter/rede_lora/example && flutter test` |
| Biblioteca Dart com BLE real, 2 nós | 16 de 16 | `flutter run -d linux -t lib/teste_ble.dart --dart-define=NO_A=... --dart-define=NO_B=...` |
| Aplicativo com BLE real, 2 nós | 18 de 18 | idem com `-t lib/teste_app.dart` |
| Servidor MQTT (segurança) | 7 de 7 | `servidor/mqtt/testar.sh` |
| Servidor IPFS | 12 de 12 | `servidor/ipfs/testar.sh` |
| IPFS ponta a ponta (Dart + servidor real) | 5 de 5 | `dart run tool/teste_ipfs.dart http://localhost:8090 <token>` |
| Firmware do nó e exemplos ESP32 | compilam | `pio run -e no_lora`; `firmware_usuario` |

Antes de publicar os números, **rode de novo** e use os valores que saírem.

Sugestão de estrutura para `docs/testes.md`: (1) como rodar tudo; (2) testes no PC —
protocolo, criptografia, rede simulada (tabela de cenários já existe), exemplo ESP32,
biblioteca Dart, aplicativo; (3) testes com hardware — BLE real, bancada com 3 placas
(`tools/teste_bancada.py`, **não foi repetido nesta etapa**); (4) servidores; (5) o que
não foi testado.

## 4. `docs/documentacao_projeto.md` (o que atualizar)

- **Tabela de requisitos (RF/RNF)**: RF-08 (reenvio/expiração: agora testado em tempo
  virtual, 72 h e 7 dias), RF-11 (cartão SD: lógica testada no simulador, módulo não ligado),
  RF-12 a RF-15 (feitos; alguns já marcados), requisitos novos: configuração por arquivo,
  nó de internet, aplicativo.
- **Decisões de projeto**: acrescentar — MQTT com TLS/ACL em vez de servidor próprio;
  500 kHz para dispensar o salto; presença + resumo em vez de reenviar tudo; núcleo
  independente de hardware para simular; identidade por chave pública; referência de
  arquivo em 66 bytes; configuração em INI.
- **Seção 9 ("O que ainda falta")**: reescrever com a lista da seção 5 abaixo.
- **Lições aprendidas**: ver o fim da seção 2.
- **Prova de conceito e aplicações (9.4)**: ainda não escritas. Material disponível: o
  roteiro de bancada em `docs/bibliotecas.md`, o "primeiro uso" em `docs/aplicativo.md`, o
  exemplo `estacao_sensor`, as imagens em `docs/imagens/`.
- **Glossário**: acrescentar presença, resumo, eco, nó de internet, código de contato,
  referência de arquivo, grupo privado.

## 5. O que NÃO foi feito ou testado (dizer com clareza)

- Cartão SD: detectado e `config.ini` lido na placa em 2026-11-16; gravação e recuperação das mensagens só no simulador (falta soldar os pinos do módulo).
- Nó de internet: testado com Wi-Fi real em 2026-11-16 (16 de 16); falta o Wi-Fi caindo e voltando no meio de uma conversa.
- Aplicativo num celular Android, leitura de QR pela câmera e envio de arquivo pela interface.
- HTTP de arquivos no ESP32; `estacao_sensor` e `ola_rede` gravados numa placa.
- Mais de um salto e 3 conexões BLE com hardware (só no simulador).
- Teste de alcance em campo; teste de afastar/aproximar em campo com o firmware novo.
- Servidores num endereço fixo e sempre ligado (MQTT está num plano gratuito gerenciado; arquivos, no notebook por túnel com HTTPS).
- Salto de frequência (decidido não fazer: 500 kHz dispensa).
- Texto oficial atual do Ato 14.448 não foi conferido (portal fora do ar).

## 6. Cuidados

- Português, frases diretas, sem prometer o que não foi testado.
- Os valores padrão (tempos, limites) estão em `firmware_no/lib/nucleo/configuracao.h`;
  se o texto e o código divergirem, vale o código.
- `cartao_sd/config.ini` e `docs/imagens/*.png` são **gerados** (um teste falha se
  ficarem diferentes do que o código produz): não editar à mão.
- Os vetores `test_vectors/*.json` são gerados por `tools/gerar_vetores*.py`.
