# Nó de internet

Um nó com `modo = internet` continua sendo um nó normal (LoRa + Bluetooth) e,
além disso, troca pacotes pela internet com os nós de internet de **outras
regiões**. Uma mensagem enviada aqui chega a um usuário de outra cidade sem
que exista rádio entre as duas redes.

```
[usuário]--BLE--[nó]~~LoRa~~[nó de internet]==Wi-Fi/MQTT==[servidor]==[nó de internet]~~LoRa~~[nó]--BLE--[usuário]
        região 1                                                              região 2
```

## Como funciona

- Tudo que o nó de internet **transmite no rádio** (mensagens, blocos, ACK)
  ele também publica no servidor. O que **chega do servidor** entra como se
  tivesse chegado pelo rádio: é guardado, entregue por Bluetooth se o
  destinatário estiver ali e retransmitido no LoRa local com TTL − 1.
- A internet conta como um salto. A deduplicação pelo ID da mensagem evita
  laços, e o que veio da internet não é devolvido para ela.
- Presença (IDI 6), NACK e respostas a NACK **não** vão para a internet: só
  valem entre vizinhos de rádio.
- Servidor fora do ar ou Wi-Fi caído: o nó segue como nó normal; as mensagens
  ficam guardadas e atravessam no próximo reenvio periódico.
- Wi-Fi e MQTT rodam numa tarefa separada, para o nó não deixar de ouvir o
  rádio enquanto conecta.

Protocolo: MQTT, tópico `redelora/<rede>/p`, conteúdo `id_do_no(4) pacote`
(o ID serve para o nó ignorar o que ele mesmo publicou).

## Segurança

| Risco | Proteção |
|---|---|
| Alguém na internet lê os pacotes em trânsito | TLS entre o nó e o servidor (`tls = sim`) |
| Servidor falso | o nó confere o certificado (`certificado = ca.pem`) |
| Estranho se conecta ao servidor | usuário e senha obrigatórios; sem acesso anônimo |
| Usuário de uma rede lê outra | cada usuário só acessa o tópico da própria rede (ACL) |
| O dono do servidor lê as mensagens | só a criptografia ponta a ponta (nível 1) resolve |

Foi por isso que o MQTT foi mantido em vez de um servidor próprio: com essas
quatro proteções ninguém não autorizado vê os pacotes, e o conteúdo das
mensagens nível 1 nem o servidor consegue ler. Sem TLS e sem senha o MQTT
**não** é seguro: não publique a porta 1883 na internet.

## Servidor (`servidor/mqtt/`)

```bash
cd servidor/mqtt
./preparar.sh mqtt.meudominio.com   # ou o IP; cria os certificados (uma vez)
./usuario.sh no-centro campus       # um usuário por nó; "campus" é o nome da rede
./usuario.sh no-bairro campus
docker compose up -d
./testar.sh                         # confere as proteções acima
```

`./testar.sh` em 2026-11-14 (Mosquitto 2.1.2): 7 de 7 — anônimo e senha
errada recusados, TLS aceito, certificado de outra autoridade recusado, nó da
mesma rede recebe, usuário de outra rede não lê nem publica.

### Alternativa: servidor MQTT gerenciado

Qualquer servidor MQTT com TLS e usuário e senha serve; o firmware não muda.
Nos testes de 2026-11-16 foi usado o **EMQX Cloud Serverless** (plano com
cota gratuita mensal), porque dispensa manter uma máquina no ar:

1. Crie um *deployment* Serverless e confira que o limite de gasto está em 0.
2. Em *Access Control → Authentication*, crie um usuário por nó.
3. No `config.ini` de cada nó: `servidor` = endereço do deployment,
   `porta = 8883`, `tls = sim`, `usuario` e `senha` do nó.
4. `certificado`: a autoridade que assina o servidor. No EMQX Serverless era a
   **DigiCert Global Root G2**; confira com
   `openssl s_client -connect <servidor>:8883 -showcerts` e grave o `.pem` da
   raiz no cartão ou na memória interna.

Diferenças em relação ao Mosquitto deste repositório: não há a lista de
acesso por rede criada pelo `usuario.sh` (todos os usuários do deployment
enxergam todos os tópicos, a menos que se configure a autorização no painel),
e o serviço depende da cota e da continuidade do plano gratuito.

## Nó

No `config.ini` ([configuração](configuracao.md)):

```ini
[no]
modo = internet

[wifi]
nome = MinhaRede
senha = minha-senha

[internet]
servidor = mqtt.meudominio.com
porta = 8883
tls = sim
usuario = no-centro
senha = senha-do-no
rede = campus
certificado = ca.pem        # copie servidor/mqtt/dados/certs/ca.pem para o cartão
```

Sem cartão, as mesmas linhas entram pela serial com `config+ ...`; o
`ca.pem` vai para a memória interna com `pio run -t uploadfs` (pasta
`firmware_no/data/`). Sem `certificado`, a conexão é cifrada mas o nó não
confere quem é o servidor.

No log: `NET <servidor> rede <rede>`, depois `NET ligada ao servidor`,
`NET sem Wi-Fi` ou `NET sem servidor (<código>)`; `NET> MSG 1A2B t6` para
cada pacote vindo da internet. A página STATUS mostra `NET ok <pacotes>`.

Códigos de `NET sem servidor`: −4 tempo esgotado, −2 falha de rede/TLS,
4 usuário ou senha errados, 5 não autorizado.

### Teste rápido em casa (notebook como servidor)

1. `./preparar.sh <IP do notebook na rede Wi-Fi>` e crie dois usuários.
2. `docker compose up -d` (a porta 8883 fica aberta na rede local).
3. Nos dois nós: `modo = internet`, o Wi-Fi, `servidor = <IP do notebook>`.
4. Para garantir que os nós não se ouvem pelo rádio, afaste-os ou mude num
   deles `frequencia_mhz` **e** `spreading_factor`: lado a lado, só a
   frequência diferente não isola. Assim uma mensagem de um para o outro só
   passa pela internet.

## Testes

- Lógica (simulador, `test_no_de_internet_*`): duas regiões sem rádio entre
  si, mensagem curta e em blocos nos dois sentidos, ACK de volta, nada de
  presença/NACK na internet, servidor fora do ar, redes com nomes diferentes.
- Servidor: `servidor/mqtt/testar.sh`.
- Hardware, 2026-11-16: dois nós com Wi-Fi real e servidor na nuvem, isolados
  no rádio, **16 de 16** no roteiro `teste_ble.dart`, tudo pela internet
  (resultados e observações em [testes.md](testes.md), seção 4.1).
- **Não observado:** Wi-Fi que cai e volta no meio de uma conversa.

## Limites conhecidos

- A internet é muito mais rápida que o LoRa: uma rede movimentada do outro
  lado pode encher a fila de transmissão do nó. A fila MQTT de entrada guarda
  24 pacotes; o excesso é descartado e volta nos reenvios.
- Todo nó de internet da mesma `rede` recebe tudo. Para separar regiões que
  não devem se falar, use nomes de rede diferentes.
