# Roteiro: colocar os servidores na AWS do zero

Este roteiro cria uma máquina na AWS (EC2) que fica ligada o tempo todo, com três serviços em Docker:

| Serviço | Pasta | Para que serve |
|---|---|---|
| **Receptor** | `servidor/receptor` | recebe as leituras das estações pelo MQTT, grava no Firestore e entrega os comandos do site |
| **Servidor de arquivos (IPFS)** | `servidor/ipfs` | guarda as fotos e vídeos do feed (cifrados), com HTTPS automático pelo Caddy |
| **Anunciador** | `servidor/anunciador` | avisa aos aplicativos, pelo MQTT, o endereço e o token do servidor de arquivos |

Tempo: uns 40 minutos. Custo: cerca de **US$ 0,03 por hora** com a máquina ligada (~US$ 17/mês com t3.small, disco e IP). Antes de criar a conta, leia a seção "Desligar e apagar" no fim.

O broker MQTT (EMQX Cloud) e o Firebase **não** ficam na AWS. Faça antes:
- o **EMQX** (seção 7.1 de [guia_implantacao.md](guia_implantacao.md)), com um usuário para o receptor e outro para o anunciador;
- o **Firebase**, seguindo [roteiro_firebase.md](roteiro_firebase.md), até o passo 5 (chave de serviço).

## 1. Preparar o notebook

```bash
python3 configurar.py           # instala o Dart/Flutter e cria os .env a partir dos modelos
```

Preencha os três `.env`. Eles **não** vão para o git:

| Arquivo | Preencha |
|---|---|
| `servidor/receptor/.env` | `MQTT_SERVIDOR`, `MQTT_USUARIO`, `MQTT_SENHA` (usuário do receptor), `REDE` (igual ao `internet.rede` dos nós), `ID_RECEPTOR=C0`, `FIREBASE_CHAVE` (caminho do `.json`), `FIREBASE_BANCO` |
| `servidor/ipfs/.env` | `TOKEN` (o `configurar.py` já sorteia um), `MAX_MB`, `RETENCAO_DIAS` |
| `servidor/anunciador/.env` | `MQTT_*` (usuário com permissão de **publicar** em `redelora/<REDE>/arquivos`), `REDE` e o **mesmo** `TOKEN` do ipfs |

Teste o receptor no notebook antes de subir. A instância da AWS roda **a mesma imagem Docker**.

```bash
cd servidor/receptor && ./iniciar.sh && docker compose logs -f     # esperado: "MQTT conectado"
dart run tool/simular_estacao.dart --estacao F7 "T=24.5;U=55.0"     # esperado: CONFIRMADO pelo receptor
docker compose down                                                # para o local antes de subir na AWS
```

Compile também o anunciador: `cd servidor/anunciador && ./iniciar.sh`, depois `docker compose down`. O `implantar.sh` copia os binários já compilados.

## 2. Criar a conta e escolher a região

1. Crie a conta em https://aws.amazon.com (pede cartão).
2. No canto superior direito do console, escolha a região **us-east-1 (N. Virginia)**. É a mesma do EMQX do grupo e a mais barata.
3. **Recomendado:** em **Billing → Budgets**, crie um orçamento mensal (ex.: US$ 20) com alerta por e-mail.

## 3. Criar a máquina (EC2)

Abra **EC2 → Instâncias → Executar instâncias**:

| Campo | Valor |
|---|---|
| Nome | `rede-lora` |
| Imagem (AMI) | **Ubuntu Server 24.04 LTS**, 64 bits (x86) |
| Tipo | **t3.small** (2 GB de RAM; a t3.micro fica sem memória para compilar as imagens) |
| Par de chaves | **Criar novo par de chaves** → nome `rede-lora-aws`, tipo ED25519, formato `.pem`. O arquivo baixa uma vez só: guarde-o fora do repositório (`chmod 600 rede-lora-aws.pem`) |
| Rede: grupo de segurança | criar novo, com 3 regras de entrada (abaixo) |
| Armazenamento | 20 GiB gp3 |

Regras de entrada do grupo de segurança:

