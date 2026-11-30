# Gabarito do módulo 18: Projeto integrador

!!! gab "Não leia antes de tentar"
    Este módulo é aberto: não há uma única resposta. Abaixo estão os cálculos de referência e uma rubrica de autoavaliação.

## Derivação guiada

**D1.**
(a) Latência = 0,04 (BLE nas duas pontas) + n·(0,308 + atraso). Típica (atraso médio 0,6 s): 1 salto **0,95 s**; 2 saltos **1,86 s**; 3 saltos **2,76 s**. Pior caso (atraso 1,2 s): **1,55 s**, **3,06 s**, **4,57 s**.
(b) Pela internet (TLS já aberto, RTT 80 ms, metade em cada sentido): 0,04 + 0,04 + 0,04 ≈ **0,16 s**, cerca de 17 vezes menor que três saltos típicos (2,76 s). Isso vale para nós ligados à ponte nos dois lados.
(c) 2 930 bytes com 110 bytes úteis por bloco (cabeçalho de 18 bytes): ⌈2 930/110⌉ = **27 blocos**; tempo no ar 27·0,3077 = **8,3 s**; com 30 ms entre pacotes, mais 0,8 s: ≈ **9,1 s por salto** (mais os atrasos entre mensagens diferentes).

**D2.**
(a) Cada original gera 1 + r transmissões: G = N(1 + r)·0,3077/T; sucesso por transmissão ≈ e^(−2G).
(b) G = 0,1; T = 300; r = 3: N = 0,1·300/(0,3077·4) = **24 nós**.
(c) r = 1,5: N = 30/(0,3077·2,5) = **39 nós** (≈ 60% a mais).

**D3.**
(a) 2 000/15 = **133 h ≈ 5,6 dias**.
(b) Corrente média = (80·5 + 0,15·595)/600 = **0,815 mA**; com eficiência de 85%, a corrente da bateria ≈ 0,959 mA e a autonomia ≈ 2 085 h ≈ **87 dias** (sem perda de eficiência: 102 dias).
(c) A fase ativa responde por 82% da carga: reduzir o tempo ativo e a frequência de envio rende mais; potência de transmissão e tela vêm depois.

**D4.**
(a) 216 bytes por mensagem (módulo 10) × 5 × 1 440 = **1,56 MB/dia**.
(b) 7 · 1 440 · 2 = **20 160**; com lotes de 30 minutos: 7 · 48 · 2 = **672**.
(c) 50 MB a ≈ 35 Mbit/s: **≈ 11,9 s**; 20 envios/dia × 30 dias × 50 MB = **30 GB** no regime estacionário (mais que um disco pequeno: reduza a retenção ou o limite por arquivo).

**D5.** (exemplo)

| Falha | Efeito | Detecção | Recuperação |
|---|---|---|---|
| Wi-Fi do nó cai | ponte para; rádio continua | registro de erro, ausência de ACK | reconexão com recuo; mensagens ficam guardadas na tabela |
| Broker fora do ar | sem ponte entre regiões | falha de conexão | reconexão; reenvio por rádio e retenção |
| Túnel reiniciado | endereço novo | falha no `/saude` | descoberta do novo endereço ou configuração manual |
| Certificado trocado | TLS recusado | erro de verificação | atualizar a âncora; usar raiz fixada |
| Relógio errado | TLS recusa (certificado "ainda não válido") | mensagem de erro, comparação com NTP | sincronizar antes do TLS |
| Cota do Firestore esgotada | receptor não confirma | erro da API | acumular em disco e reenviar |
| SD corrompido | tabela perdida | erro de leitura no boot | usar a RAM e avisar; trocar o cartão |
| Bateria fraca | reinícios | leitura do ADC | alerta e desligamento controlado |
| Duplicatas | mensagem repetida | identificador já visto | descartar por deduplicação |

Ponto único de falha: o **nó de ponta do usuário** (um celular só conectado a uma placa); redundância barata: um segundo nó por região. Falhas recuperadas sem perda: queda de Wi-Fi, do broker, de BLE no meio da mensagem (por identificador e armazenar-e-encaminhar). Perdem mensagens: expiração além da retenção, corrupção do cartão sem cópia.

## Problemas

**A1–A4.** Veja D1, D3 e D5; A4: estrutura de repositório com pastas por componente, ambientes de teste no PC, vetores de teste compartilhados e `.gitignore` de segredos e artefatos.

**B1–B3, C1–C2.** Respostas abertas. Critérios: simulador reproduz o exemplo resolvido em ±10%; plano de testes com requisito → teste; página B3 com os formatos em cada ligação; expansão com especificação e riscos; relatório com orçamentos e limitações honestas.

## Exemplo resolvido (conferência)

3 nós em linha: ≈ **1,86 s** típico (dois saltos); pior caso **3,06 s**; confirmação ≈ 1,5 s; latência até o remetente saber ≈ **3,4 s**. Carga do canal ≈ 0,009 (praticamente livre).

## Rubrica do projeto (0 a 2 por item)

| Critério | 0 | 1 | 2 |
|---|---|---|---|
| Mensagem curta A→B em < 5 s e confirmada em < 10 s | não funciona | funciona com ajuda | funciona e medido |
| Mensagem longa íntegra | não | às vezes | sempre, com hash |
| Arquivo de 10 MB cifrado e aberto | não | com falhas | sempre, com hash |
| Ponte MQTT isolada no rádio ≥ 99% em 100 mensagens | não | 90 a 98% | ≥ 99% |
| Leitura no painel e 2 gravações | não | só uma parte | sim |
| Tabela volta do cartão | não | às vezes | sempre |
| Testes de falha documentados | nenhum | alguns | todos do D5 |
| Expansão cumpre seus critérios | não | parcial | sim |

Pontuação ≥ 13 de 16: domínio do módulo. Abaixo disso, volte aos módulos indicados na retrospectiva.

## Quiz

Respostas esperadas: (1) celular ↔ BLE (GATT) ↔ nó ↔ LoRa (CSS) ↔ nó ↔ BLE; e nó ↔ Wi-Fi/TLS/MQTT ↔ broker ↔ receptor ↔ Firestore (HTTPS) ↔ painel; arquivos: celular ↔ HTTPS ↔ túnel ↔ servidor ↔ IPFS. (2) 0,04 + n·(T_ar + atraso). (3) G = N(1 + r)T_ar/T; sucesso e^(−2G). (4) média ponderada; C/Ī. (5) Wi-Fi, túnel, BLE. (6) o nó de ponta do usuário. (7) entrega eventual com confirmação, sigilo ponta a ponta, sem ordem global garantida. (8) Metadados (tamanho, horário, quem fala com quem no trecho); o conteúdo só se não estiver cifrado.
