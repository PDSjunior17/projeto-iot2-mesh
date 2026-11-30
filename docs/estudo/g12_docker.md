# Gabarito do módulo 12: Docker e Compose

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) 0,25 CPU = `25000 100000`.
(b) O núcleo encerra um processo do contêiner (OOM kill) com SIGKILL; o código de saída é 128 + 9 = **137**; `docker inspect` mostra `OOMKilled: true`.
(c) Uma VM inicializa um núcleo inteiro e hardware virtual (GB e dezenas de segundos); o contêiner é um processo (MB e milissegundos).
(d) Vantagem: leveza e partida imediata. Risco: uma falha do núcleo compartilhado afeta todos, e o isolamento é mais fraco que o de uma VM.

**D2.**
(a) Camadas compartilhadas: 80 + 20 + 5 = 105 MB, mais 10·3 = 30 MB gravados: **135 MB**. Com dez cópias completas: 10·105 + 30 = **1 080 MB**; economia de 945 MB (87,5%).
(b) O identificador de uma camada é o hash do seu conteúdo e da camada pai; se um passo muda, o hash muda e todos os seguintes são recalculados (como o grafo de construção do módulo 5).
(c) Dependências mudam pouco e o código muda muito: copiando as dependências antes, a camada pesada fica em cache.
(d) O *digest* é o hash SHA-256 do manifesto da imagem e é imutável; uma *tag* pode ser apontada para outra imagem.

**D3.**
(a) Estágio 1: imagem com compilador, constrói o binário. Estágio 2: base mínima, só copia o binário e roda sem privilégio. Menor tamanho e menos ferramentas para o atacante.
(b) O serviço `ipfs` sem `ports` (só rede interna); o serviço `api` publica a porta 8090 e depende do `ipfs` pelo nome.
(c) `ports` publica no hospedeiro; `expose` apenas documenta a porta entre contêineres. A API interna não deve ser acessível de fora.
(d) Volume nomeado é gerenciado pelo Docker e portável (dados); *bind mount* mapeia um caminho do hospedeiro (configuração, desenvolvimento).
(e) Camadas guardam o conteúdo (qualquer um com a imagem extrai o segredo). Passe em tempo de execução (variáveis de um `.env` fora do repositório) ou use segredos do Compose.

**D4.**
(a) Atrasos: 0,1; 0,2; 0,4; 0,8; 1,6; 3,2; 6,4; 12,8; 25,6; 51,2 s; o 11º reinício calcularia 102,4 s e é limitado a **60 s**. Soma dos 10 primeiros: 0,1·(2¹⁰ − 1) = 102,3 s; com o 11º: **162,3 s**.
(b) Verificações em 0, 30 e 60 s; a terceira falha é confirmada ao fim do tempo limite (60 + 5): **65 s** após a primeira falha, até **95 s** se a falha começa logo depois de uma verificação boa.
(c) Reinicia após queda e após reinício do hospedeiro, mas respeita parada manual; um `docker kill` conta como parada manual e **não** reinicia.
(d) O *healthcheck* percebe o serviço travado com o processo vivo; só o orquestrador (ou um script) reage a *unhealthy*.

**D5.**
(a) Usuário sem privilégio: limita a escalada. Somente leitura: impede alterar binários e plantar *malware*. `cap_drop`: reduz o que o processo faz no núcleo. Sem `--privileged`: sem acesso a dispositivos. Limites: negação de serviço. Sem *socket*: evita criar contêineres. *Digest*: impede troca silenciosa da imagem.
(b) A API do Docker permite criar um contêiner privilegiado que monta o sistema de arquivos do hospedeiro: quem controla o *socket* controla o hospedeiro.
(c) Exposição de arquivos sensíveis. Para permissões, rode o processo com o mesmo UID/GID do dono do volume ou ajuste o dono do volume.

## Reflexão (referência)

1. O contêiner empacota dependências e configuração; não resolve diferenças de núcleo, de hardware ou de dados.
2. Camadas imutáveis com hash permitem reaproveitar o que não mudou e verificar integridade na distribuição.
3. Uma falha de isolamento dá `root` no hospedeiro; sem `root` o estrago é limitado.
4. Quando é preciso outro núcleo, isolamento forte entre inquilinos ou hardware virtual.
5. O atraso crescente diminui a carga de um laço de falha e dá tempo a dependências voltarem.
6. A camada gravável some com o contêiner; volumes persistem.
7. Reproduzível: o mesmo digest dá o mesmo resultado. `latest` muda.
8. TLS, autenticação, limites de tamanho e taxa, atualização da imagem e *logs*.

## Problemas

**A1.** 1,5 CPU: `150000 100000`; 0,1 CPU: `10000 100000`.

**A2.** 135 MB contra 1 080 MB; economia de 945 MB.

**A3.** 11 reinícios; atrasos acumulados de 162,3 s (D4a).

**A4.** Código de saída **137**; `docker inspect --format '{{.State.OOMKilled}}'` mostra `true`. Lembra o vazamento de memória em C++ (módulo 3, D6): alocação sem liberação.

**B1.** Resposta aberta: estágio de construção + estágio final mínimo; `USER` sem privilégio; `read_only: true` com `tmpfs` para temporários; volume para dados; `healthcheck`; compare os tamanhos das imagens.

**B2.** O proxy reverso termina o TLS: do cliente até o proxy o tráfego é cifrado; do proxy ao serviço pode ser HTTP claro dentro do hospedeiro ou da rede privada. Proteja o trecho interno com rede isolada, e, se necessário, TLS mútuo.

**B3.** Na segunda execução sem mudanças, o Compose informa que os serviços estão atualizados e **não recria** nada. Ao mudar uma variável do `.env`, recria só os serviços afetados com o novo ambiente.

**C1.** Resposta aberta: redes separadas (interna para o armazenamento), só a API exposta; volumes nomeados e *backup*; segredos fora da imagem; limites por serviço; ordem por saúde (`depends_on` com `condition`); `restart: unless-stopped`; teste de queda de energia (o hospedeiro volta e os serviços sobem).

**C2.** Quando tudo cai junto, todos tentam reconectar no mesmo instante e sobrecarregam o broker. **Jitter** (um atraso aleatório somado ao recuo exponencial) espalha as tentativas, como o atraso aleatório antes de transmitir no LoRa.

## Quiz

1. *Namespaces*: o que o processo enxerga; *cgroups*: quanto pode usar.
2. Camada somente leitura identificada pelo hash do conteúdo.
3. Passos que mudam com menos frequência vêm primeiro, para aproveitar o cache.
4. `no`, `on-failure`, `always`, `unless-stopped`; atraso dobra de 100 ms até 1 min.
5. Usuário sem privilégio, sistema somente leitura, `cap_drop`.
6. Volume é gerenciado pelo Docker; *bind mount* mapeia um caminho do hospedeiro.
7. 128 + 9: o processo recebeu SIGKILL (por falta de memória, por exemplo).
8. Dá controle total do hospedeiro.

**Reconstrução.** Resposta aberta com `restart`, `healthcheck`, `mem_limit`, `volumes` e `read_only`, cada linha com a razão.
