# Receptor da estação de monitoramento

Destinatário da rede (tem um ID de usuário, `ID_RECEPTOR`). Recebe pelo MQTT os
pacotes que os nós de internet publicam, monta as mensagens, grava as leituras
no Firestore e só então confirma a entrega (ACK). Também envia para as estações
os comandos que o site põe na fila. Documentação completa:
`docs/estacao_monitoramento.md`, seções 2 e 3.

```
estação ─BLE─▶ nó ~~LoRa~~▶ nó de internet ══MQTT══▶ receptor ──▶ Firestore ◀── site
                                                       ◀── comandos ───────────┘
```

## Rodar

Precisa do Dart (3.x) e do Docker.

```bash
cd servidor/receptor
cp exemplo.env .env          # preencha
./iniciar.sh                 # compila e sobe o contêiner (reinicia sozinho)
docker compose logs -f       # acompanhar: espera "MQTT conectado" e "Firestore ok"
docker compose down          # parar
```

Sem Docker (para testar): `dart pub get && dart run bin/receptor.dart`.

A chave de serviço do Firebase (`FIREBASE_CHAVE`) dá acesso total ao banco: fica
**fora do repositório** e entra no contêiner só para leitura. Gere no console do
projeto `rede-lora-443a9`: Configurações do projeto › Contas de serviço › Gerar
nova chave privada.

## Testar sem placa

```bash
dart run tool/simular_estacao.dart "T=23.0;U=63.0;bat=90"
# enviado ... CONFIRMADO pelo receptor   (e a leitura aparece no site)

dart run tool/simular_estacao.dart --escutar --intervalo 60
# fica no ar como a estação 000000E5: manda leituras e responde aos comandos do site
```

## Ferramentas

| Comando | Faz |
|---|---|
| `dart run tool/simular_estacao.dart [texto]` | publica uma leitura falsa e espera a confirmação |
| `dart run tool/simular_estacao.dart --escutar` | simula a estação respondendo aos comandos |
| `dart run tool/autorizar.dart` | lista as contas do Firebase Authentication e quem está autorizado |
| `dart run tool/autorizar.dart <uid ou e-mail>` | autoriza a conta a ver o site (cria `/admins/<uid>`) |
| `dart run tool/autorizar.dart --remover <uid ou e-mail>` | retira a autorização |
| `dart run tool/publicar_regras.dart` | publica `site/firestore.rules` pela API de regras |
| `dart run tool/contato.dart` | mostra o ID e o código de contato do receptor (nível 1) |
| `dart test` | testes do núcleo (protocolo, gravação, ACK, comandos) |

## Comandos do site

O site cria `comandos/{id}` com `estacao`, `texto` e `estado: pendente`. A cada
`COMANDOS_INTERVALO_S` (15 s) o receptor lê a fila e:

1. grava `estado: enviado` e o `msgId`, e publica a mensagem para a estação;
2. sem ACK, reenvia com o mesmo `msgId` (1, 2, 4, 8, 16 e depois a cada 32 min);
3. com o ACK da estação: `entregue`;
4. quando a estação responde (`ok led on`, `erro: ...`, o status ou a leitura do
   `ler`): `respondido`, com a `resposta`;
5. sem ACK em `COMANDO_VALIDADE_H` (24 h): `erro`.

Comandos aceitos (os mesmos do `Estacao.h`): `ler`, `status`, `led on`, `led off`,
`intervalo <10 a 86400>`. A estação só obedece ao ID que está em `ID_CENTRAL`
no `.ino`, que tem de ser o ID do receptor.

Custo no Firestore: cada consulta à fila conta como pelo menos uma leitura,
mesmo vazia (15 s = 5.760 por dia, dentro da cota gratuita de 50 mil).
`COMANDOS=nao` desliga.

## Criptografia (nível 1, opcional)

1. No `.env`: `ARQUIVO_CHAVE=estado/chave.hex`. Na primeira vez o receptor gera a
   chave; o ID passa a vir dela (não é mais `C0`).
2. `dart run tool/contato.dart` mostra o código `RL1:...` do receptor: vai em
   `CONTATO_CENTRAL` na estação.
3. A estação imprime o próprio código no monitor serial: vai em `CONTATOS` no `.env`.
4. Se quiser recusar o que vier sem cifra: `EXIGIR_CRIPTOGRAFIA=sim`.

Guarde uma cópia de `estado/chave.hex`: sem ela, todas as estações precisam ser
reconfiguradas.

## Código

| Arquivo | Papel |
|---|---|
| `bin/receptor.dart` | liga tudo: configuração, Firestore, MQTT, temporizadores |
| `lib/nucleo.dart` | protocolo: remontar, decifrar, gravar, confirmar, comandos (testado em `test/`) |
| `lib/firestore.dart` | Firestore pela API REST, com a chave de serviço |
| `lib/mqtt.dart` | conexão MQTT (TLS, reconexão automática) |
| `lib/leitura.dart` | reconhece `chave=número;...` e as chaves de controle (`_idade`, `_seq`) |
| `lib/identidade.dart` | chave do nível 1 e contatos |
| `lib/rede/` | cópia do protocolo do aplicativo (`flutter/rede_lora/lib/src`); ver `LEIAME.md` |
