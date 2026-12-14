---
topo:
- PUC Minas – Pontifícia Universidade Católica de Minas Gerais – Unidade Lourdes
- Internet das Coisas II – Prof. Júlio C. D. Conway
titulo: Metodologia Ágil (Scrum)
subtitulo: Rede LoRa de Mensagens Assíncronas com Estação de Monitoramento IoT
autores:
- Paulo Dimas (líder do grupo / Scrum Master)
- Charles Santos de Souza Meira
- Rafael Vilaça
rodape:
- Dezembro de 2026
cabecalho: Rede LoRa – Metodologia Ágil (Scrum)
---

# 1. Como o Scrum foi aplicado

O grupo organizou o trabalho em **quatro sprints**, como pede a apostila. Ao fim de cada sprint, o incremento foi mostrado em laboratório. O backlog e o registro do andamento ficaram no repositório Git:

- **commits** com mensagens descritivas, que datam cada entrega;
- **documentos de próximos passos e pendências**, que funcionaram como backlog vivo (`docs/proximos_passos.md`, `docs/pendencias_projeto.md`);
- **documento de divisão de tarefas da estação** (`docs/equipe_estacao.md`), com um "critério de pronto".


# 2. Papéis

| Papel | Quem | Responsabilidades |
|---|---|---|
| Product Owner | Paulo Dimas, com o professor como cliente | Prioriza o backlog a partir dos requisitos da apostila e das demonstrações em laboratório |
| Scrum Master / líder do grupo | Paulo Dimas | Cumprimento do cronograma, remoção de impedimentos, integração das partes, revisão de código |
| Time de desenvolvimento | Paulo Dimas | Código dos nós LoRa, protocolo, servidores e nuvem (AWS, MQTT, IPFS, receptor) |
| | Charles Santos de Souza Meira | Estação de monitoramento: hardware e firmware |
| | Rafael Vilaça | Site e aplicativo mobile da estação; projeto Firebase |

# 3. Artefatos

## 3.1 Product backlog

Pontos de história em escala de Fibonacci (1, 2, 3, 5, 8, 13), estimados pelo esforço relativo. Total do projeto: **160 pontos**.

