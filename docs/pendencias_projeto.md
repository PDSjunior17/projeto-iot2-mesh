# O que ainda precisa ser feito no projeto

Situação em 2026-11-23. Documento de acompanhamento: o que está feito, o que
falta, quem toca cada item e o que depende de quê. Os detalhes técnicos de
cada parte estão nos documentos citados em cada seção.

## 1. Situação do repositório (antes de qualquer entrega)

- **Nada está no GitHub.** O repositório local não tem remote configurado
  (`git remote -v` vazio). O último commit é `4e836e2` (livro de estudo, na
  branch `feed-publico`).
- **Alterações não commitadas:**

| Caminho | Situação | Ação sugerida |
|---|---|---|
| `docs/estacao_monitoramento.md` | modificado | commitar |
| `docs/proximos_passos.md` | modificado | commitar |
| `docs/estacao_monitoramento.pdf` | novo | commitar (ou ignorar, se for gerado) |
| `docs/como_funciona/` e `docs/como_funciona_rede_lora.pdf` | novo | commitar |
| `docs/feed_publico.md` | novo | commitar |
| `docs/aws/` e `docs/pendencias_projeto.md` (e PDFs) | novo | commitar |
| `flutter/rede_lora/feed/` | novo | commitar (aplicativo alternativo) |
| `flutter/rede_lora_v2/` | novo | commitar depois do teste (ver seção 3) |
| `servidor/anunciador/` | **novo, necessário para a AWS** | commitar já |
| `servidor/agentes/` | novo | decidir se entra no repositório |

- **Branches.** Está em `feed-publico`. A documentação fala em `tarefas-finais`
  (o mesmo commit). O merge na `master` é decisão sua, depois do teste.
- **Decisão a registrar.** A AWS volta a ser usada para os servidores (ver
  `docs/aws/integracao_aws.md`). Os textos que dizem "AWS descartada" precisam
  ser atualizados (`docs/documentacao_projeto.md` D-34, `docs/proximos_passos.md`,
  `docs/como_funciona/04_tecnologias.md`).

## 2. Feito

- Rede LoRa de mensagens assíncronas (flooding com TTL, guarda e entrega,
  ACK/NACK, presença, resumo).
- Cartão SD e `config.ini`, testados nas duas placas (2026-11-18).
- Criptografia ponta a ponta (nível 1) em C++ e Dart.
- Nó de internet com Wi-Fi real e MQTT com TLS no EMQX Cloud, 16 de 16 testes
  isolados no rádio (2026-11-16).
- Arquivos por IPFS, com servidor em Docker e endereço por túnel. Testado no
  celular e no tablet, com arquivos de até 200 MB.
- Aplicativo de mensagens (Android e Linux): foto, vídeo e download, testados
  no celular (2026-11-18).
- Receptor da estação em Docker, gravando no Firestore; site com login em
  https://rede-lora.web.app, testado com leituras simuladas.
- Anunciador do endereço do servidor de arquivos (publica no MQTT).

## 3. Falta testar

| Item | Depende de | Responsável |
|---|---|---|
| Testar `flutter/rede_lora_v2/` no celular (APK normal e admin) e decidir se `feed/` e `example/` antigos saem | um celular | Paulo |
| Instalar o APK atual com a correção da cifra para arquivos grandes | celular | Paulo |
| Migração para a AWS (passo a passo em `docs/aws/integracao_aws.md`) | conta AWS, domínio | Paulo |
| Estação real: `estacao_sensor` no ESP32, leitura até o site | ESP32 DevKit (ainda sem a placa) | Charles e Rafael (ver `docs/equipe_estacao.md`) |
| Sensores reais (qual sensor, ligação, calibração) | sensores | Charles |
| Bateria: medir e mostrar a porcentagem no display do nó | bateria LiPo ligada à Heltec | Charles |
| Afastar e aproximar os nós; mais de um salto; 3 conexões BLE | terceira placa e local de teste | Paulo |
| Alcance em campo e longa duração (dias ligado) | saída de campo | Paulo |
| Wi-Fi que cai e volta no meio de uma conversa pelo nó de internet | observação | Paulo |

