---
topo:
- Internet das Coisas II
titulo: Roteiro do vídeo e da apresentação
subtitulo: Rede LoRa com Estação de Monitoramento IoT – até 5 minutos, todos os integrantes
rodape:
- Dezembro de 2026
cabecalho: Rede LoRa – Roteiro do vídeo
---

# 1. Antes de gravar (checklist)

1. **Servidores no ar.** Abra https://34-196-221-113.sslip.io/saude (deve responder `{"ok": true}`). Se a AWS estiver fora, ligue o receptor reserva no notebook: `cd servidor/receptor && docker compose up -d`.
2. **Nó de internet (Heltec E514)** ligado, com o Wi-Fi configurado. O OLED deve mostrar "NET ligada ao servidor".
3. **Estação (ESP32 com botão, LDR e display)** ligada. Pela serial, deve mostrar "Conectado ao no".
4. **Site** aberto e logado em https://rede-lora.web.app, com a estação 000000E8 selecionada e o período "Últimas 6 horas".
5. **App "Estação LoRa"** instalado no celular (`estacao-lora.apk`) e logado com a mesma conta do site.
6. Lanterna de um segundo celular, para o sensor de luz.
7. Para a demonstração da rede pura: o app de mensagens (`rede-lora-v2.apk`) num celular e um segundo nó ligado.

# 2. Roteiro (5 minutos)

| Tempo | Quem | O que mostrar | Fala (resumo) |
|---|---|---|---|
| 0:00–0:40 | Paulo | Slide ou diagrama de arquitetura | Problema: IoT sem internet. Solução: rede LoRa mesh própria, em que só um nó precisa de internet. Arquitetura da apostila: dispositivo → MQTT/TLS → AWS → Firestore → site e app. |
| 0:40–1:30 | Charles | A estação na bancada e o diagrama elétrico | Hardware: ESP32, LDR com divisor de 10 kΩ, botão e display de 7 segmentos. Nós Heltec V3 e ESP32 + SX1276 a 917 MHz. Bateria Li-Po e caixa 3D. |
| 1:30–2:30 | Rafael | Site: painel, gráfico de luminosidade e **análise de dados** | Apertar o botão: os cliques sobem no site. Lanterna no LDR: a luminosidade vai a ~80 % e a análise aponta a tendência. Mostrar estatísticas, frases automáticas e "Exportar CSV". |
| 2:30–3:20 | Rafael | Site → display e **app mobile** | No site: "Mostrar no display" com 7; o display muda em ~10–20 s e o comando aparece como "respondido". No app: ler a estação, mudar o display para 3 e zerar a contagem. |
| 3:20–4:10 | Paulo | Segurança e o caminho dos dados | Login e regras do Firestore; MQTT com TLS e uma conta por nó; criptografia ponta a ponta; lista fechada de comandos; segurança do hardware (sem senhas no firmware; Secure Boot como próximo passo). |
| 4:10–4:50 | Paulo | App de mensagens (rápido) e Scrum | A mesma rede leva mensagens entre pessoas, com criptografia. Quatro sprints, backlog e burndown. |
| 4:50–5:00 | todos | — | Encerramento e agradecimento. |

# 3. Dicas de gravação

- Grave cada parte separadamente e junte depois. Um celular na horizontal, apoiado, basta.
- Para a tela do site e do app, use a gravação de tela do computador e do celular. Mostre a estação física em plano fechado quando o display mudar.
- Os comandos levam até ~25 s: o receptor consulta a cada 15 s. Comece a fala logo depois de clicar e corte a espera na edição.
- Exporte em MP4 (H.264, 1080p) com até 5 minutos e coloque na pasta **Vídeo&Fotos**, junto com fotos da montagem.

# 4. Depois da apresentação

- **Encerrar a AWS para não gerar custos:** no console EC2, *Terminate* a instância **e** *Release* o IP elástico 34.196.221.113. Um IP elástico solto é cobrado.
- Opcional: apagar as contas MQTT de teste no EMQX Cloud.
