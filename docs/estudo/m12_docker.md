# Docker e Compose: contêineres para servidores

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Explicar o que é um **contêiner** (isolamento por *namespaces* e limites por *cgroups*) e como difere de uma máquina virtual.
2. Explicar **imagens**, **camadas** e **identificadores por conteúdo**, e o efeito do *cache* de construção.
3. Escrever e depurar um `Dockerfile` e um `compose.yaml` com serviços, redes, volumes, variáveis, *healthcheck* e política de reinício.
4. Calcular limites de CPU e memória, tempo de reinício com recuo exponencial e o espaço em disco de várias instâncias.
5. Endurecer um contêiner (usuário sem privilégio, sistema de arquivos somente leitura, capacidades mínimas) e justificar cada medida.
6. Diagnosticar falhas comuns: porta ocupada, permissões de volume, variável ausente, contêiner que sai sozinho.

Critério: 70% dos problemas A e B; projeto com todos os testes (inclusive o de queda) passando.

## Pré-requisitos e diagnóstico

Módulos 1, 5 e 10; linha de comando Linux (apêndice D).

1. O que é um processo e o que é um sistema de arquivos?
2. O que é uma porta TCP e o que significa "escutar" nela?
3. Por que um hash identifica um conteúdo?
4. Qual a diferença entre compilar e executar?
5. O que é uma variável de ambiente?

## Leituras-fonte

- {{ref:docker|visão geral}}, {{ref:dockerfile|referência do Dockerfile}}, {{ref:compose|referência do arquivo Compose}}
- {{ref:namespaces|isolamento de recursos}}, {{ref:cgroups|controle de recursos (cgroup v2)}}
- {{ref:oci|formato de imagem aberto}}, {{ref:systemd|política de reinício comparada}}

## Derivação guiada

**Premissas:** o contêiner compartilha o núcleo do sistema hospedeiro; o hospedeiro é confiável; o código dentro do contêiner pode ser parcialmente hostil. **[modelo]**

### D1. Isolamento e limites

**Passos demonstrados.** Um contêiner é um **processo** (ou grupo) do hospedeiro cercado por:
- *namespaces* de PID, rede, montagens, usuários, nomes de máquina e comunicação entre processos: o processo "vê" só os seus recursos;
- *cgroups*: limites e contabilidade de CPU, memória, E/S e número de processos.

No cgroup v2, o limite de CPU é `cpu.max = "<cota> <período>"` em microssegundos. A fração de CPU permitida é cota/período; `200000 100000` equivale a 2 CPUs.

**Lacunas:**
- (a) Calcule a cota para 0,25 CPU com período de 100 000 µs.
- (b) O que acontece se o processo excede o limite de memória? Descreva o encerramento pelo núcleo (*OOM kill*) e como detectar (código de saída 137).
- (c) Por que uma máquina virtual tem custo maior de memória e de partida que um contêiner?
- (d) Liste duas consequências de compartilhar o núcleo (vantagem e risco).

### D2. Imagens, camadas e identificadores

**Passos demonstrados.** Uma imagem é uma pilha de **camadas** somente leitura mais metadados. Cada camada tem um identificador que é o **hash do seu conteúdo** (como os objetos do Git, módulo 1). Ao executar, o Docker acrescenta uma camada **gravável** por cima; mudanças ali são copiadas na escrita (*copy-on-write*). Vários contêineres da mesma imagem compartilham as camadas inferiores.

**Lacunas:**
- (a) Uma imagem base de 80 MB e duas camadas de 20 MB e 5 MB. Dez contêineres escrevendo 3 MB cada: calcule o disco total e compare com dez cópias completas.
- (b) Por que dois `Dockerfile` que começam igual reaproveitam camadas e como uma mudança em um passo invalida todos os seguintes? (conecte ao grafo de dependências do módulo 5)
- (c) Por que a ordem `COPY` das dependências antes do `COPY` do código acelera a construção?
- (d) O que é um *digest* de imagem e por que ele é mais seguro que uma *tag* móvel?

