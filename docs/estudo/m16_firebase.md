# Firebase: Firestore, Autenticação e Hosting

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Modelar dados em **documentos e coleções**, escolher identificadores e decidir quando agregar documentos.
2. Escrever **regras de segurança** que usam a identidade do usuário e testar casos permitidos e negados.
3. Explicar a **autenticação por token** (JWT): estrutura, codificação base64url, assinatura e validade, e a diferença entre cliente e conta de serviço.
4. Calcular o **custo** em leituras e gravações de um desenho e ajustá-lo às cotas de um plano gratuito.
5. Publicar um site estático no **Hosting** e acessar o banco por SDK (cliente) e por REST (servidor).
6. Avaliar riscos: chaves públicas e segredos, injeção por regras abertas, consultas caras, e comparar com alternativas.

Critério: 70% dos problemas A e B; projeto com regras testadas (inclusive negativas) e custo medido.

## Pré-requisitos e diagnóstico

Módulos 9, 11, 13 e 17 (em paralelo).

1. O que é JSON e como representa listas e objetos?
2. O que é uma chave primária e um índice?
3. Qual a diferença entre autenticar e autorizar?
4. O que é base64?
5. O que é uma API REST?

## Leituras-fonte

- {{ref:firestore|modelo de dados}}, {{ref:fsrules|regras de segurança}}, {{ref:fsquota|cotas e limites}}, {{ref:fsbilling|como se contam leituras e gravações}}
- {{ref:fbauth|autenticação}}, {{ref:adminsdk|SDK de administração e contas de serviço}}, {{ref:fbhosting|Hosting}}
- {{ref:rfc7519|JWT}}

## Derivação guiada

**Premissas:** o cliente (navegador ou aplicativo) é **não confiável**; o servidor do provedor aplica as regras; os valores de cotas mudam: confira as páginas oficiais. **[modelo]**

### D1. Modelo de dados

**Passos demonstrados.** O Firestore guarda **documentos** (conjuntos de campos, até cerca de 1 MiB) dentro de **coleções**; um documento pode ter subcoleções. O caminho identifica o documento (`estacoes/E5/leituras/abc`). Consultas filtram e ordenam por campos e usam **índices**; uma consulta só lê o que devolve (o custo é por documento lido).

**Lacunas:**
- (a) Desenhe o modelo para estações com leituras de sensores: `estacoes/{id}` (último valor e metadados) e `estacoes/{id}/leituras/{leituraId}` (série). Que campos cada um tem e por que o último valor fica separado?
- (b) Por que o identificador de cada leitura deve ser **único e idempotente** (derivado da mensagem), de modo que reenviar a mesma leitura não a duplique?
- (c) Por que IDs sequenciais ou por tempo concentram gravações (*hotspot*) e como o limite de gravações sustentadas por documento (da ordem de 1 por segundo; confirme na documentação) influencia o desenho do documento "último valor"?
- (d) Compare duas modelagens de uma série: **um documento por leitura** e **um documento por hora com um vetor de leituras**: leituras, gravações, limite de tamanho do documento.

### D2. Regras de segurança

**Passos demonstrados.** As regras são avaliadas no servidor para cada operação: `match` escolhe o caminho; `allow read, write: if <condição>`. A condição vê `request.auth` (identidade), `request.resource.data` (dado novo) e `resource.data` (dado existente). Uma regra aberta (`if true`) deixa qualquer um ler e escrever.

```text
rules_version = '2';
service cloud.firestore {
  match /databases/{db}/documents {
    function autorizado() {
      return request.auth != null
          && exists(/databases/$(db)/documents/admins/$(request.auth.uid));
    }
    match /estacoes/{id=**} { allow read: if autorizado(); allow write: if false; }
  }
}
```

**Lacunas:**
- (a) Descreva em palavras o que a regra acima permite e nega. Quem escreve no banco, já que `write` é falso para o cliente? (a conta de serviço do servidor ignora as regras)
- (b) Escreva 6 casos de teste (3 permitidos e 3 negados) e explique cada um.
- (c) Por que "negar por padrão" é a regra de ouro, e que erro comum deixa dados expostos (regras de teste que expiram ou ficam abertas)?
- (d) Cada `exists` ou `get` em uma regra conta como uma leitura: qual o custo disso em uma consulta que devolve 1 500 documentos?

