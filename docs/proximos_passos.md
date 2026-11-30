# Próximos passos (situação em 2026-11-17)

Branch: `tarefas-finais`. Para refazer tudo do zero até este ponto, siga o
[guia de reprodução](guia_implantacao.md). Para entender as tecnologias e
desenvolver mais, leia o guia completo em PDF (`docs/guia_completo_rede_lora.pdf`,
gerado por `docs/livro/construir.sh`).

## Feito
- Rede LoRa de mensagens assíncronas (flooding com TTL, guarda e entrega, ACK/NACK, presença e resumo).
- Cartão SD + `config.ini` + simulador da rede; SD testado nas duas placas em 2026-11-18 (mensagens recuperadas após reinício e após cortar a energia).
- Criptografia ponta a ponta (nível 1) em C++ e Dart.
- Arquivos por IPFS, com servidor em Docker e endereço HTTPS por túnel da Cloudflare.
- Nó de internet com Wi-Fi real e servidor MQTT gerenciado (EMQX Cloud): 16 de 16, isolado no rádio.
- Aplicativo de mensagens (Android e Linux); no Android, usado num celular e num tablet.
- Aplicativo: foto e vídeo abrem na conversa; botão baixa para `Download/Rede Lora` (testado no celular em 2026-11-18, inclusive com arquivos grandes; o APK instalado é anterior à correção da cifra para arquivos de centenas de MB).
- Estação de monitoramento: receptor em Docker, Firestore e site com login em
  https://rede-lora.web.app (testado com leituras simuladas; [detalhes](estacao_monitoramento.md)).

## Falta, por depender de hardware ou de você
| Tarefa | Depende de |
|---|---|
| Estação real: `estacao_sensor` no ESP32, leitura até o site | ESP32 DevKit (ainda sem a placa) |
| Sensores reais (qual sensor, ligação, calibração) | sensores e definição |
| Bateria: medir e mostrar a % no display | bateria LiPo ligada à Heltec |
| Afastar e aproximar os nós; mais de um salto; 3 conexões BLE | 3ª placa e saída de bancada |
| Alcance em campo; longa duração (dias ligado) | saída de campo; bancada ligada por dias |
| Wi-Fi que cai e volta no meio de uma conversa pelo nó de internet | observação |
| Cronograma na documentação | as datas do trabalho |
| Merge na `master` | você, depois de testar |

## Falta, e pode ser feito sem hardware
1. **Análise e ações no receptor**: limites configuráveis, alertas no site, comandos de volta à estação.
2. **Deep sleep** (`[energia]` no `config.ini`): `deep_sleep`, `acordado_s`, `dormindo_s`; testar no simulador.
3. **Hora da medição** junto com a leitura (número de sequência e há quanto tempo mediu).
4. **Renovar os resultados dos testes do PC** (os números são de 2026-11-13) e decidir sobre as 4 comparações de imagem do aplicativo.
5. **Documentação**: cenários de aplicação com passos, diagramas dos fluxos, conferir o texto da Anatel (Ato 14.448 e Resolução 680).
6. **Limpeza**: apagar do Firestore as leituras de teste da estação `000000E5`; apagar o usuário `teste` do EMQX.
7. **Endereço fixo** para os servidores (hoje: MQTT num plano gratuito; arquivos no notebook, por túnel).
   **Decidir mais para o final (2026-11-18: por ora fica como está, com o endereço do túnel digitado à mão no app).** O túnel gratuito muda de endereço quando o container reinicia. Opções analisadas:
   - **Descoberta por MQTT:** um anunciador no servidor lê o endereço em `localhost:20241/quicktunnel` do `cloudflared` e publica com *retain* em `redelora/campus/arquivos`; o app conecta, assina, recebe a URL e testa `/saude`. Exige pacote MQTT no app, usuário MQTT só de leitura nesse tópico (ACL no EMQX) e *Last Will* no anunciador. Cerca de uma tarde. Sem conta nem domínio novos.
   - **Túnel nomeado da Cloudflare:** endereço fixo, sem cota de banda conhecida, mas precisa de um domínio próprio (poucos reais por ano).
   - **ngrok grátis:** 1 GB de saída por mês, cabem uns 5 arquivos de 200 MB; só serve para arquivos pequenos. **Tailscale Funnel:** limite de banda não divulgado. **DuckDNS:** descartado (exige porta aberta, IP público e certificado).
   - **Melhoria futura:** trocar o token único por assinatura de envio com chave pública por aparelho (Ed25519), para poder revogar um usuário sem trocar o token de todos.
   - Recomendação: MQTT retido se for ficar grátis; túnel nomeado se aceitar pagar o domínio.

## Ideias para analisar mais tarde
- **Site com blocos personalizáveis (2026-11-18):** painel inicialmente vazio; o botão "+" abre um formulário (título, estação, grandeza, tipo de exibição, período, análise e parâmetros) e o bloco vira um cartão com o resultado. A configuração fica no Firestore em `paineis/{uid}/blocos/{id}` (regra nova: só administradores gravam). Etapas propostas: (1) exibição e análises simples no navegador (último valor, média, mínimo, máximo, tendência, limite); (2) alertas e análises pesadas no receptor, gravando em `estacoes/{id}/analises`; (3) previsão e detecção de anomalia. Cuidados: cota de leituras do Firestore (blocos da mesma estação compartilham uma leitura), só valores numéricos por enquanto, validar a chave escolhida. Falta decidir quais análises primeiro e se um bloco usa mais de uma estação.

## Decisões já tomadas
- Nó de internet por MQTT com TLS e senha; sem SD, o `config.ini` vem da memória interna.
- AWS descartada (não é exigência do trabalho): MQTT no EMQX Cloud, arquivos no notebook por túnel, banco e site no Firebase (plano gratuito).
- Deep sleep só para estações e nós de ponta, configurável; o nó do aplicativo de mensagens fica sempre ligado.
- Análise de dados no receptor (back), não nas Cloud Functions (exigem plano pago).
- Commits: um por tarefa, no branch `tarefas-finais`; o merge na `master` é seu.

## Rede LoRa v2 (2026-11-22)
Cópia unificada (conversas + feed + moderação + comentários + curtidas) em `flutter/rede_lora_v2/`, sem alterar os originais. Ver `flutter/rede_lora_v2/README.md`. Falta testar no celular (APK normal e admin) e decidir se o `feed/` e o `example/` antigos saem.
