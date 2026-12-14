# Roteiro: configurar o Firebase do zero

Este roteiro cria o projeto Firebase que guarda as leituras das estações e publica o site. No fim você terá:

- o **banco Cloud Firestore**, onde o receptor grava leituras, mensagens e o andamento dos comandos;
- o **Authentication**, com o login por e-mail e senha usado no site e no app da estação;
- o **Hosting**, que publica o site em `https://<id-do-projeto>.web.app`;
- as **regras de segurança**: só lê quem fez login **e** foi autorizado.

Tempo: uns 30 minutos. Custo: zero (plano gratuito **Spark**).

O projeto do grupo é o `rede-lora`. Se você for usar outro projeto, os passos 7 e 8 dizem o que trocar no código.

## Antes de começar

- Uma conta Google.
- O repositório clonado e preparado (`python3 configurar.py`): ele instala o Dart e cria o `servidor/receptor/.env`.
- **Node.js 18 ou mais novo**, para publicar o site (`npx firebase-tools`).
- O receptor configurado no MQTT (seção 7.1 de [guia_implantacao.md](guia_implantacao.md)). Sem ele não há leituras, mas o site já pode ser publicado.

## 1. Criar o projeto

1. Abra https://console.firebase.google.com e clique em **Criar um projeto**.
2. Dê um nome (ex.: `rede-lora`). O **ID do projeto** aparece embaixo do nome: anote-o, porque ele vira o endereço do site.
3. O Google Analytics é opcional e o projeto não usa. Pode desativar.
4. Fique no plano **Spark (gratuito)**. Se o console oferecer o plano Blaze, **recuse**: nada do projeto precisa dele.

## 2. Criar o banco Firestore

1. No menu da esquerda, abra **Criação → Firestore Database → Criar banco de dados**.
2. **ID do banco:** se o console perguntar, deixe `(default)`. Se o banco ficar com outro ID (o do grupo ficou `default`, sem parênteses), anote-o: ele vai no passo 7.
3. **Local:** `southamerica-east1 (São Paulo)`. Não dá para mudar depois.
4. **Regras:** escolha **modo de produção** (tudo fechado). As regras certas são publicadas no passo 6.

## 3. Ligar o login por e-mail e senha

1. Abra **Criação → Authentication → Vamos começar**.
2. Na aba **Método de login**, ative **E-mail/senha** (só a primeira chave; o link por e-mail fica desligado).
3. Na aba **Usuários**, clique em **Adicionar usuário** e crie a sua conta. Faça o mesmo para cada pessoa que for ver o site.
4. Copie o **UID do usuário** (coluna "UID"). Ele é usado no passo 6.

Criar a conta **não dá acesso aos dados**: a pessoa precisa ser autorizada (passo 6).

## 4. Registrar o app Web (configuração pública)

1. Clique na engrenagem → **Configurações do projeto → Geral**.
2. Em **Seus apps**, clique no ícone **`</>` (Web)**, dê um apelido (ex.: `site`) e **não** marque o Hosting nessa tela.
3. Copie o bloco `firebaseConfig` mostrado (`apiKey`, `authDomain`, `projectId`, `storageBucket`, `messagingSenderId`, `appId`).

Esse bloco **não é segredo**: só identifica o projeto e vai para o site e o app. Quem protege os dados são as regras.

## 5. Gerar a chave de serviço do receptor (SEGREDO)

1. Em **Configurações do projeto → Contas de serviço**, clique em **Gerar nova chave privada → Gerar chave**.
2. O navegador baixa um arquivo `.json`. **Esse arquivo dá acesso total ao projeto.**
   - Guarde-o **fora do repositório**, por exemplo:
     ```bash
     mkdir -p ~/.config/rede-lora && mv ~/Downloads/<projeto>-firebase-adminsdk-*.json ~/.config/rede-lora/firebase.json
     chmod 600 ~/.config/rede-lora/firebase.json
     ```
   - Nunca o envie por chat ou e-mail e nunca o coloque no git. O `.gitignore` não tem como adivinhar todos os nomes.
3. No `servidor/receptor/.env`, aponte para ele e informe o ID do banco:
   ```
   FIREBASE_CHAVE=/home/<voce>/.config/rede-lora/firebase.json
   FIREBASE_BANCO=(default)      # ou o ID anotado no passo 2 (no projeto do grupo: default)
   ```