### D3. Tokens e JWT

**Passos demonstrados.** Um JWT tem três partes separadas por pontos: `cabeçalho.carga.assinatura`. Cabeçalho e carga são JSON codificados em **base64url** (base64 com `-` e `_`, sem preenchimento `=`); a assinatura protege `cabeçalho.carga`. HS256: HMAC-SHA256 com um segredo compartilhado. RS256: assinatura RSA com chave privada, verificada com a pública. A carga traz declarações: `sub` (assunto), `iss` (emissor), `aud` (público), `exp` (expira), `iat` (emitido em).

Exemplo (HS256, segredo de teste `segredo-de-teste`): cabeçalho `{"alg":"HS256","typ":"JWT"}` → `eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9`; carga `{"sub":"estacao1","exp":1800000000,"role":"admin"}` → `eyJzdWIiOiJlc3RhY2FvMSIsImV4cCI6MTgwMDAwMDAwMCwicm9sZSI6ImFkbWluIn0`.

**Lacunas:**
- (a) Mostre que 3 bytes viram 4 caracteres em base64 e calcule o comprimento de um valor de n bytes sem preenchimento: ⌈4n/3⌉.
- (b) Decodifique à mão o início da carga e confira os campos.
- (c) Calcule a assinatura (HMAC-SHA256) por programa seu e confira com o valor do gabarito.
- (d) O que o servidor verifica ao receber um token: assinatura, `exp`, `iss`, `aud`. Por que **não** basta decodificar o JWT?
- (e) Por que o JWT é **assinado, não cifrado**: o que um observador lê?
- (f) Diferencie o **token de identidade de usuário** (curto, emitido pelo serviço de autenticação) da **conta de serviço** (chave privada que o servidor usa para pedir um token de acesso por uma "afirmação" JWT assinada).

### D4. Custo e cotas

**Passos demonstrados.** O faturamento conta documentos **lidos**, **gravados** e **apagados**. Um plano gratuito traz cotas diárias (de memória, da ordem de dezenas de milhares de leituras e gravações por dia, e 1 GiB de armazenamento; **confira** as cotas atuais na documentação). Um desenho que grava 2 documentos por leitura (a série e o último valor) gasta 2 gravações por mensagem.

**Lacunas:**
- (a) Para 1 leitura por minuto e por estação: quantas gravações por dia com 1, 7 e 20 estações, com 2 gravações por leitura?
- (b) Cada abertura do painel lê até 1 500 documentos. Quantas aberturas por dia cabem em 50 000 leituras?
- (c) Proponha duas reduções: agrupar leituras em um documento por hora; gravar o "último valor" só a cada n minutos; limitar o período padrão do painel; ler só um resumo. Recalcule.
- (d) Que cotas **não** são de custo direto, mas de taxa (por exemplo, gravações por segundo por documento)?

### D5. Cliente, servidor e Hosting

**Passos demonstrados.** O **cliente** (navegador) usa o SDK com uma configuração pública (`apiKey`, `projectId`): **não são segredos**; quem protege os dados são as regras e a autenticação. O **servidor** usa a conta de serviço (um arquivo JSON com chave privada): **é segredo** e ignora as regras. O Hosting serve arquivos estáticos por CDN com HTTPS.

**Lacunas:**
- (a) Por que a `apiKey` do cliente não é um segredo, e o que um atacante com ela **pode** e **não pode** fazer?
- (b) Por que a chave da conta de serviço nunca vai ao repositório, nem ao cliente? Que dano ela permite?
- (c) Compare o acesso por SDK (com cache, tempo real) com o REST (sem estado, simples) para um servidor pequeno.
- (d) Liste as etapas para publicar: configuração do projeto, regras, domínio, e como evitar publicar arquivos privados por engano.

## Perguntas de reflexão

1. Por que bancos de documentos favorecem desnormalizar (repetir dados) e que preço isso cobra?
2. Autoexplicação: por que as regras de segurança têm de ser a **única** defesa dos dados no cliente?
3. Por que um token de curta duração é melhor que uma senha enviada a cada requisição?
4. Autoexplicação: por que o JWT assinado não esconde o conteúdo e por que isso importa para o que você coloca na carga?
5. Quando um banco relacional seria preferível ao Firestore para esse projeto?
6. O que significa "consistência forte" em uma leitura após uma gravação e por que importa para o painel?
7. Por que o plano gratuito é suficiente para um protótipo e quais sinais indicam que deixou de ser?
8. O que muda ao trocar o provedor, se os dados são só documentos JSON e a lógica fica em um servidor seu?

