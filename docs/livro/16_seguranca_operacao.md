# Segurança, privacidade e operação

Este capítulo junta a segurança do conjunto (que está espalhada pelos capítulos anteriores) e o que é preciso para manter o sistema funcionando.

## O modelo de ameaças do sistema

| Quem | O que consegue ver ou fazer | O que o impede |
|---|---|---|
| Quem escuta o rádio LoRa | vê pacotes: IDs, tamanhos, horário; no nível 0, o conteúdo | criptografia nível 1 (conteúdo); os metadados ficam visíveis |
| Dono de um nó intermediário | guarda e repassa mensagens; vê o que o rádio vê | nível 1: só bytes cifrados |
| Quem escreve com o ID de outro (nível 0) | forja mensagens e comandos | nível 1 autentica o remetente; `exigirCriptografia` |
| Dono do servidor MQTT | vê todos os pacotes dos nós | nível 1; TLS protege só o caminho |
| Invasor do servidor de arquivos | vê arquivos **cifrados** | cifragem no aparelho; MAC detecta troca |
| Quem obtiver o token de arquivos | envia arquivos (enche o disco) | limite de tamanho, retenção; troque o token |
| Quem criar conta no site | nada | só lê quem está em `/admins` |
| Quem obtiver a chave de serviço do Firebase | lê e grava todo o banco | guardar fora do git, permissão 600, revogar se vazar |
| Quem pegar o cartão SD de um nó | lê o `config.ini` (senhas em texto puro) e as mensagens guardadas | cartão com o nó; mensagens cifradas no nível 1 |
| Quem pegar o celular desbloqueado | lê as conversas e a chave privada do app | bloqueio de tela; (melhoria: Keystore) |

## Inventário de segredos

| Segredo | Onde fica | Como trocar |
|---|---|---|
| Senha do Wi-Fi | `config.ini` de cada nó de internet (texto puro) | `config+ senha = …` e `reiniciar` |
| Usuário e senha MQTT de cada nó | `config.ini` do nó; painel do EMQX | trocar no painel e no nó |
| Usuário e senha MQTT do receptor | `servidor/receptor/.env` (ignorado pelo git) | trocar no painel; editar o `.env`; `docker compose up -d` |
| Token do servidor de arquivos | `servidor/ipfs/.env`; perfil do aplicativo | novo `TOKEN` no `.env`, `docker compose up -d`, atualizar os aparelhos |
| Chave de serviço do Firebase | arquivo `.json` fora do repositório | revogar e gerar outra no console |
| Chaves privadas dos usuários | arquivo de dados do aplicativo | gerar novo par: o ID muda; troque os códigos de contato |
| Chave privada do receptor (nível 1, opcional) | `servidor/receptor/estado/chave.hex` | apagar o arquivo gera outra; divulgue o novo código |
| Conta do site | Firebase Authentication | trocar a senha no console |

!!! aviso "Aviso: segredos em conversas e em arquivos"
    Não cole senhas, tokens nem o conteúdo da chave de serviço em chats, e-mails ou no repositório. Se uma senha apareceu num lugar indevido, **troque-a**. O `.gitignore` do projeto já exclui `.env`, `dados/`, `indice/` e `estado/`; confira com `git status` antes de cada commit.

## Privacidade

A rede foi pensada para mensagens entre pessoas e para dados de sensores. Se for usada com pessoas reais, lembre que: os **metadados** (quem fala com quem, quando) ficam visíveis a quem escuta; as mensagens ficam **guardadas** nos nós por até 72 h (7 dias os registros); o Firestore guarda as **leituras** indefinidamente (não há apagamento automático); e o servidor de arquivos guarda por 30 dias por padrão. Se os dados forem pessoais, a legislação de proteção de dados (no Brasil, a LGPD) pode se aplicar; isso está fora do escopo técnico deste guia.

## O que acontece quando algo cai

| Se parar... | Efeito | Recuperação |
|---|---|---|
| O notebook | o receptor para; os arquivos ficam indisponíveis. As leituras ficam guardadas nos nós por até 72 h | ligue, `docker compose up -d` (o receptor religa sozinho com o Docker); as leituras guardadas chegam |
| O servidor MQTT | os nós de internet viram nós normais; o receptor não recebe | volta sozinho (os nós reconectam a cada 10 s) |
| O Firebase | o receptor **não confirma**; os nós reenviam | volta sozinho |
| O Wi-Fi do nó de internet | o nó segue como nó normal | volta sozinho (tenta a cada 15 s) |
| Um nó (sem SD) | perde as mensagens guardadas na RAM | outros nós podem ainda ter cópias; com SD, ele as recupera |
| O túnel | arquivos novos não sobem; o endereço muda ao recriar | recrie e atualize o endereço no aplicativo |
| O celular perde o BLE | o aplicativo guarda as mensagens na fila | volta a se conectar sozinho |

A regra geral do projeto: **nenhuma mensagem se perde enquanto houver um nó guardando-a** (até 72 h). O receptor só confirma depois de gravar; os nós só param de reenviar com o ACK.

## Operação do dia a dia

| Quero | Faço |
|---|---|
| Ver o que o receptor faz | `cd servidor/receptor && docker compose logs -f` |
| Parar e religar o receptor | `docker compose down` / `./iniciar.sh` |
| Ver os contêineres | `docker ps` |
| Ver o log de um nó | `pio device monitor -p /dev/ttyUSB0` |
| Ver a configuração de um nó | `config` pela serial |
| Atualizar o firmware | `pio run -e no_lora -t upload --upload-port …` (a configuração na memória interna é mantida; o cartão não é tocado) |
| Atualizar o aplicativo | gerar o APK novo e instalar por cima |
| Atualizar o site | `deploy --only hosting` (capítulo 13) |
| Autorizar alguém no site | criar a conta e `dart run tool/autorizar.dart <uid>` |
| Conferir se tudo está de pé | simular uma leitura: `dart run tool/simular_estacao.dart` deve dizer `CONFIRMADO` |

## Custos e cotas

Tudo no projeto roda em planos gratuitos ou no próprio notebook. O que vigiar: cota do EMQX (sessões e tráfego); cotas diárias do Firestore (gravações e leituras); armazenamento do Firestore; espaço em disco do servidor de arquivos. Configure alertas de gasto em qualquer serviço que aceite cartão, e mantenha o **limite de gasto em zero**.

!!! exercicio "Exercício 16.1"
    Alguém obteve o token do servidor de arquivos. Descreva o impacto máximo e os passos para fechar o acesso.

!!! exercicio "Exercício 16.2"
    O notebook ficou desligado por 10 horas com a estação enviando leituras a cada 5 minutos. O que acontece com essas leituras quando ele voltar? E se ele ficar desligado por 4 dias?

!!! exercicio "Exercício 16.3"
    Liste três segredos do projeto, onde cada um fica e como você os trocaria se vazassem.
