# Gabarito do módulo 16: Firebase

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare. Cotas e preços mudam: confira as páginas oficiais.

## Derivação guiada

**D1.**
(a) `estacoes/{id}`: nome, local, último valor por grandeza, instante da última leitura, bateria. `estacoes/{id}/leituras/{leituraId}`: instante, valores. O último valor fica separado para que o painel leia **1 documento** para o estado atual em vez de uma consulta.
(b) Se o identificador vem da mensagem (por exemplo, o hash ou o identificador de rede), reenviar a mesma leitura sobrescreve o mesmo documento (idempotência) e não cria duplicata.
(c) IDs que crescem em sequência concentram as gravações em uma região do índice; o limite de gravações sustentadas por documento (da ordem de 1 por segundo) torna o documento "último valor" um ponto de estrangulamento se muitas fontes o atualizam. Distribua por estação.
(d) Um documento por leitura: gravações = leituras; leituras do painel = 1 por ponto. Um documento por hora: o painel lê 24 documentos por dia em vez de 1 440, mas cada leitura exige uma atualização do documento (1 gravação), o tamanho cresce até o limite do documento (60 leituras cabem folgadamente em 1 MiB).

**D2.**
(a) Permite **ler** qualquer documento em `estacoes/**` só para usuários autenticados que constam em `admins`; **nega** toda escrita pelo cliente. Quem escreve é o servidor com a conta de serviço, que ignora as regras.
(b) Permitidos: (1) admin lê uma estação; (2) admin lê uma leitura; (3) admin lista as leituras. Negados: (4) sem login lê; (5) usuário autenticado fora de `admins` lê; (6) admin tenta escrever uma leitura.
(c) Se nada é permitido sem uma regra explícita, esquecer uma regra nega em vez de expor. O erro comum: regras de teste (`if true`, ou `if request.time < data`) esquecidas e que expiram ou ficam abertas.
(d) Cada `exists` ou `get` cobra 1 leitura; em uma consulta que devolve 1 500 documentos, o resultado da regra para a coleção é avaliado uma vez para a consulta, mas regras que dependem do conteúdo de cada documento podem custar por documento. Mantenha as regras simples e sem `get` por documento.

**D3.**
(a) 3 bytes = 24 bits = 4 grupos de 6 bits = 4 caracteres. Para n bytes sem preenchimento: ⌈4n/3⌉ caracteres (por exemplo, 4 bytes → 6 caracteres; 32 bytes → 43).
(b) `eyJzdWIiOiJlc3RhY2FvMSIs…` decodifica para `{"sub":"estacao1",…`.
(c) A assinatura HS256 é `yLrnj0Zt8wn-g44MlTz3JcPT8WXzSlKVCIMp-3Fll6A` para o segredo de teste do enunciado; o token completo é `eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJlc3RhY2FvMSIsImV4cCI6MTgwMDAwMDAwMCwicm9sZSI6ImFkbWluIn0.yLrnj0Zt8wn-g44MlTz3JcPT8WXzSlKVCIMp-3Fll6A`.
(d) Decodificar só mostra o conteúdo, que qualquer um pode forjar. É preciso verificar a **assinatura** com a chave correta e as declarações: `exp` (não expirado), `iss` (emissor esperado), `aud` (destinado a este serviço).
(e) A carga é só codificada: qualquer observador a lê. Não ponha segredos na carga.
(f) O token de usuário prova a identidade e expira rápido. A conta de serviço tem uma chave privada; o servidor assina uma afirmação JWT e a troca por um token de acesso curto para chamar as APIs.

**D4.**
(a) Gravações/dia: 1 estação: 1 440 · 2 = **2 880**; 7 estações: **20 160**; 20 estações: **57 600**.
(b) ⌊50 000/1 500⌋ = **33** aberturas por dia.
(c) Reduções: (1) agrupar leituras em memória e gravar em lotes de 30 minutos (de 1 440 para 48 gravações por estação e por dia de cada tipo); (2) gravar o "último valor" a cada n minutos; (3) período padrão do painel menor (100 pontos em vez de 1 500); (4) um documento de resumo por hora. Recalcule com a sua escolha.
(d) Cotas de taxa: gravações por segundo por documento, operações por segundo no banco, tamanho do documento e de lote, e *throttling* de contas gratuitas.