| ID | História (como… quero… para…) | Pontos | Sprint | Responsável | Situação |
|---|---|---|---|---|---|
| H01 | Como grupo, quero definir tema, objetivos e proposta, para orientar o trabalho (Trabalho 1) | 3 | 1 | todos | Pronto |
| H02 | Como time, quero um repositório GitHub com a estrutura de pastas, para versionar código e documentos | 2 | 1 | Paulo | Pronto |
| H03 | Como time, quero estudar LoRa e a regulamentação (915–928 MHz) e escolher as placas, para comprar o hardware certo | 5 | 1 | todos | Pronto |
| H04 | Como desenvolvedor, quero um projeto Flutter base com geração automática do APK (GitHub Actions), para testar no celular | 5 | 1 | Paulo | Pronto |
| H05 | Como desenvolvedor, quero especificar o protocolo de pacotes, para que nós e dispositivos falem a mesma língua | 3 | 1 | Paulo | Pronto |
| H06 | Como usuário, quero que o nó receba por BLE e espalhe a mensagem pelo LoRa (flooding), para alcançar quem está longe | 13 | 2 | Paulo | Pronto |
| H07 | Como desenvolvedor, quero bibliotecas C++ e Dart do protocolo (fragmentação e compressão), para criar aplicações | 8 | 2 | Paulo | Pronto |
| H08 | Como time, quero um teste de bancada com 2 nós e 1 ESP32 de usuário, para validar a entrega | 5 | 2 | Paulo, Charles | Pronto (10/10 rodadas) |
| H09 | Como operador, quero ver logs e status no display OLED do nó, para diagnosticar em campo | 3 | 2 | Paulo | Pronto |
| H10 | Como desenvolvedor, quero testar a biblioteca Flutter com BLE real, para não depender do simulador | 3 | 2 | Paulo | Pronto |
| H11 | Como time, quero o hardware dos nós montado e testado, para os testes de rádio | 5 | 2 | Paulo | Pronto |
| H12 | Como desenvolvedor, quero separar a lógica do nó do hardware e ter um simulador de rede, para testar sem placas | 8 | 3 | Paulo | Pronto |
| H13 | Como usuário, quero um nó de internet (Wi-Fi + MQTT com TLS e senha), para ligar regiões distantes | 8 | 3 | Paulo | Pronto |
| H14 | Como operador, quero configurar o nó por `config.ini` no cartão SD, para não regravar o firmware | 5 | 3 | Paulo | Pronto |
| H15 | Como usuário, quero criptografia ponta a ponta, para que só o destinatário leia | 8 | 3 | Paulo | Pronto |
| H16 | Como usuário, quero enviar arquivos grandes (IPFS), com a rede LoRa levando só o endereço | 8 | 3 | Paulo | Pronto |
| H17 | Como usuário, quero um aplicativo de mensagens no celular, para usar a rede | 8 | 3 | Paulo | Pronto |
| H18 | Como gestor, quero um receptor MQTT → banco de dados e um site, para ver as leituras das estações | 8 | 3 | Paulo | Pronto (versão 1) |
| H19 | Como desenvolvedor, quero transferência BLE em blocos com compressão LZ4, para enviar arquivos ao nó | 5 | 3 | Charles | Feito, não integrado (formato incompatível com o protocolo; fora da entrega) |
| H20 | Como time, quero o projeto integrado no GitHub com scripts de configuração, para todos rodarem igual | 3 | 3 | Paulo | Pronto |
| H21 | Como operador, quero bateria e caixa impressa em 3D, para instalar o nó longe da tomada | 5 | 3 | Paulo | Pronto (projeto e compra) |
| H22 | Como gestor, quero o receptor e o site da estação com envio de comandos, para atuar remotamente | 8 | 4 | Rafael | Pronto |
| H23 | Como time, quero o projeto Firebase configurado para o site do grupo | 3 | 4 | Rafael | Pronto |
| H24 | Como time, quero os servidores na nuvem (AWS EC2 com HTTPS), para não depender do notebook | 5 | 4 | Paulo | Pronto |
| H25 | Como time, quero um nó com ESP32 comum + SX1276, para ampliar a rede com placas mais baratas | 5 | 4 | Paulo | Pronto (16/16) |
| H26 | Como gestor, quero uma estação com sensor de luz, botão e display, controlada pelo site | 5 | 4 | Charles | Pronto |
| H27 | Como gestor, quero análise de dados (estatísticas, tendência, alertas) e exportação CSV | 5 | 4 | Rafael | Pronto |
| H28 | Como gestor, quero um aplicativo mobile para ver a estação e mandar comandos | 5 | 4 | Rafael | Pronto (APK) |
| H29 | Como grupo, quero relatório, diagramas, fluxogramas, vídeo e pasta de entrega | 3 | 4 | todos | Em andamento (apresentação feita em 14/12; falta concluir o vídeo) |

## 3.2 Definição de pronto

Uma história só foi considerada **pronta** quando:

1. o código está no repositório, compila sem avisos e tem testes automatizados quando a lógica permite (ao todo, mais de 150 testes no PC);
2. foi testada **no hardware real** quando envolve placas (o resultado e a data ficam em `docs/testes.md`);
3. a documentação de uso foi atualizada;
4. foi demonstrada ao grupo (e ao professor, na revisão da sprint).

# 4. Sprints

## Sprint 1 – Concepção e base (31/08 a 28/09)

- **Meta:** proposta aprovada, hardware escolhido e base do repositório pronta.
- **Backlog da sprint:** H01–H05 (18 pontos).
- **Entregue:**
  - repositório com documentação e apresentações;
  - projeto Flutter base;
  - fluxo do GitHub Actions que gera o APK a cada envio (ajustado em várias tentativas, de "Teste 1" a "Teste 1.7");
  - especificação inicial do protocolo.
- **Revisão:** apresentação da proposta (tema, objetivos, justificativa, motivação, metodologia e cronograma).
- **Retrospectiva:**
  - *Bom:* a escolha de placas com LoRa e BLE na mesma placa (Heltec V3) simplificou o hardware.
  - *Melhorar:* muitas tentativas no CI. A partir daí, cada mudança passou a ser testada localmente antes de ir ao GitHub.

## Sprint 2 – Rede LoRa funcionando (29/09 a 26/10)

- **Meta:** uma mensagem sai de um dispositivo, atravessa a rede LoRa e é entregue com confirmação.
- **Backlog da sprint:** H06–H11 (37 pontos).
- **Entregue:**
  - firmware do nó (rádio SX1262, BLE, flooding, NACK, ACK, armazenamento);
  - bibliotecas C++ e Dart;
  - OLED com logs;
  - teste de bancada **10 de 10 rodadas sem falhas** (19/10);
  - biblioteca Flutter testada com BLE real (26/10).
- **Revisão:** demonstração de mensagens entre dois nós em laboratório.
- **Retrospectiva:**
  - *Bom:* os testes de bancada encontraram cedo problemas de colisão e de reconexão.
  - *Melhorar:* testar sem placas era difícil. Isso originou a história H12 (simulador).