### D3. Dockerfile e Compose

**Passos demonstrados.** O `Dockerfile` descreve a construção: `FROM` (base), `COPY` e `RUN` (cada um cria uma camada), `ENV`, `USER`, `EXPOSE`, `CMD`/`ENTRYPOINT`. O `compose.yaml` descreve vários serviços: imagem ou construção, portas (`hospedeiro:contêiner`), volumes, variáveis, dependências, *healthcheck*, política de reinício. Em uma rede do Compose, cada serviço é encontrado pelo **nome do serviço** (DNS interno).

**Lacunas:**
- (a) Escreva (em palavras e depois em arquivo) o `Dockerfile` de um pequeno servidor HTTP, usando um estágio para construir e outro, mínimo, para executar (construção em múltiplos estágios). Qual a vantagem de tamanho e de superfície de ataque?
- (b) Descreva um `compose.yaml` com dois serviços: o servidor de arquivos e o nó IPFS, em que só o primeiro expõe porta.
- (c) Qual a diferença entre `ports` e `expose`? Por que não expor a API interna?
- (d) Qual a diferença entre um volume nomeado e um *bind mount*? Quando cada um?
- (e) Por que segredos não vão em `ENV` dentro da imagem, e onde colocá-los (arquivo `.env` fora do repositório, segredos do Compose)?

### D4. Reinício, saúde e recuo exponencial

**Passos demonstrados.** Políticas de reinício: `no`, `on-failure`, `always`, `unless-stopped`. O Docker aplica um atraso crescente entre reinícios consecutivos (começa em 100 ms e dobra até um máximo de 1 minuto; confira na documentação). O *healthcheck* executa um comando a cada *intervalo*; após *retries* falhas consecutivas o contêiner fica *unhealthy*.

**Lacunas:**
- (a) Calcule a sequência de atrasos e o número de reinícios até o atraso atingir o teto de 60 s.
- (b) Com intervalo de 30 s, tempo limite de 5 s e 3 tentativas, qual o tempo máximo até declarar *unhealthy* a partir da primeira falha?
- (c) Por que `unless-stopped` é adequado para um serviço de longa duração e como interage com um `docker kill` manual?
- (d) Diferencie "o processo morreu" de "o serviço está travado": qual o papel do *healthcheck*?

### D5. Endurecimento (*hardening*)

**Passos demonstrados.** Medidas: executar como **usuário sem privilégio**; sistema de arquivos **somente leitura** com `tmpfs` para o que precisa gravar; **remover capacidades** do Linux (`cap_drop: ALL`); não usar `--privileged`; limitar CPU, memória e processos; não montar o *socket* do Docker; fixar o *digest* da imagem.

**Lacunas:**
- (a) Para cada medida, escreva o ataque que ela dificulta.
- (b) Por que dar acesso ao *socket* do Docker equivale a dar `root` no hospedeiro?
- (c) Qual o risco de montar o diretório pessoal dentro do contêiner e como evitar problemas de permissão em volumes (UID/GID)?

## Perguntas de reflexão

1. Por que "funciona na minha máquina" é um problema que o contêiner reduz e qual problema ele **não** resolve?
2. Autoexplicação: por que camadas imutáveis com identificador por conteúdo permitem cache e distribuição eficientes?
3. Por que um contêiner que roda como `root` é perigoso mesmo isolado?
4. Quando uma máquina virtual é preferível a um contêiner?
5. Autoexplicação: por que o recuo exponencial evita que um serviço quebrado sobrecarregue o hospedeiro?
6. Por que persistir dados em volumes e não na camada gravável?
7. O que significa uma imagem "reproduzível" e por que `latest` atrapalha?
8. Para um serviço que escuta numa porta pública, quais cuidados além do contêiner são necessários (TLS, autenticação, limite de tamanho)?