## Exemplo resolvido

**Tarefa:** estimar leituras e gravações de um painel com 10 estações que enviam 1 leitura a cada 2 minutos.

1. Leituras de sensor: 10 × 720/dia = 7 200/dia.
2. Gravações: 2 por leitura (série e último valor) = **14 400/dia**.
3. Cada abertura do painel lê as últimas 1 500 leituras de uma estação (uma consulta): 1 500 leituras.
4. Com 50 000 leituras/dia de cota: ⌊50 000/1 500⌋ = **33 aberturas/dia**.
5. Mudança 1: agrupar a série em 1 documento por hora, atualizado a cada leitura, **não** reduz as gravações (1 por leitura mais 1 do último valor), mas reduz as **leituras** do painel (24 documentos por dia em vez de 720). Mudança 2: o receptor guarda 30 minutos de leituras em memória e grava 1 documento da série e 1 do último valor por estação a cada 30 minutos: 10 × 48 × 2 = **960 gravações/dia**.

**Comentário.** O custo depende mais do desenho que do volume de dados. Medir no painel de uso do provedor valida as contas.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Codifique em base64url os 4 bytes `0xFB 0xFF 0xFE 0xFD` e decodifique o início de um JWT (`eyJ…`).
- **A2** [GUIADO] Calcule gravações/dia para 1, 7 e 20 estações, 1 leitura por minuto, 2 gravações por leitura. Compare com uma cota de 20 000 gravações/dia.
- **A3** [GUIADO] Escreva as regras para uma coleção em que só o dono do documento lê e só o servidor escreve, e liste 4 testes.
- **A4** [GUIADO] **Intercalado (módulo 9):** HMAC-SHA256 e a verificação em tempo constante da assinatura de um JWT: por que comparar com `==` é um problema?

**Nível B (difícil)**

- **B1** [EXPLORADOR] Modele uma coleção de leituras com um documento por hora (vetor limitado a 60 elementos) e escreva o algoritmo de gravação idempotente. Calcule gravações e leituras do dia e o tamanho do documento.
- **B2** [EXPLORADOR] **Intercalado (módulo 10):** o receptor MQTT grava no Firestore só **depois** de verificar a mensagem e confirma (ACK) após a gravação. Projete o tratamento de falhas (rede, cota esgotada) e a idempotência.
- **B3** [SEM CONSULTA] Explique, sem consultar, a diferença entre `apiKey`, token de ID, e chave de conta de serviço, e onde cada um fica.

**Nível C (desafio)**

- **C1** Projete o painel de blocos personalizáveis (ideia do projeto): coleção de blocos por usuário, regras (dono lê e escreve), tipos de análise e como os blocos compartilham uma leitura para respeitar as cotas.
- **C2** **Intercalado (módulo 13):** compare servir o painel pelo Hosting com servi-lo do seu próprio servidor por túnel: latência, disponibilidade, custo, segurança.

## Simulador (especificação)

**Pergunta:** como o desenho dos dados e o uso do painel determinam o consumo da cota?

**Modelo.** Um gerador de eventos (leituras por estação por minuto, aberturas do painel por dia) e um contador de leituras e gravações por desenho (um documento por leitura; um por hora; com e sem "último valor").

**Hipóteses:** cotas fixas e conhecidas (parâmetros); usuários independentes.

**Parâmetros:** estações, intervalos, aberturas, tamanho da página de consulta, cotas.

**Saídas:** leituras e gravações por dia, fração da cota, dia em que a cota esgota.

**Testes de validação obrigatórios:**
1. O exemplo resolvido produz 14 400 gravações e 33 aberturas.
2. O desenho por hora reduz as gravações pela razão esperada.
3. A idempotência: reenviar a mesma leitura não aumenta a contagem de documentos.
4. A cota esgotada recusa novas operações a partir do instante previsto.
5. As regras de exemplo permitem e negam os 6 casos do D2.