## Sprint 3 – Segurança, nuvem e aplicações (27/10 a 30/11)

- **Meta:** ligar a rede à internet com segurança e ter aplicações completas sobre ela.
- **Backlog da sprint:** H12–H21 (66 pontos).
- **Entregue:**
  - simulador de rede;
  - nó de internet com MQTT/TLS no EMQX Cloud (16/16 com Wi-Fi real, 16/11);
  - cartão SD e `config.ini` (testado nas duas placas, 18/11);
  - criptografia ponta a ponta;
  - arquivos grandes via IPFS (até 200 MB);
  - aplicativo de mensagens testado no celular;
  - primeiro receptor MQTT → Firestore e site com login (17/11);
  - biblioteca BLE em blocos com LZ4 (Charles, 19/11), que depois ficou fora da entrega por não seguir o formato do protocolo;
  - integração de tudo no GitHub (30/11);
  - projeto da caixa 3D e da bateria.
- **Revisão:** demonstração do aplicativo trocando mensagens cifradas pela internet e do site recebendo leituras de uma estação simulada.
- **Retrospectiva:**
  - *Bom:* separar a lógica do hardware permitiu testar 72 horas de rede no relógio virtual do simulador.
  - *Melhorar:* a sprint ficou grande demais (66 pontos), e a estação de sensores real atrasou. Na sprint 4 a estação passou a ter um responsável (Charles) e o site e o aplicativo, outro (Rafael), com um contrato de mensagens definido em `docs/equipe_estacao.md`.

## Sprint 4 – Estação IoT, nuvem e entrega (01/12 a 15/12)

- **Meta:** a aplicação de IoT completa da apostila, ponta a ponta, mais a entrega final.
- **Backlog da sprint:** H22–H29 (39 pontos).
- **Entregue:**
  - site da estação com comandos (Rafael, 07/12);
  - projeto Firebase do grupo (Rafael, 09/12);
  - servidores migrados para a AWS com HTTPS (13/12);
  - nó ESP32 + SX1276 (16/16 nos dois sentidos);
  - estação com botão, display de 7 segmentos e sensor de luz, controlada pelo site (comandos `display` e `zerar`) (Charles);
  - análise de dados no site com exportação CSV (Rafael);
  - aplicativo mobile da estação (Rafael);
  - ajuste do rádio para maior alcance (125 kHz, SF10, potência máxima) e teste de distância gravado em vídeo (14/12);
  - relatório, diagramas e fluxogramas.
- **Revisão:** apresentação final em 14/12/2026.
- **Retrospectiva:**
  - *Bom:* a arquitetura desacoplada pelo MQTT permitiu trocar o servidor da AWS por um reserva em minutos, quando a instância caiu durante os testes.
  - *Melhorar:* o cartão SD da placa SX1276 não funcionou e ficou como pendência. A documentação da entrega poderia ter começado antes.

# 5. Burndown

![Burndown do projeto: pontos restantes ao fim de cada sprint](scrum/burndown.png)

O gráfico mostra que a sprint 3 concentrou a maior parte do trabalho. Isso foi um sinal, discutido na retrospectiva, de que ela deveria ter sido dividida. Os 3 pontos restantes ao fim da sprint 4 são do vídeo da apresentação.

# 6. Cerimônias

| Cerimônia | Como foi feita |
|---|---|
| Planejamento da sprint | No início de cada sprint, o líder propôs as histórias a partir dos requisitos da apostila e do que faltava na revisão anterior; o grupo estimou os pontos. |
| Reunião diária (assíncrona) | Atualizações pelo grupo de mensagens e pelos commits; impedimentos registrados nos documentos de pendências. |
| Revisão da sprint | Demonstração em laboratório ao professor, conforme a apostila. |
| Retrospectiva | Conversa do grupo após a revisão; as melhorias viraram histórias ou regras (por exemplo, testar localmente antes do CI e o contrato de mensagens da estação). |

# 7. Cronograma

| Período | Sprint | Entregas principais |
|---|---|---|
| 31/08 – 28/09 | 1 | proposta, repositório, CI do APK, protocolo |
| 29/09 – 26/10 | 2 | firmware do nó, bibliotecas, teste de bancada |
| 27/10 – 30/11 | 3 | simulador, nó de internet, SD, criptografia, IPFS, app de mensagens, receptor e site v1, integração |
| 01/12 – 15/12 | 4 | estação IoT completa, AWS, nó SX1276, análise de dados, app da estação, relatório e vídeo |
