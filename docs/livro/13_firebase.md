# Firebase e o site: conceitos

O **Firebase** é uma plataforma do Google que reúne serviços prontos para aplicações. Neste projeto são usados três: o **Firestore** (banco de dados), o **Authentication** (login) e o **Hosting** (hospedagem do site). Este capítulo explica os conceitos; o capítulo 14 mostra como o projeto os usa.

## Projeto e planos

Tudo no Firebase pertence a um **projeto** (aqui, `rede-lora`). O **plano Spark** é gratuito e tem cotas diárias; o **Blaze** cobra por uso e **exige cartão de crédito**. O projeto fica no Spark: se alguma tela pedir para mudar de plano, não aceite. Algumas coisas (como as Cloud Functions, que rodam código sob demanda) exigem o Blaze, e por isso a análise de dados do projeto fica no receptor.

## Firestore

O **Firestore** é um banco de dados de **documentos** (NoSQL):

- Um **documento** é um conjunto de campos (texto, número, data, mapa) com um identificador.
- Documentos ficam em **coleções**. Um documento pode ter **subcoleções**.
- Não há tabelas nem junções: os dados são organizados para a forma como serão lidos. Aqui, `estacoes/{ID}/leituras/{msgId}`.
- **Consultas** filtram e ordenam por campos (`recebidoEm >= ontem`, ordenado do mais novo ao mais antigo, no máximo 1 500). Para filtros em vários campos o Firestore pode exigir **índices**.
- **Tempo real:** um cliente pode **ouvir** (`onSnapshot`) uma coleção ou consulta e receber as mudanças assim que acontecem; é o que atualiza os gráficos sozinhos.
- Gravar com o mesmo identificador **substitui ou mescla** o documento: o receptor usa o `msgId` como identificador, então um reenvio da rede não duplica a leitura.

### Cotas

No plano gratuito há limites diários de leituras, gravações e exclusões e um limite de armazenamento (da ordem de dezenas de milhares de operações por dia e 1 GiB; **confira os valores atuais** na documentação). Cada leitura que chega ao receptor gasta **2 gravações**; cada abertura do site lê as leituras do período escolhido (até 1 500 documentos).

### O ID do banco

O banco padrão se chama `(default)`, mas o console deixa escolher outro nome ao criar. Neste projeto o banco foi criado com o ID **`default`** (sem parênteses), e isso importa: o receptor usa `FIREBASE_BANCO=default` e o site usa `idDoBanco = 'default'`. Um ID errado resulta em "banco não existe".

## Authentication

O **Authentication** cuida do login. O projeto usa o provedor **E-mail e senha**. Ao entrar, o usuário recebe um **token de identidade** (um JWT assinado pelo Google) que o SDK anexa às chamadas ao Firestore; as regras de segurança leem esse token (`request.auth.uid`, `request.auth.token.email`). Cada conta tem um **uid**, um identificador permanente.

Qualquer pessoa pode tentar criar uma conta com a chave pública do app, a menos que o cadastro seja desligado. Por isso o controle de acesso do projeto **não** depende de "estar logado".

## Regras de segurança

As **regras** dizem quem pode ler e gravar cada caminho do Firestore. Por padrão, um banco criado em modo de produção **nega tudo**. As regras do projeto (`site/firestore.rules`):

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    function autorizado() {
      return request.auth != null
          && exists(/databases/$(database)/documents/admins/$(request.auth.uid));
    }
    match /estacoes/{document=**} {
      allow read: if autorizado();
      allow write: if false;
    }
    match /{document=**} { allow read, write: if false; }
  }
}
```

- **Quem lê:** só quem fez login **e** tem um documento em `/admins/<uid>`. Criar uma conta nova não dá acesso. A própria lista `/admins` não é legível pelos clientes (cai na regra "nega tudo").
- **Quem grava:** ninguém pelos clientes. O receptor grava com uma **conta de serviço**, que **ignora as regras**.
- Teste feito: sem login, leitura, gravação e a listagem de `/admins` voltaram 403.

## Conta de serviço

Uma **conta de serviço** é a identidade de um **programa** (e não de uma pessoa) na nuvem. Ela tem uma **chave privada** num arquivo `.json`. O programa usa a chave para pedir um **token de acesso** (OAuth 2.0), com um escopo (por exemplo, acesso ao Firestore), e chama a API **REST** do Firestore. O receptor faz isso com o pacote `googleapis_auth`.

!!! perigo "Perigo: a chave de serviço é segredo total"
    Quem tiver o `.json` acessa o banco inteiro, sem passar pelas regras. Guarde fora do repositório (permissão 600), nunca a cole em chat nem a ponha no site. Se vazar, revogue no console (IAM → Contas de serviço) e gere outra.

## A chave de API do app web **não** é segredo

O bloco `firebaseConfig` (`apiKey`, `projectId`, …) vai dentro do site e qualquer visitante o lê. Ele só **identifica** o projeto. A segurança vem das regras e do login. Para limitar o abuso, é possível restringir a chave por domínio no Google Cloud.

## Hosting

O **Hosting** serve arquivos **estáticos** (HTML, CSS, JavaScript) por uma rede de distribuição (CDN) com HTTPS automático e um endereço `https://<projeto>.web.app`. Publica-se pela linha de comando:

```bash
cd site
GOOGLE_APPLICATION_CREDENTIALS=<chave.json> \
  npx firebase-tools@15.36.0 deploy --only hosting --project rede-lora
```

O arquivo `firebase.json` diz qual pasta publicar (`public`) e os cabeçalhos HTTP (`X-Content-Type-Options`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`). Cada publicação cria uma **versão** e a "lança"; é possível voltar a uma anterior pelo console.

!!! aviso "Aviso: o `firebase deploy` das regras"
    Com a chave de serviço do receptor, o `firebase deploy --only firestore:rules` recebe 403 (faltam permissões de consulta de serviços). O projeto publica as regras pela **API de regras** com um script (`tool/publicar_regras.dart`). Com o seu próprio login (`npx firebase-tools login`), o `deploy` publica tudo.

## O site (JavaScript)

O site é **JavaScript puro**, sem compilação:

- **Módulos ES** (`import`/`export`): cada arquivo é um módulo; o navegador os carrega diretamente.
- O **SDK do Firebase** é carregado da CDN do Google numa versão **fixa** (`11.10.0`): `import … from 'https://www.gstatic.com/firebasejs/11.10.0/firebase-app.js'`. Fixar a versão evita que uma atualização quebre o site.
- **`async`/`await`** para as chamadas de rede.
- **DOM seguro:** o texto vindo do banco é inserido com `textContent` (nunca com `innerHTML`), para que um texto malicioso não vire código.
- **SVG** para os gráficos: o desenho é feito com elementos `<svg>`, `<path>` e `<line>` criados em JavaScript, com escala, grade, mira e dica próprias.

O que a tela faz e como foi verificada está no capítulo 14 e no capítulo 10.

!!! exercicio "Exercício 13.1"
    Por que a `apiKey` do Firebase pode ficar no código do site, mas a chave da conta de serviço não?

!!! exercicio "Exercício 13.2"
    Um desconhecido cria uma conta pelo site. Ele consegue ler as leituras? Explique pelas regras.

!!! exercicio "Exercício 13.3"
    O receptor reenvia uma leitura que já gravou (a rede reenviou o pacote). Por que o banco não fica com duas leituras iguais?

!!! exercicio "Exercício 13.4"
    O site mostra "Esta conta não tem permissão". Liste duas causas possíveis e o que verificar em cada uma.