**D5.**
(a) A `apiKey` só identifica o projeto para os serviços; o acesso é decidido pelas regras e pela autenticação. Com ela um atacante pode **tentar** acessar (e será barrado pelas regras), mas não lê nem grava dados protegidos. Pode abusar de cotas de alguns serviços; restrinja a chave por domínio.
(b) A chave da conta de serviço ignora as regras e dá acesso de administração. Vazada, permite ler, alterar e apagar todo o banco.
(c) SDK: tempo real e cache, mais pesado. REST: sem estado, simples e leve para um servidor que só grava.
(d) Etapas: criar o projeto; definir regras; configurar `firebase.json` (pasta pública); publicar com a ferramenta de linha de comando; verificar que a pasta pública não tem segredos.

## Reflexão (referência)

1. Consultas rápidas pedem dados já organizados pelo que se lê; repetir dados evita junções, ao custo de consistência e espaço.
2. O cliente é controlado pelo usuário; só o servidor garante o que é permitido.
3. Um token curto limita o estrago de um vazamento e evita transmitir a senha.
4. O conteúdo é público para quem tem o token; só a integridade é protegida.
5. Quando há muitas relações, consultas complexas e transações, ou análises agregadas.
6. Uma leitura após uma gravação vê o dado atualizado; importa para um painel ao vivo.
7. Prototipar tem pouco volume; saturam-se as cotas quando o número de estações ou de usuários cresce.
8. Troca-se a camada de acesso aos dados; a lógica do servidor permanece.

## Problemas

**A1.** `FB FF FE FD` em base64url: `-__-_Q` (sem preenchimento); em base64 comum: `+//+/Q==`. O início `eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9` decodifica para `{"alg":"HS256","typ":"JWT"}`.

**A2.** 2 880; 20 160; 57 600 gravações/dia. Com cota de 20 000, 7 estações já a excedem (20 160).

**A3.** `match /dados/{id} { allow read: if request.auth != null && request.auth.uid == resource.data.dono; allow write: if false; }`. Testes: dono lê (permitido); outro usuário lê (negado); sem login lê (negado); cliente escreve (negado).

**A4.** Comparar assinaturas com `==` termina no primeiro byte diferente: o tempo revela quantos bytes iniciais estão certos, permitindo descobrir uma assinatura byte a byte. Use comparação em tempo constante.

**B1.** Documento `estacoes/E5/horas/2026-11-18T14` com `valores: [...]` (≤ 60 itens) e um mapa de identificadores já vistos; gravação idempotente: uma transação ou atualização condicional que só acrescenta se o identificador ainda não está lá. Gravações/dia: continuam 1 por leitura (+ o último valor); leituras do painel: 24 documentos por dia de uma estação; tamanho: 60 × ≈ 100 bytes = 6 kB.

**B2.** Receptor: validar e decifrar; gravar no Firestore com identificador derivado do identificador da mensagem; só depois publicar o ACK. Falhas de rede ou de cota: não confirmar; a mensagem será reenviada pela rede; a idempotência garante que não duplica. Cota esgotada: registrar, acumular em disco e reenviar depois.

**B3.** `apiKey`: identifica o projeto, pública, vai no site. Token de ID: prova a identidade do usuário, curto, vai no cabeçalho de requisições. Chave de conta de serviço: segredo de administrador do servidor, nunca vai ao cliente nem ao repositório.

**C1.** Coleção `paineis/{uid}/blocos/{id}` com título, estação, grandeza, exibição, período, análise e parâmetros; regras: o dono lê e escreve; os blocos de um mesmo usuário e estação compartilham **uma** consulta de leituras (carregue uma vez e distribua), com período máximo; análises pesadas no receptor gravando resultados em `estacoes/{id}/analises`.

**C2.** Hosting: CDN, HTTPS e disponibilidade do provedor, custo baixo, sem depender do notebook. Servidor próprio por túnel: depende do notebook ligado e do túnel; mais controle; latência maior e endereço instável.

## Quiz

1. Documentos dentro de coleções; subcoleções; caminho identifica o documento.
2. `request.auth`, `request.resource.data` e `resource.data`.
3. `cabeçalho.carga.assinatura`; verifica assinatura, `exp`, `iss`, `aud`.
4. ⌈4n/3⌉.
5. A `apiKey` é pública; a chave da conta de serviço é secreta e ignora as regras.
6. Leituras = documentos devolvidos; some as aberturas.
7. Para que um reenvio não duplique.
8. Para que o esquecimento de uma regra negue em vez de expor.

**Reconstrução.** Regras: `autorizado()` = autenticado e presente em `admins`; leitura em `estacoes/**` se autorizado; escrita falsa. Seis testes do D2. Consumo do exemplo: 14 400 gravações/dia e 33 aberturas/dia.