**Experimentos:** preveja a cota esgotada com 20 estações; simule; mude o desenho e compare.

**Limitações:** não reproduz índices, latência nem faturamento real.

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** um painel (site estático) que mostra a última leitura e um gráfico de uma estação a partir do Firestore, com login e regras fechadas.

**Restrições:** nenhum segredo no repositório; regras de negação por padrão; o servidor escreve com a conta de serviço; custo medido.

**Critérios de aceitação:**
1. Um usuário não autorizado não lê nada (teste negativo com uma segunda conta).
2. Um usuário autorizado vê os dados em < 2 s; sem login a página não mostra dados.
3. O cliente não consegue escrever (teste de escrita negada).
4. O consumo diário medido no console bate com a conta do D4 (±20%).
5. O site está publicado no Hosting com HTTPS e o `.gitignore` impede o envio de chaves.

**Marcos:** M1 modelo e regras; M2 servidor grava; M3 painel lê; M4 testes negativos; M5 custo.

**Limite de tempo por bloqueio:** 45 minutos.

**Escada de dicas:** (1) use o emulador local para testar regras; (2) um usuário de teste com e-mail e senha basta; (3) confira o painel de uso.

**Riscos e segurança:** nunca coloque a chave da conta de serviço em um site; regras abertas expõem tudo.

**Debrief:** que regra você errou e como o teste negativo revelou?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:supabase|Supabase}} | banco relacional (PostgreSQL) com autenticação e regras por linha | SQL, junções e agregações no servidor | [EXPLORADOR] reescreva o modelo em tabelas e compare as consultas |
| {{ref:pocketbase|PocketBase}} | um servidor único em um arquivo, com banco embutido, para hospedar você mesmo | controle total e custo fixo contra a gestão do servidor | [EXPLORADOR] liste o que você precisaria operar |
| Banco de séries temporais (como o InfluxDB) com painel Grafana | otimizado para séries, agregações e alertas | consultas por janela de tempo e retenção nativas | [SEM CONSULTA] explique por que um banco de séries é mais natural para sensores |
| Arquivos estáticos (CSV) em armazenamento | sem banco: o servidor grava arquivos e o painel os lê | simplicidade extrema e limites de consulta | [EXPLORADOR] estime o tamanho diário de um CSV de 10 estações |

Detalhes dessas ferramentas devem ser conferidos nas páginas oficiais antes de comparar.

## Verificação sem consulta

**Quiz:**

1. Modelo de documentos e coleções.
2. O que as regras veem em uma requisição?
3. Estrutura de um JWT e o que o servidor verifica.
4. Comprimento base64 de n bytes.
5. Diferença entre `apiKey` e chave de conta de serviço.
6. Como contar leituras de um painel.
7. Por que identificadores idempotentes?
8. Por que negar por padrão?

**Tarefa de reconstrução:** sem consultar, escreva as regras e os 6 testes do D2 e calcule o consumo do exemplo resolvido.

## Registro

| Campo | Valor |
|---|---|
| Nível A: acertos / total | |
| Nível B: acertos / total | |
| Nível C: acertos / total | |
| Diagnóstico: acertos / 5 | |
| Tempo gasto (horas) | |
| Bloqueios principais | |
| Dívida cognitiva | |

Lembre-se do checklist de verificação humana da apresentação.

## Dicas em três níveis

!!! dica1 "Nível 1: conceito"
    A1: 3 bytes viram 4 caracteres. A2: leituras × 2. B1: o documento por hora agrupa. C1: pense em quem lê e quem grava cada coleção.

!!! dica2 "Nível 2: estratégia"
    A2: gravações/dia = estações × 1 440 × 2. B2: grave antes de confirmar. C1: um bloco é um documento com configuração, não com dados.

!!! dica3 "Nível 3: primeiro passo"
    A1: 4 bytes = 32 bits → 6 caracteres sem preenchimento. A3: `allow read: if request.auth.uid == resource.data.dono`.

## Referências

- {{ref:firestore}}
- {{ref:fsrules}}
- {{ref:fsquota}}
- {{ref:fsbilling}}
- {{ref:fbauth}}
- {{ref:adminsdk}}
- {{ref:fbhosting}}
- {{ref:rfc7519}}
- {{ref:supabase}}
- {{ref:pocketbase}}