| Tipo | Porta | Origem | Para quê |
|---|---|---|---|
| SSH | 22 | **Meu IP** | só você administra a máquina |
| HTTP | 80 | 0.0.0.0/0 | o Caddy obter o certificado HTTPS (Let's Encrypt) |
| HTTPS | 443 | 0.0.0.0/0 | os aplicativos enviarem e baixarem arquivos |

O receptor e o anunciador **não precisam de porta aberta**: eles só fazem conexões de saída para o EMQX e o Firebase.

Clique em **Executar instância**.

## 4. Fixar o endereço (IP elástico)

Sem isto, o IP muda a cada vez que a máquina é desligada e ligada, e o endereço HTTPS do servidor de arquivos para de funcionar.

1. **EC2 → IPs elásticos → Alocar endereço IP elástico → Alocar.**
2. Selecione o IP → **Ações → Associar endereço IP elástico** → escolha a instância `rede-lora`.
3. Anote o IP (ex.: `34.196.221.113`). O endereço do servidor de arquivos será `https://34-196-221-113.sslip.io`. O sslip.io transforma o IP em nome sem precisar comprar domínio.

## 5. Instalar o Docker na máquina

```bash
ssh -i rede-lora-aws.pem ubuntu@<IP>
sudo apt-get update && sudo apt-get install -y docker.io docker-compose-v2
sudo usermod -aG docker ubuntu
exit                                   # saia e entre de novo para o grupo docker valer
ssh -i rede-lora-aws.pem ubuntu@<IP> docker ps    # deve listar vazio, sem erro de permissão
```

## 6. Enviar e subir os servidores

No notebook, na raiz do repositório:

```bash
servidor/aws/implantar.sh <IP> /caminho/rede-lora-aws.pem
```

O script:
- copia `servidor/ipfs`, `servidor/receptor` e `servidor/anunciador` para `/home/ubuntu/rede-lora`, sem os `.env` e sem dados;
- envia os segredos por `scp`, com permissão 600: os três `.env` e a chave do Firebase (em `segredos/firebase.json`). Ele mesmo ajusta `FIREBASE_CHAVE`, `DOMINIO` e `URL_FIXA` para os caminhos e o endereço da EC2;
- sobe os contêineres. No fim, deve listar `receptor-receptor-1`, `ipfs-api-1`, `ipfs-ipfs-1`, `ipfs-caddy-1` e `anunciador-anunciador-1`, todos `Up`.

Todos os contêineres usam `restart: unless-stopped`: voltam sozinhos se a máquina reiniciar.

## 7. Conferir

```bash
# servidor de arquivos (o primeiro acesso pode levar ~1 min, enquanto o Caddy obtém o certificado)
curl https://<IP-com-traços>.sslip.io/saude                     # {"ok": true}

# receptor: do notebook, uma leitura simulada tem que ser confirmada pela AWS
cd servidor/receptor && dart run tool/simular_estacao.dart --estacao F7 "T=24.5;U=55.0"
dart run tool/limpar_testes.dart --estacao 000000F7 --apagar     # apaga o teste do Firestore

# logs na máquina
ssh -i rede-lora-aws.pem ubuntu@<IP> "docker logs --tail 20 receptor-receptor-1; docker logs --tail 5 anunciador-anunciador-1"
#   receptor:   "MQTT conectado" e "comandos do site: consulta a cada 15 s"
#   anunciador: "anunciado https://<IP-com-traços>.sslip.io em redelora/<REDE>/arquivos"
```

No aplicativo de mensagens, publique uma foto no feed: ela deve chegar ao outro aparelho. Isso mostra que o app achou o servidor de arquivos pelo anúncio.

## 8. Operação do dia a dia

| Quero | Faço |
|---|---|
| Atualizar depois de mudar o código | compilar no notebook (`iniciar.sh` de cada servidor) e rodar o `implantar.sh` de novo |
| Ver os logs | `ssh ... "docker logs -f receptor-receptor-1"` |
| Reiniciar um serviço | `ssh ... "cd rede-lora/receptor && docker compose restart"` |
| A AWS caiu e preciso do receptor já | no notebook: `cd servidor/receptor && ./iniciar.sh` (assume na hora; pare-o quando a AWS voltar) |
| Trocar o token do servidor de arquivos | mudar `TOKEN` nos `.env` do ipfs e do anunciador e rodar o `implantar.sh` |

Desligar a instância pelo console (**Estado da instância → Interromper**) para a cobrança da máquina, mas o disco e o IP elástico continuam cobrando, pouco. Ao ligar de novo (**Iniciar**), os contêineres voltam sozinhos em ~1 minuto e o IP elástico continua o mesmo.

## 9. Desligar e apagar (fim do projeto)

Para não ter cobrança nenhuma depois:

1. **EC2 → Instâncias** → selecione `rede-lora` → **Estado da instância → Encerrar**. Isso apaga a máquina e o disco.
2. **EC2 → IPs elásticos** → selecione o IP → **Ações → Liberar endereços IP elásticos**. IP parado sem máquina também é cobrado.
3. **EC2 → Grupos de segurança**: apague o grupo criado (opcional, não cobra).
4. **EC2 → Pares de chaves**: apague `rede-lora-aws` (opcional) e o `.pem` do seu computador.
5. No EMQX, apague os usuários que não forem mais usados.
6. Confira em **Billing → Bills** no mês seguinte que não sobrou nada.

## Problemas comuns

| Sintoma | Causa provável | Solução |
|---|---|---|
| `ssh: Connection timed out` | instância parada, IP mudou ou a regra SSH só vale para o seu IP antigo | ver o estado no console; atualizar a regra "Meu IP" |
| `curl .../saude` sem resposta | portas 80/443 fechadas, ou o Caddy ainda obtendo o certificado | conferir o grupo de segurança; `docker logs ipfs-caddy-1` |
| Simulador: `SEM CONFIRMACAO` | receptor parado, `REDE` ou `ID_RECEPTOR` diferentes, usuário MQTT errado | `docker logs receptor-receptor-1`; conferir o `.env` |
| `implantar.sh`: "permission denied" no Docker | o usuário ubuntu ainda não está no grupo docker | passo 5: sair e entrar de novo no SSH |
| Compilação das imagens fica sem memória | tipo t3.micro (1 GB) | usar t3.small |
| App não envia fotos | anunciador parado ou `TOKEN` diferente entre ipfs e anunciador | `docker logs anunciador-anunciador-1`; igualar os tokens |