## 6. Publicar as regras e autorizar as contas

As regras (`site/firestore.rules`) deixam ler só quem fez login e tem um documento em `/admins/<uid>`. O site e os apps nunca gravam dados das estações; só o receptor grava, com a chave de serviço.

```bash
cd servidor/receptor
dart pub get
dart run tool/publicar_regras.dart        # publica site/firestore.rules no banco do .env
dart run tool/autorizar.dart              # lista as contas do Authentication (uid e e-mail)
dart run tool/autorizar.dart <uid>        # autoriza uma conta (repita para cada pessoa)
```

As regras vão por esse script porque a chave de serviço consegue publicar o Hosting, mas não as regras pelo `firebase deploy`.

## 7. Apontar o site e o app para o seu projeto

Se o projeto não for o `rede-lora`, troque os valores nestes dois arquivos:

| Arquivo | O que trocar |
|---|---|
| `site/public/config.js` | o bloco `firebaseConfig` (passo 4) e `firestoreDatabaseId` (ID do banco do passo 2) |
| `flutter/estacao_app/lib/firebase_rest.dart` | `apiKey`, `projeto` (ID do projeto) e `banco` (ID do banco) |
| `site/firebase.json` | `"database"`, se o ID do banco não for `default` |

Depois de mudar o app da estação, gere o APK de novo: `cd flutter/estacao_app && flutter build apk --release`.

## 8. Publicar o site (Hosting)

```bash
cd site
GOOGLE_APPLICATION_CREDENTIALS=$HOME/.config/rede-lora/firebase.json \
  npx firebase-tools@15.36.0 deploy --only hosting --project <id-do-projeto>
```

No fim, o comando mostra `Hosting URL: https://<id-do-projeto>.web.app`. Não é preciso `firebase login`: a chave de serviço basta para o Hosting.

## 9. Conferir

1. Simule uma leitura (precisa do receptor no ar, local ou na AWS):
   ```bash
   cd servidor/receptor
   dart run tool/simular_estacao.dart --estacao F7 "T=24.5;U=55.0;bat=88"   # esperado: CONFIRMADO pelo receptor
   ```
2. Abra `https://<id-do-projeto>.web.app` e entre com a conta autorizada: a estação `000000F7` aparece com a leitura.
3. Entre com uma conta **não autorizada**: o site mostra que ela não tem acesso. É o esperado.
4. Abra o app da estação, entre com a conta autorizada e veja a mesma leitura.
5. Apague os dados de teste:
   ```bash
   dart run tool/limpar_testes.dart --estacao 000000F7            # lista
   dart run tool/limpar_testes.dart --estacao 000000F7 --apagar   # apaga
   ```

Para ver o site sem login e sem dados reais, use `https://<id-do-projeto>.web.app/index.html?demo`.

## Problemas comuns

| Sintoma | Causa provável | Solução |
|---|---|---|
| Site: "banco do Firestore não foi encontrado" | `firestoreDatabaseId` diferente do ID real | conferir o ID no console (Firestore → canto superior) e no `config.js` |
| Site: login ok, mas lista vazia | conta não autorizada ou nenhuma leitura gravada | `autorizar.dart <uid>`; rodar o simulador |
| Receptor: `PERMISSION_DENIED` ou `NOT_FOUND` ao gravar | chave de outro projeto ou `FIREBASE_BANCO` errado | gerar a chave no projeto certo; conferir o ID do banco |
| `deploy` pede `firebase login` | variável `GOOGLE_APPLICATION_CREDENTIALS` não apontou para a chave | usar o caminho absoluto do `.json` |
| App da estação: "projeto não encontrado" | `firebase_rest.dart` ainda com o projeto do grupo | passo 7 e gerar o APK de novo |

## O que é segredo e o que não é

| Item | Segredo? | Onde fica |
|---|---|---|
| `firebaseConfig` / `apiKey` | não | `site/public/config.js`, `firebase_rest.dart` (no git) |
| Chave de serviço `.json` | **sim, total** | fora do repositório, permissão 600; `FIREBASE_CHAVE` no `.env` |
| Senhas das contas do site | sim | só com cada pessoa |
