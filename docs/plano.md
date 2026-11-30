# Plano de ação

Legenda: ✅ feito e testado · 🟡 feito, falta testar · ⬜ a fazer

## Fase 0 — Fundação ✅
- ✅ Repositório, estrutura de pastas, especificação (`docs/especificacao_protocolo.md`)
- ✅ Vetores de teste compartilhados C++/Dart (`tools/gerar_vetores.py`)
- ✅ Testes nativos C++ e testes Dart

## Fase 1 — Rádio entre dois nós ✅
- ✅ SX1262 a 917 MHz, SF10/BW500, CRC-16 do LoRa
- ✅ Recepção por interrupção, RSSI + CAD antes de transmitir, atrasos aleatórios

## Fase 2 — Lógica do nó, nível 0 ✅
- ✅ Flooding com TTL e deduplicação
- ✅ Mensagem única (IDI 0) e em blocos (IDI 2 + IDI 1), remontagem fora de ordem
- ✅ NACK (IDI 5) e resposta com supressão
- ✅ ACK (IDI 4), registro de entregue
- 🟡 Reenvio periódico com variação e supressão, expiração 72 h / 7 dias
- 🟡 Presença (IDI 6): vizinho que volta ao alcance dispara o reenvio das pendentes; rádio e fila BLE se recuperam sozinhos (passa no simulador; falta repetir o teste de afastar/aproximar em campo)

## Fase 3 — Armazenamento e configuração 🟡
- ✅ Tabela em RAM com limite de memória e aviso de "sem espaço" (erro 3)
- 🟡 Cartão SD: detectado ao ligar e `config.ini` lido do cartão na placa (2026-11-16); gravação das mensagens só no simulador — falta soldar os pinos do módulo e testar
- ✅ `config.ini` no cartão ou na memória interna (testado na placa pela serial)

## Fase 4 — BLE no nó ✅
- ✅ Serviço GATT, registro, entrega das guardadas, confirmação, eventos
- ✅ Grupo com 1 membro em outro nó (teste BLE do Flutter)
- 🟡 Várias conexões ao mesmo tempo (até 3) e grupos com vários membros (passam no simulador)

## Fase 5 — Bibliotecas do usuário
- ✅ C++ Arduino (ESP32): núcleo sem BLE (testável no PC), reconexão automática, exemplos `ola_rede`, `chat_serial` e `estacao_sensor` (este testado no simulador; falta gravar num ESP32)
- ✅ Dart/Flutter no Linux: testado com BLE real nos 2 nós (`example/lib/teste_ble.dart`, 3 de 3)
- ✅ Biblioteca Dart: 48 de 48 testes (2026-11-13)
- 🟡 Aplicativo de mensagens (conversas, ✓/✓✓, contatos por código/QR, grupos, arquivos, fila sem nó): 15 de 19 testes neste computador (4 comparações de imagem falham por renderização, ver `docs/testes.md`); 18 de 18 com BLE real no Linux
- 🟡 Android: o APK compila; falta instalar num celular e testar

## Fase 6 — Integração ✅ (2 nós)
- ✅ Teste de bancada automatizado (`tools/teste_bancada.py`)
- ✅ Simulador no PC com a lógica do firmware: múltiplos saltos, grupos, 3 conexões, longa duração (`docs/testes.md`)
- ⬜ Teste de alcance em campo (potência maior, antenas, RSSI/SNR por distância)

## Fase 7 — Nível 1 (criptografia) ✅
- ✅ Mensagem individual: X25519 + XChaCha20-Poly1305 (Monocypher no C++, `cryptography` no Dart), com autenticação do remetente
- ✅ ID do usuário = 4 primeiros bytes do hash da chave pública; código de contato `RL1:...` (o QR fica no app)
- ✅ Grupo privado: chave derivada de nome + senha (Argon2id); grupo público só com ID
- ✅ Vetores comuns gerados com a libsodium; testado no simulador e nas 2 placas

## Fase 8 — IPFS ✅ (servidor local com endereço público por túnel)
- ✅ Servidor em Docker: kubo + API (token, limite, retenção), 12 de 12 no `testar.sh`
- ✅ IDI 3 de ponta a ponta em C++ e Dart: arquivo cifrado no aparelho, referência de ~60 B pela rede
- ✅ Endereço público com HTTPS por túnel da Cloudflare (2026-11-16, 5 de 5 no `teste_ipfs.dart`); só com o notebook ligado
- ⬜ Servidor num endereço fixo e sempre ligado; testar o HTTP no ESP32

## Fase 9 — Sincronização ✅
- ✅ Presença (IDI 6) + resumo de IDs (IDI 7): ao encontrar um vizinho e a cada 30 min com a rede parada, cada nó manda só o que falta ao outro; testado no simulador e visto nas 2 placas

## Fase 10 — Conformidade Anatel ✅
- ✅ Com 500 kHz de banda (item 10.3 do Ato 14448) o salto não é necessário; padrão do rádio ajustado (`docs/regulamentacao.md`)

## Nó de internet ✅
- ✅ Lógica no nó (`IPonte`) testada no simulador
- ✅ Servidor MQTT em Docker com senha, TLS e ACL (`servidor/mqtt`, 7 de 7 no `testar.sh`)
- ✅ Wi-Fi + MQTT no firmware (`ponte_mqtt`): 2 nós com Wi-Fi real e servidor na nuvem (EMQX Cloud), isolados no rádio, 16 de 16 em 2026-11-16 (`docs/testes.md`, seção 4.1)
- ⬜ Wi-Fi que cai e volta no meio de uma conversa

## Estação de monitoramento 🟡
- ✅ Receptor (MQTT → Firestore) em Docker, com confirmação só depois de gravar (2026-11-17, leitura simulada)
- ✅ Site com login em https://rede-lora.web.app: estações, valores atuais e gráficos em tempo real; regras do banco fechadas (só lê quem está em `/admins`)
- ⬜ Estação real (`estacao_sensor` num ESP32) e sensores de verdade
- ⬜ Análise de dados e comandos automáticos no receptor; hora da medição

## Energia ⬜
- ⬜ Porcentagem da bateria no display
- ⬜ Deep sleep configurável (`[energia]`) para estações e nós de ponta

## Futuro
- Gateways / LoRaWAN, VLANs e redes privadas
