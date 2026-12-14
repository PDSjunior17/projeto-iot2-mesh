# Integração dos servidores à AWS

Situação em 2026-11-23. Este documento explica como levar para a nuvem da AWS
os servidores que hoje rodam no notebook, com o passo a passo, a ordem de troca
e como voltar atrás se algo der errado.

> **Decisão.** A AWS deixa de ser descartada (ver `docs/proximos_passos.md`,
> `docs/documentacao_projeto.md`, D-34). Os servidores do notebook passam para
> uma instância EC2. O que já está na nuvem continua lá: o servidor MQTT (EMQX
> Cloud), o Firestore e o site (Firebase).

> **Implantado em 2026-12-13 (versão simplificada, temporária).** EC2 `t3.small`
> em us-east-1 (ao lado do EMQX), Ubuntu 24.04, disco único de 20 GB + 2 GB de
> swap, IP elástico `34.196.221.113`. Sem domínio: o HTTPS usa
> `https://34-196-221-113.sslip.io` (Let's Encrypt pelo Caddy). Tudo foi
> copiado e subido por `servidor/aws/implantar.sh <IP> <chave.pem>`, que usa
> `servidor/aws/docker-compose.override.yml` (Caddy; porta 8090 fechada) sem
> alterar os compose originais. Receptor e anunciador são compilados no
> notebook (mesma arquitetura) e só o executável vai para a EC2. Arquivos de
> teste do IPFS não foram migrados. No notebook, receptor e anunciador foram
> desligados (`docker compose down`) e o túnel parado (`docker stop`, não
> removido). Verificado: `/saude` ok, 12 de 12 testes do servidor de arquivos,
> leitura simulada da estação confirmada pelo receptor, anúncio publicado.
>
> **Para desligar e parar de pagar:** no console, EC2 › Instâncias ›
> *Encerrar* a `rede-lora-servidores` **e** EC2 › IPs elásticos › *Liberar*
> o endereço (IP elástico solto continua sendo cobrado). Para voltar ao
> notebook: passo 12 (`docker start tunel-rede-lora` e `docker compose up -d`
> no receptor e no anunciador; o anunciador do notebook não usa `URL_FIXA`).

## 1. O que muda e o que fica

| Serviço | Hoje | Depois | Observação |
|---|---|---|---|
| Receptor (`servidor/receptor`) | notebook, Docker | EC2, Docker | grava no Firestore; sem porta de entrada |
| Servidor de arquivos (`servidor/ipfs/api`) | notebook, Docker | EC2, Docker, atrás do Caddy | passa a ter endereço HTTPS fixo |
| Nó IPFS (`ipfs/kubo`) | notebook, Docker | EC2, Docker | só é acessado pela API; porta 5001 fica fechada |
| Anunciador (`servidor/anunciador`) | notebook, Docker | EC2, Docker | publica o endereço e o token no MQTT |
| Túnel Cloudflare (`tunel-rede-lora`) | notebook | **desligado** | deixa de ser necessário com o endereço fixo |
| EMQX Cloud (MQTT) | nuvem | nuvem (sem mudança) | nós de internet continuam apontando para ele |
| Firestore e site | Firebase | Firebase (sem mudança) | |

Fora do escopo desta migração, mas possível depois: rodar o próprio Mosquitto
(`servidor/mqtt`) na EC2 no lugar do EMQX. Exigiria mudar o endereço
`internet.servidor` de todos os nós.

## 2. Pré-requisitos

- **Conta AWS** com MFA ativado na conta raiz e um usuário administrador
  separado para o dia a dia (não use a conta raiz para rotina).
- **Alerta de orçamento** no AWS Budgets (por exemplo, US$ 20/mês), para ser
  avisado de custo inesperado.
- **Domínio próprio** (ou subdomínio de um que você já tenha). O certificado HTTPS
  gratuito (Let's Encrypt) exige nome de domínio. Para testes, é possível usar
  um nome do tipo `<IP com traços>.nip.io`, mas tem limite de emissões; para uso
  real, use um domínio.
- **Chave SSH** criada no notebook (`ssh-keygen -t ed25519 -f ~/.ssh/rede-lora-aws`).
- **Arquivos sensíveis em mãos**, que não vão para o git: `servidor/ipfs/.env`
  (token), `servidor/anunciador/.env`, `servidor/receptor/.env`, o `.json` da
  chave de serviço do Firebase, e `servidor/receptor/estado/chave.hex` se a
  criptografia de nível 1 do receptor estiver em uso.

## 3. Escolhas recomendadas

| Item | Recomendação | Motivo |
|---|---|---|
| Região | `sa-east-1` (São Paulo) | menor atraso para os nós no Brasil. Costuma custar mais que `us-east-1`; confira na calculadora |
| Tipo | `t3.small` (2 vCPU, 2 GB), x86_64 | compatível com os executáveis compilados no notebook e com a imagem `ipfs/kubo` |
| Sistema | Ubuntu Server 24.04 LTS | suporte longo e pacotes Docker oficiais |
| Disco | EBS gp3 de 30 GB para o sistema, e um volume separado de 50 GB para `servidor/ipfs/dados` | arquivos ficam até 30 dias (`RETENCAO_DIAS`); aumente se a fila crescer |
| IP | Elastic IP | o endereço não muda ao reiniciar a instância |
| Backup | snapshots automáticos do EBS (Data Lifecycle Manager), diários | recupera o disco inteiro |

## 4. Passo a passo

Os comandos de terminal que rodam **na EC2** começam com `ec2$`. Os que rodam
**no notebook** começam com `pc$`.

### Passo 1: criar a instância

No console da AWS (EC2 › Executar instância):

1. Nome: `rede-lora-servidores`.
2. Imagem: Ubuntu Server 24.04 LTS (64 bits x86).
3. Tipo: `t3.small`.
4. Par de chaves: importe `~/.ssh/rede-lora-aws.pub`.
5. Armazenamento: 30 GB gp3 para o sistema e, em *Adicionar novo volume*, 50 GB gp3.
6. Grupo de segurança: crie um novo (passo 2).
7. Lance a instância.

### Passo 2: grupo de segurança (firewall)

Crie um grupo `rede-lora-servidores` com estas regras de entrada:

| Tipo | Porta | Origem | Para quê |
|---|---|---|---|
| SSH | 22 | **seu IP** (`Meu IP` no console) | administração |
| HTTP | 80 | 0.0.0.0/0 | o Caddy usa para emitir o certificado |
| HTTPS | 443 | 0.0.0.0/0 | o servidor de arquivos, para o aplicativo |

Não abra 8090, 5001 nem 1883. A porta 4001 (IPFS entre nós) é opcional e não é
necessária, porque o aplicativo busca os arquivos pela API.

Saída: deixe a regra padrão (tudo liberado).

### Passo 3: IP fixo e DNS

1. EC2 › Elastic IPs › *Alocar* e depois *Associar* à instância. Anote o IP.
2. No painel do seu provedor de DNS, crie um registro **A**:
   `arquivos.seudominio.com` → IP fixo.
3. Espere a propagação (`dig +short arquivos.seudominio.com` deve devolver o IP).

### Passo 4: acessar e endurecer a instância

```bash
pc$ ssh -i ~/.ssh/rede-lora-aws ubuntu@<IP fixo>
```

Na EC2, prepare o disco separado (o volume de 50 GB aparece como `/dev/nvme1n1`
em instâncias Nitro; confira com `lsblk`):

```bash
ec2$ sudo mkfs.ext4 /dev/nvme1n1
ec2$ sudo mkdir -p /dados && sudo mount /dev/nvme1n1 /dados
ec2$ UUID=$(sudo blkid -s UUID -o value /dev/nvme1n1)
ec2$ echo "UUID=$UUID /dados ext4 defaults,nofail 0 2" | sudo tee -a /etc/fstab
ec2$ sudo apt-get update && sudo apt-get -y upgrade
ec2$ sudo apt-get install -y unattended-upgrades
ec2$ sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
ec2$ sudo systemctl restart ssh
```

Desative o login por senha só depois de confirmar que a chave funciona (já
logou por ela, como acima).

### Passo 5: instalar Docker e Dart

Docker (repositório oficial):

```bash
ec2$ sudo apt-get install -y ca-certificates curl
ec2$ sudo install -m 0755 -d /etc/apt/keyrings
ec2$ sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
ec2$ echo "deb [signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" | sudo tee /etc/apt/sources.list.d/docker.list
ec2$ sudo apt-get update
ec2$ sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
ec2$ sudo usermod -aG docker ubuntu     # depois saia e entre de novo no SSH
```

Dart (os `iniciar.sh` do receptor e do anunciador compilam no próprio servidor).
Use a instalação oficial em <https://dart.dev/get-dart> (pacote `dart` pelo
repositório da Google). Confira a versão com `dart --version`. Versão mínima:
a que aparece em `pubspec.yaml` de `servidor/receptor`.

### Passo 6: copiar o projeto

Não há remote Git configurado (ver seção 6). Copie só o que os servidores
precisam, do notebook para a EC2, sem os arquivos de teste de hardware:

```bash
pc$ cd /home/paulo/Downloads/Iot2/rede_lora
pc$ rsync -av --exclude 'build/' --exclude 'dados/' --exclude 'indice/' \
      --exclude '.dart_tool/' --exclude 'estado/' \
      servidor/ipfs servidor/receptor servidor/anunciador \
      ubuntu@<IP fixo>:/dados/rede-lora/servidor/
```

`dados/`, `indice/` e `estado/` ficam de fora de propósito: são dados de
execução (ver passo 13, sobre migração). Os `.env` e a chave do Firebase são
copiados separadamente, no passo 7.

### Passo 7: segredos

Crie a pasta de segredos e copie os arquivos, sempre com permissão restrita:

```bash
ec2$ mkdir -p /dados/rede-lora/segredos && chmod 700 /dados/rede-lora/segredos
pc$  scp -i ~/.ssh/rede-lora-aws servidor/ipfs/.env         ubuntu@<IP>:/dados/rede-lora/servidor/ipfs/.env
pc$  scp -i ~/.ssh/rede-lora-aws servidor/anunciador/.env   ubuntu@<IP>:/dados/rede-lora/servidor/anunciador/.env
pc$  scp -i ~/.ssh/rede-lora-aws servidor/receptor/.env     ubuntu@<IP>:/dados/rede-lora/servidor/receptor/.env
pc$  scp -i ~/.ssh/rede-lora-aws <chave-firebase>.json      ubuntu@<IP>:/dados/rede-lora/segredos/firebase.json
ec2$ chmod 600 /dados/rede-lora/servidor/*/.env /dados/rede-lora/segredos/*
```

Ajuste no `.env` do receptor:

```
FIREBASE_CHAVE=/dados/rede-lora/segredos/firebase.json
```

Este é o caminho **no host**. O `docker-compose.yml` do receptor monta esse
arquivo dentro do contêiner.

Se a criptografia nível 1 do receptor estiver em uso, copie também o
`estado/chave.hex` para `/dados/rede-lora/servidor/receptor/estado/` (crie a
pasta antes, com `chmod 700`).

### Passo 8: servidor de arquivos com HTTPS

Edite `/dados/rede-lora/servidor/ipfs/docker-compose.yml` (na EC2):

1. No serviço `api`, **remova** a seção `ports:` (a porta 8090 não fica pública)
   e coloque no lugar:
   ```yaml
       expose:
         - "8090"
   ```
2. Acrescente o serviço do Caddy (proxy reverso com HTTPS automático):
   ```yaml
     caddy:
       image: caddy:2
       restart: unless-stopped
       depends_on: [api]
       ports:
         - "80:80"
         - "443:443"
       volumes:
         - ./Caddyfile:/etc/caddy/Caddyfile:ro
         - caddy_dados:/data
   volumes:
     caddy_dados:
   ```
3. Crie `Caddyfile` na mesma pasta:
   ```
   arquivos.seudominio.com {
       reverse_proxy api:8090
   }
   ```
4. Troque a pasta de dados do IPFS para o disco separado: no serviço `ipfs`, a
   linha `./dados:/data/ipfs` deve apontar para `/dados/rede-lora/servidor/ipfs/dados`
   (crie a pasta). Faça o mesmo com `./indice:/indice` do serviço `api`.

Suba e confira:

```bash
ec2$ cd /dados/rede-lora/servidor/ipfs
ec2$ docker compose up -d --build
ec2$ docker compose ps                       # ipfs e api "Up"; caddy "Up"
ec2$ curl -s https://arquivos.seudominio.com/saude      # {"ok": true}
```

Na primeira vez, o Caddy leva alguns segundos para obter o certificado. Se
falhar, veja `docker compose logs caddy`: o motivo mais comum é o DNS ainda não
propagado ou a porta 80 fechada.

### Passo 9: receptor

```bash
ec2$ cd /dados/rede-lora/servidor/receptor
ec2$ ./iniciar.sh               # compila o executável e sobe o contêiner
ec2$ docker compose logs -f     # esperado: "MQTT conectado"
```

Teste sem placas, a partir da EC2, mandando uma leitura simulada pelo MQTT:

```bash
ec2$ dart run tool/simular_estacao.dart "T=23.0;U=63.0;bat=90"
# esperado: "CONFIRMADO pelo receptor" e a leitura aparece no site
```

**Atenção:** não deixe o receptor rodando no notebook e na EC2 ao mesmo tempo
(ver passo 11).

### Passo 10: anunciador

No `.env` do anunciador (na EC2), defina o endereço fixo, que substitui a
leitura do túnel:

```
URL_FIXA=https://arquivos.seudominio.com
```

Depois:

```bash
ec2$ cd /dados/rede-lora/servidor/anunciador
ec2$ ./iniciar.sh
ec2$ docker compose logs -f     # esperado: "anunciado https://arquivos.seudominio.com em redelora/campus/arquivos"
```

Com `URL_FIXA`, o anunciador não precisa do cloudflared. Ele continua
publicando o anúncio retido a cada `INTERVALO` segundos (60 por padrão), e o
aplicativo adota o endereço depois de testar `/saude`.

### Passo 11: troca (corte)

Faça a troca em um momento tranquilo, porque há um intervalo curto sem
servidor. Ordem:

1. **No notebook, pare os serviços antigos** (para não haver dois receptores ou
   dois anunciadores publicando ao mesmo tempo):
   ```bash
   pc$ cd servidor/receptor && docker compose down
   pc$ cd ../anunciador && docker compose down
   pc$ cd ../ipfs && docker compose down
   pc$ docker rm -f tunel-rede-lora
   ```
2. **Na EC2, confirme** que `https://arquivos.seudominio.com/saude` responde e
   que o receptor e o anunciador estão em "MQTT conectado" / "anunciado".
3. **Teste de ponta a ponta:** no aplicativo, mande um arquivo pequeno, depois
   baixe-o. O endereço do servidor no app deve passar a ser o novo (ele adota
   o anúncio retido).
4. **Teste da estação:** `simular_estacao.dart` de novo; o site deve mostrar a
   leitura.

Em caso de problema, volte ao notebook (passo 12).

### Passo 12: voltar atrás (rollback)

Os dados do notebook não são apagados na troca. Para voltar:

```bash
ec2$ cd /dados/rede-lora/servidor/receptor && docker compose down
ec2$ cd ../anunciador && docker compose down
ec2$ cd ../ipfs && docker compose down
pc$  cd servidor/ipfs && docker compose up -d
pc$  cd ../receptor && docker compose up -d
pc$  cd ../anunciador && docker compose up -d
pc$  docker start tunel-rede-lora
```

Depois de voltar, o anunciador do notebook volta a publicar o endereço do
túnel. O túnel tem endereço novo a cada recriação; o aplicativo adota pelo
anúncio retido.

### Passo 13: dados existentes (migração)

A opção recomendada é **não migrar** os arquivos de teste: eles são de testes,
e o índice e a chave do nó IPFS não precisam acompanhar. Os posts já publicados
que apontam para arquivos do notebook deixarão de abrir.

Se for preciso preservar os arquivos, copie `servidor/ipfs/dados` e
`servidor/ipfs/indice` com a stack parada, depois de `docker compose down`:

```bash
pc$ rsync -av servidor/ipfs/dados servidor/ipfs/indice \
      ubuntu@<IP>:/dados/rede-lora/servidor/ipfs/
```

Se o `dados/` vier de outra máquina, confirme que as permissões e o dono
(`chown -R 1000:1000`, o usuário do contêiner do IPFS) estão corretos.

### Passo 14: backup e monitoramento

- **Snapshots:** no EC2 › Ciclo de vida do Data Lifecycle Manager, crie uma
  política diária para os dois volumes, com retenção de 7 dias.
- **Segredos:** guarde uma cópia cifrada de `/dados/rede-lora/segredos` e dos
  `.env` (por exemplo, num gerenciador de senhas ou num disco cifrado do
  notebook). Sem eles, a restauração não funciona.
- **Verificação:** um `cron` simples na EC2 pode checar `/saude` a cada 5 min
  e enviar alerta se falhar. O CloudWatch oferece alarme de
  `StatusCheckFailed` para a instância.
- **Atualizações:** `unattended-upgrades` aplica correções de segurança. Atualize
  as imagens (`docker compose pull && docker compose up -d`) manualmente, de vez
  em quando.

### Passo 15: documentação

Depois da troca, atualize:

- `docs/guia_implantacao.md`: seção 8 (o túnel deixa de ser usado) e seção 12
  (comandos).
- `docs/estacao_monitoramento.md`: seção 8 (verificação), que hoje usa
  `localhost:20241` e o túnel.
- `docs/documentacao_projeto.md` (D-34) e `docs/proximos_passos.md` (decisões
  e item 7 sobre endereço fixo, que fica resolvido).
- `docs/como_funciona/04_tecnologias.md`, que diz que a AWS foi descartada.

## 5. Custos (aproximados)

Os valores exatos mudam; confira na calculadora de preços da AWS antes de
contratar.

| Item | Ordem de grandeza |
|---|---|
| `t3.small` ligado 24 h | dezenas de dólares por mês em São Paulo |
| Volumes EBS (80 GB gp3) | poucos dólares por mês |
| Elastic IP | sem custo enquanto estiver associado a uma instância ligada |
| Tráfego de saída | cobrado por GB, depois de uma franquia. **Este é o item que cresce com o uso**: cada arquivo de até 200 MB baixado pelo aplicativo conta |
| Domínio | cerca de um valor anual de registro |

A conta nova pode ter créditos ou nível gratuito. Verifique no console.

## 6. Pendências que afetam a migração

- **Git.** O repositório **não tem remote configurado**; nada está no GitHub.
  Há alterações não commitadas, inclusive `servidor/anunciador/` e
  `servidor/agentes/`, que não estão no git. Antes de copiar a configuração
  para a nuvem, faça commit (ou ao menos guarde uma cópia). Lista completa em
  `docs/pendencias_projeto.md`.
- **Pacote de criptografia.** Confirme que `servidor/receptor` e
  `servidor/anunciador` usam a mesma versão de `flutter/rede_lora` que o
  aplicativo. Se mudar a biblioteca, o protocolo precisa continuar igual.
- **Um receptor por rede.** Dois receptores com o mesmo ID de usuário
  confirmam as mesmas mensagens e gravam duas vezes (o documento tem o mesmo
  ID, então não duplica, mas o trabalho é dobrado). Mantenha só um ativo.

## 7. Checklist final

- [ ] Conta AWS com MFA, usuário administrador e alerta de orçamento
- [ ] Instância `t3.small` com Ubuntu 24.04 e chave SSH; login por senha desligado
- [ ] Volume de 50 GB montado em `/dados`
- [ ] Grupo de segurança: só 22 (seu IP), 80 e 443
- [ ] Elastic IP associado; registro DNS `arquivos.seudominio.com` apontando para ele
- [ ] Docker e Dart instalados
- [ ] Projeto copiado sem `build/`, `dados/`, `indice/`, `estado/` (exceto se for migrar)
- [ ] `.env` e chave do Firebase copiados, com permissão 600
- [ ] `https://arquivos.seudominio.com/saude` responde `{"ok": true}`
- [ ] Receptor em "MQTT conectado"; leitura simulada confirmada e vista no site
- [ ] Anunciador publica o endereço fixo
- [ ] Serviços do notebook parados; túnel removido
- [ ] Envio e download de arquivo pelo aplicativo funcionam
- [ ] Snapshots e backup dos segredos configurados
- [ ] Documentação atualizada (passo 15)
