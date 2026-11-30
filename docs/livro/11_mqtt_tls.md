# Internet: MQTT, TLS e o nó de internet

Um nó de internet liga a rede LoRa de uma região às de outras regiões: uma mensagem enviada aqui chega a um usuário de outra cidade sem que exista rádio entre as duas redes. Ele usa dois padrões da internet: **MQTT** para trocar pacotes e **TLS** para protegê-los.

{{fig:mqtt|O nó de internet publica e assina no servidor MQTT, por Wi-Fi e TLS}}

## MQTT

O **MQTT** (*Message Queuing Telemetry Transport*) é um protocolo de mensagens leve para dispositivos de IoT, baseado em **publicar e assinar**:

- Um **servidor** (*broker*) recebe e distribui as mensagens.
- Os **clientes** se conectam ao servidor. Cada mensagem é publicada num **tópico** (um texto hierárquico como `redelora/campus/p`).
- Quem **assinou** um tópico recebe tudo que for publicado nele. Quem publica não sabe quem recebe.

Conceitos que aparecem no projeto:

| Conceito | Significado | No projeto |
|---|---|---|
| **QoS** | garantia de entrega: 0 (no máximo uma vez), 1 (pelo menos uma), 2 (exatamente uma) | QoS 0: a rede LoRa já reenvia o que se perde |
| **Keep-alive** | intervalo em que o cliente avisa que está vivo | 30 s |
| **ID de cliente** | nome único da conexão | `rl-<ID do nó em hexadecimal>` |
| **Usuário e senha** | autenticação no servidor | obrigatórios; sem acesso anônimo |
| **ACL** | quem pode publicar ou assinar cada tópico | no Mosquitto do projeto, cada usuário só acessa o tópico da própria rede |
| **Porta** | 1883 sem TLS, **8883 com TLS** | 8883 |

### O que o projeto publica

- **Tópico:** `redelora/<rede>/p`, em que `<rede>` é o nome configurado em `internet.rede`. Só nós com o mesmo nome de rede trocam pacotes.
- **Conteúdo:** `id_do_nó(4) pacote`, em que o ID (4 bytes, little-endian) identifica o nó de origem e o pacote é um pacote da rede (6 a 128 bytes).

### Como o nó usa o servidor

- Tudo que o nó **transmite no rádio** (mensagens, blocos, ACK) ele também **publica** no servidor.
- O que **chega do servidor** entra como se tivesse vindo pelo rádio: é guardado, entregue por BLE se o destinatário estiver ali e **retransmitido no LoRa local com TTL − 1**.
- A internet conta como **um salto**; a deduplicação pelo `msg_id` evita laços, e o que veio da internet não é devolvido a ela.
- **Presença, NACK e resumo não vão para a internet**: só valem entre vizinhos de rádio.
- O ID do nó no conteúdo serve para o nó **ignorar o que ele mesmo publicou** (todos os assinantes recebem de volta o que publicam).
- Servidor fora do ar ou Wi-Fi caído: o nó segue como nó normal; as mensagens ficam guardadas e atravessam no próximo reenvio periódico.

A biblioteca usada é a **PubSubClient 2.8**, com buffer de 256 bytes, e as filas de 24 pacotes entre a tarefa da ponte e o núcleo: se a internet entregar mais depressa que o rádio consegue transmitir, o excesso é descartado e volta nos reenvios.

## TLS: o que protege

O **TLS** (*Transport Layer Security*, o "S" do HTTPS) dá ao canal entre o nó e o servidor:

- **Confidencialidade:** ninguém no caminho lê os pacotes.
- **Autenticação do servidor:** o nó confere que está falando com o servidor certo, e não com um impostor.
- **Integridade:** ninguém altera os dados no caminho.

### Certificados e autoridades

O servidor apresenta um **certificado**: um documento assinado que liga um **nome** (o endereço do servidor) a uma **chave pública**. Quem assina é uma **autoridade certificadora** (CA). O cliente confia numa lista de CAs e verifica a **cadeia**: certificado do servidor → CA intermediária → CA **raiz**, que ele já conhece. Para isso confere:

- a assinatura de cada elo;
- que o nome do servidor consta no certificado (campo SAN);
- que o certificado **não expirou** (por isso o nó precisa da hora certa: ele a pede por NTP antes de conectar).

No nó, o certificado da **raiz** fica no arquivo `ca.pem` (no cartão ou na memória interna) e é indicado em `internet.certificado`. Sem ele, a conexão é cifrada mas o nó **não confere quem é o servidor**.

!!! dica "Dica: descobrir a raiz de um servidor"
    `echo | openssl s_client -connect <servidor>:8883 -servername <servidor> -showcerts` mostra a cadeia. No EMQX Cloud Serverless a raiz era a **DigiCert Global Root G2**, que também está no repositório de certificados do sistema do computador.

### Os riscos e as proteções