## Exemplo resolvido

**Tarefa:** executar uma API simples em Python com reinício e limites.

```dockerfile
FROM python:3.13-slim
RUN useradd -r -u 10001 app
WORKDIR /app
COPY servidor.py .
USER 10001
EXPOSE 8090
CMD ["python", "servidor.py"]
```

```yaml
services:
  api:
    build: .
    restart: unless-stopped
    read_only: true
    cap_drop: [ALL]
    mem_limit: 256m
    pids_limit: 128
    ports: ["8090:8090"]
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request as u; u.urlopen('http://localhost:8090/saude')"]
      interval: 30s
      timeout: 5s
      retries: 3
```

**Comentário.** `USER` sem privilégio, `read_only`, `cap_drop`, limites e reinício somam camadas de defesa. O teste de queda: matar o processo dentro do contêiner (o Docker reinicia) e matar o contêiner com `docker kill` (que conta como parada manual e **não** reinicia com `unless-stopped`).

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule o `cpu.max` para 1,5 CPU e para 0,1 CPU com período de 100 000 µs.
- **A2** [GUIADO] Calcule o disco de 10 contêineres do D2(a) e a economia contra cópias completas.
- **A3** [GUIADO] Calcule os atrasos de reinício até chegar a 60 s e o tempo total acumulado.
- **A4** [GUIADO] **Intercalado (módulo 3):** um processo aloca em laço sem liberar: com limite de 256 MiB, qual o código de saída e como detectar pelo `docker inspect`? Que bug de C++ (módulo 3) isso lembra?

**Nível B (difícil)**

- **B1** [EXPLORADOR] Escreva o Dockerfile e o Compose de um servidor HTTP com construção em dois estágios, usuário sem privilégio, sistema de arquivos somente leitura, volume para dados e *healthcheck*; meça o tamanho da imagem de cada estágio.
- **B2** [EXPLORADOR] **Intercalado (módulo 11):** rode o serviço atrás de um proxy reverso com TLS e explique onde o TLS termina, onde o tráfego volta a ser claro e como proteger o trecho interno.
- **B3** [SEM CONSULTA] Explique, por escrito, o que acontece quando você roda `docker compose up -d` pela segunda vez sem mudar nada, e quando muda uma variável do `.env`.

**Nível C (desafio)**

- **C1** Projete a implantação de três serviços (servidor de arquivos, nó de armazenamento, receptor de mensagens) em uma máquina: redes, volumes, segredos, limites, ordem de partida, observabilidade e plano de recuperação após queda de energia.
- **C2** **Intercalado (módulo 6):** relacione o recuo exponencial do Docker, os *watchdogs* do FreeRTOS e as tentativas de reconexão MQTT: como evitar tempestades de reconexão quando todos os serviços reiniciam ao mesmo tempo (*jitter*)?

## Simulador (especificação)

**Pergunta:** como política de reinício, saúde e limites determinam a disponibilidade de um serviço?

**Modelo.** Um supervisor que executa um processo simulado que falha de acordo com uma distribuição (tempo até a falha exponencial) ou por sinais manuais; implementa as políticas, o recuo, o *healthcheck* e o limite de memória (processo com vazamento).

**Hipóteses:** tempo de partida fixo; falhas independentes.

**Parâmetros:** taxa de falha, tempo de partida, intervalo e tentativas de saúde, limite de memória, política.

**Saídas:** disponibilidade (fração do tempo em execução), número de reinícios, tempo médio entre falhas, atraso acumulado.

**Testes de validação obrigatórios:**
1. Sem falhas, disponibilidade = 100%.
2. Com `no`, o serviço nunca reinicia.
3. Os atrasos seguem 0,1, 0,2, 0,4, … com teto de 60 s.
4. O vazamento de memória causa saída 137 no tempo previsto = limite/taxa de vazamento.
5. Um `kill` manual com `unless-stopped` não reinicia.