## 4. Falta, e pode ser feito sem hardware

### 4.1 Infraestrutura

1. **Migrar os servidores para a AWS** (`docs/aws/integracao_aws.md`). Inclui o
   endereço fixo do servidor de arquivos, que resolve o item 7 de
   `docs/proximos_passos.md`.
2. **Configurar um remote Git** e commitar as alterações da seção 1.
3. **Backup:** snapshots do EBS e cópia cifrada dos segredos (depois da AWS).
4. **Limpeza:** apagar do Firestore as leituras de teste da estação `000000E5`
   e o usuário `teste` do EMQX.

### 4.2 Receptor e estação (software)

5. **Análise e ações no receptor:** limites configuráveis, alertas no site e
   comandos de volta para a estação (`led on`, `intervalo`, `ler`).
6. **Hora da medição** junto com a leitura: número de sequência e há quanto
   tempo a leitura foi feita. Exige mudança no formato da mensagem da estação
   (`Estacao.h`) e no receptor. Ver a seção de dados em
   `docs/estacao_monitoramento.md`.
7. **Blocos personalizáveis no site** (ideia em `docs/proximos_passos.md`):
   etapa 1 com análises simples no navegador; etapas seguintes no receptor.

### 4.3 Nó e energia (firmware)

8. **Deep sleep** (`[energia]` no `config.ini`): `deep_sleep`, `acordado_s`,
   `dormindo_s`. Testar no simulador antes de ir para a placa.
9. **Renovar os resultados dos testes do PC** (os números são de 2026-11-13) e
   decidir sobre as 4 comparações de imagem do aplicativo.

### 4.4 Documentação

10. **Cenários de aplicação** com passos, diagramas dos fluxos e cronograma
    (precisa das datas do trabalho).
11. **Conferir o texto sobre a Anatel** (Ato 14.448 e Resolução 680).
12. **Atualizar a documentação da AWS** (passo 15 de `docs/aws/integracao_aws.md`).
13. **Livro de estudo e guia em PDF:** regenerar depois das mudanças
    (`docs/livro/construir.sh`).

### 4.5 Aplicativo

14. **Feed público:** testar no celular (`flutter/rede_lora/feed/`, ver
    `docs/feed_publico.md`).
15. **Rede LoRa v2:** o item 3 acima.

## 5. Dependências

```
Conta AWS + domínio ─▶ migração ─▶ endereço fixo ─▶ atualizar documentação
                                        │
Remote Git ─▶ commits ─▶ merge na master (Paulo, após testes)
                                        │
ESP32 + sensores ─▶ estação real ─▶ bateria ─▶ deep sleep
                         │
            análise e alertas no receptor ─▶ blocos no site
```

Os itens de software da estação (receptor, site) não esperam o hardware: podem
ser testados com `tool/simular_estacao.dart`.

## 6. Decisões já tomadas

- Nó de internet por MQTT com TLS e senha; sem SD, o `config.ini` vem da
  memória interna.
- MQTT no EMQX Cloud (sem mudança por enquanto); banco e site no Firebase
  (plano gratuito).
- Servidores de arquivos, receptor e anunciador vão para a AWS (2026-11-23).
- Deep sleep só para estações e nós de ponta, configurável; o nó do aplicativo
  fica sempre ligado.
- Análise de dados no receptor, não nas Cloud Functions (exigem plano pago).
- Commits: um por tarefa; o merge na `master` é decisão do Paulo.

## 7. Documentos relacionados

- `docs/aws/integracao_aws.md`: migração dos servidores para a AWS.
- `docs/equipe_estacao.md`: tarefas do Charles (hardware) e do Rafael (software)
  na estação de monitoramento.
- `docs/estacao_monitoramento.md`: como a estação funciona e como implantar.
- `docs/proximos_passos.md`: lista anterior, mantida como histórico.