| Risco | Proteção |
|---|---|
| Alguém na internet lê os pacotes em trânsito | TLS entre o nó e o servidor (`tls = sim`) |
| Servidor falso | o nó confere o certificado (`certificado = ca.pem`) |
| Estranho se conecta ao servidor | usuário e senha obrigatórios; sem acesso anônimo |
| Usuário de uma rede lê outra | cada usuário só acessa o tópico da própria rede (ACL) |
| O dono do servidor lê as mensagens | só a **criptografia ponta a ponta** (nível 1) resolve |

O servidor MQTT **não é confiável para o conteúdo**: ele vê todos os pacotes. É por isso que o nível 1 de criptografia (capítulo 6) é independente do TLS. Sem TLS e sem senha o MQTT **não é seguro**: nunca publique a porta 1883 na internet.

## Os servidores

### Mosquitto próprio (`servidor/mqtt`)

O repositório traz um servidor **Eclipse Mosquitto** em Docker, com:

- `preparar.sh <endereço>`: cria uma autoridade certificadora própria e o certificado do servidor;
- `usuario.sh <usuário> <rede>`: cria um usuário com acesso só ao tópico da rede dele (ACL);
- `docker compose up -d` e `testar.sh` (7 de 7).

Vantagem: controle total e ACL por rede. Desvantagem: precisa de uma máquina com endereço fixo.

### EMQX Cloud Serverless (usado nos testes)

Um servidor gerenciado, com cota gratuita mensal (os números anunciados eram da ordem de 1 milhão de minutos de sessão e 1 GB de tráfego; **confira na página do serviço**). Foi escolhido porque dispensa manter uma máquina e porque a AWS não era exigência. Dois nós ligados o mês todo consomem cerca de 86 mil minutos de sessão.

Passos (detalhes no capítulo 15): criar o *deployment* Serverless com **limite de gasto em 0**; criar **um usuário por nó** e um para o receptor; baixar ou localizar o certificado da raiz.

Diferença para o Mosquitto do projeto: não há a ACL por rede criada pelo `usuario.sh`; todos os usuários do deployment enxergam todos os tópicos, a menos que se configure a autorização no painel.

!!! aviso "Aviso: serviços gratuitos mudam"
    Durante este projeto o plano gratuito do HiveMQ Cloud Serverless foi descontinuado (os clusters existentes deixam de funcionar em 2026-12-31). Antes de depender de um plano gratuito, confira a página de preços e tenha uma alternativa (outro serviço ou o Mosquitto próprio).

## Configuração do nó

```ini
[no]
modo = internet

[wifi]
nome = MinhaRede          ; precisa ser de 2,4 GHz
senha = minha-senha

[internet]
servidor = xxxx.ala.us-east-1.emqxsl.com
porta = 8883
tls = sim
usuario = no-aea4
senha = senha-do-no
rede = campus
certificado = ca.pem
```

Sem cartão, as mesmas linhas entram pela serial com `config+ ...`; o `ca.pem` vai para a memória interna com `pio run -t uploadfs` (pasta `firmware_no/data/`, ou `PLATFORMIO_DATA_DIR` apontando para outra pasta).

### Códigos e mensagens do log

| Mensagem | Significado |
|---|---|
| `NET ligada ao servidor` | tudo certo |
| `NET sem Wi-Fi` | nome ou senha errados, rede de 5 GHz, roteador desligado |
| `NET sem servidor (-4)` | tempo esgotado |
| `NET sem servidor (-2)` | falha de rede ou de TLS (hora errada, certificado) |
| `NET sem servidor (4)` | usuário ou senha errados |
| `NET sem servidor (5)` | não autorizado |
| `NET certificado nao encontrado` | `ca.pem` ausente na memória indicada |

## Teste de ponta a ponta

Dois nós em `modo = internet`, **isolados no rádio** (frequência e SF diferentes), rodam o roteiro `teste_ble.dart`: tudo passa e os logs mostram `NET>` sem nenhum pacote válido pelo rádio. Resultado em 2026-11-16: 16 de 16. Ainda não observado: o Wi-Fi caindo e voltando no meio de uma conversa (observou-se só um nó que ficou meia hora sem Wi-Fi e conectou sozinho quando a rede voltou).

## O receptor também usa MQTT

O receptor das estações (capítulo 14) é mais um cliente MQTT: assina o mesmo tópico e age como **destinatário** da rede. Ele precisa de um **usuário próprio** no servidor, para que se possa apagar ou trocar a credencial sem mexer nos nós.

!!! exercicio "Exercício 11.1"
    Por que o nó precisa da **hora certa** para conferir o certificado do servidor? O que ele faz para obtê-la?

!!! exercicio "Exercício 11.2"
    O MQTT garante entrega com QoS 1 ou 2. Por que o projeto usa QoS 0 mesmo assim?

!!! exercicio "Exercício 11.3"
    Dois nós de internet em redes com nomes diferentes (`campus` e `casa`) trocam mensagens? E se os nomes forem iguais, mas os nós estiverem em cidades diferentes?

!!! exercicio "Exercício 11.4"
    Liste o que o dono do servidor MQTT consegue ver de uma mensagem cifrada no nível 1 e o que não consegue.