**Experimentos:** preveja a disponibilidade com falha a cada 30 s e partida de 2 s; simule; compare `always` e `on-failure`.

**Limitações:** sem recursos de hospedeiro (CPU real) nem de rede.

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** empacotar e executar um serviço HTTP de upload e download de arquivos (a especificação é sua) em contêiner, com segurança e testes de queda.

**Restrições:** imagem final < 150 MB; usuário sem privilégio; sistema de arquivos somente leitura; segredo fora da imagem; limite de tamanho de arquivo configurável.

**Critérios de aceitação:**
1. `docker compose up -d` sobe o serviço, e o teste de saúde responde em < 2 s.
2. Um arquivo de 50 MB sobe e desce com hash idêntico; um arquivo acima do limite é recusado com o código HTTP correto.
3. Matar o processo dentro do contêiner o reinicia em < 10 s.
4. Reiniciar o hospedeiro (ou o serviço Docker) restaura o serviço sem intervenção.
5. O serviço roda sem privilégios, e uma tentativa de gravar fora do volume falha.

**Marcos:** M1 imagem; M2 Compose; M3 segurança; M4 testes de queda; M5 relatório de riscos.

**Limite de tempo por bloqueio:** 45 minutos.

**Escada de dicas:** (1) `docker logs` e `docker inspect` explicam quase tudo; (2) permissões de volume dependem do UID; (3) `docker exec` entra no contêiner.

**Riscos e segurança:** execute em máquina de testes; nunca monte o *socket* do Docker; nunca exponha o serviço sem autenticação à internet.

**Debrief:** o que o limite de memória protegeu? Que falha você não testou?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:podman|Podman}} | contêineres sem *daemon* central e com usuário sem privilégio por padrão | modelos de segurança diferentes para o mesmo formato de imagem | [EXPLORADOR] rode o mesmo Compose em Podman e liste as diferenças |
| {{ref:systemd|unidades do systemd}} | gerencia serviços direto no sistema, com `Restart=` e limites | o que o contêiner acrescenta (empacotamento) e o que não precisa (isolamento) | [EXPLORADOR] escreva uma unidade equivalente ao seu Compose |
| {{ref:kubernetes|Kubernetes}} | orquestra contêineres em vários computadores, com reinício, balanceamento e atualização gradual | quando a escala justifica a complexidade | [SEM CONSULTA] explique por que não usaria Kubernetes neste projeto |
| Máquinas virtuais | isolam o núcleo inteiro | isolamento mais forte a mais custo | [EXPLORADOR] compare memória e tempo de partida |

## Verificação sem consulta

**Quiz:**

1. O que são *namespaces* e *cgroups*?
2. O que é uma camada e como é identificada?
3. Como a ordem do Dockerfile afeta o *cache*?
4. Política de reinício e atrasos.
5. Três medidas de endurecimento.
6. Diferença entre volume e *bind mount*.
7. O que é saída 137?
8. Por que não montar o *socket* do Docker?

**Tarefa de reconstrução:** sem consultar, escreva o Compose de um serviço com reinício, saúde, limites e volume, e explique cada linha.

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
    A1: cota/período = fração de CPU. A3: o atraso dobra a cada reinício. B1: dois estágios, um para construir e outro mínimo. C2: aleatoriedade espalha as tentativas.

!!! dica2 "Nível 2: estratégia"
    A2: camadas compartilhadas contam uma vez. B3: o Compose compara a configuração e só recria o que mudou.

!!! dica3 "Nível 3: primeiro passo"
    A1: 1,5 CPU = 150 000/100 000. A3: 0,1 · 2ⁿ ≥ 60.

## Referências

- {{ref:docker}}
- {{ref:dockerfile}}
- {{ref:compose}}
- {{ref:namespaces}}
- {{ref:cgroups}}
- {{ref:oci}}
- {{ref:podman}}
- {{ref:systemd}}
- {{ref:kubernetes}}
