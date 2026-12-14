# Site das estações

Painel em JavaScript (sem build) publicado no Firebase Hosting: lista as
estações, mostra a última leitura e um gráfico por variável (6 h, 24 h, 7 e
30 dias), com tabela. Atualiza sozinho: lê o Firestore em tempo real.

```
receptor ──▶ Firestore (banco "default") ──▶ site (login + leitura)
```

- **Endereço:** https://rede-lora.web.app
- **Ver sem login nem dados reais:** `…/index.html?demo` (dados inventados, com aviso na tela).
- **Testar em casa:** `cd public && python3 -m http.server 8765` e abrir `http://localhost:8765/index.html?demo`.

## Segurança

- A chave do `public/config.js` **não é segredo**: só identifica o projeto.
- Quem protege os dados são as regras (`firestore.rules`): só lê quem fez login **e** tem
  um documento em `/admins/<uid>`. Criar conta no site não dá acesso. O site nunca grava.
- Autorizar uma conta (feito pelo receptor, que tem a chave de serviço):
  `cd servidor/receptor && dart run tool/autorizar.dart` (lista) e `… <uid>` (autoriza).
- Publicar as regras: `dart run tool/publicar_regras.dart` (na pasta do receptor).

## Publicar o site

```bash
cd site
GOOGLE_APPLICATION_CREDENTIALS=<chave de serviço .json> \
  npx firebase-tools@15.36.0 deploy --only hosting --project rede-lora
```

A chave de serviço do receptor consegue publicar o Hosting, mas não as regras
pelo `firebase deploy` (falta permissão); por isso as regras vão pelo script acima.

## O que o site mostra

Cada leitura `T=23.5;U=61.0;bat=87` vira um gráfico por variável (`T` temperatura, `U`
umidade, `bat` bateria, `P` pressão; outras aparecem com o próprio nome). O horário é
o da **chegada ao receptor**, não o da medição.
