# Servidores (`servidor/`)

A malha LoRa funciona sem nenhum servidor. Eles entram para três coisas: ligar redes distantes pela internet, guardar os dados das estações e levar fotos e vídeos do feed. Todos rodam em Docker, no notebook ou na AWS ([roteiro_aws.md](roteiro_aws.md)).

```
 nó de internet ──TLS──▶ broker MQTT (EMQX Cloud ou servidor/mqtt) ◀──TLS── receptor ──▶ Firestore ──▶ site / app da estação
                                    ▲
                                    └── anunciador: "o servidor de arquivos está em https://… (token …)"
 aplicativo ──HTTPS──▶ servidor de arquivos (servidor/ipfs: API + kubo + Caddy)
```

| Pasta | Linguagem | O que faz | Onde roda no projeto |
|---|---|---|---|
| `servidor/mqtt` | Mosquitto (configuração) | broker MQTT próprio, opcional | não usado (o grupo usa o EMQX Cloud) |
| `servidor/receptor` | Dart | estações ↔ Firestore ↔ site | AWS EC2 |
| `servidor/ipfs` | Python + kubo + Caddy | arquivos do feed e das conversas | AWS EC2 |
| `servidor/anunciador` | Dart | publica o endereço do servidor de arquivos no MQTT | AWS EC2 |
| `servidor/aws` | shell + Caddy | implantação na EC2 | notebook → EC2 |

## Broker MQTT

Os nós de internet publicam e assinam em `redelora/<rede>/p`. Só nós com o mesmo `internet.rede` trocam pacotes.

**EMQX Cloud (usado no projeto):** plano gratuito (*serverless*), TLS na porta 8883, com usuário e senha por nó e para o receptor. Criação passo a passo na seção 7.1 de [guia_implantacao.md](guia_implantacao.md).

**Mosquitto próprio (`servidor/mqtt`)**, para quem quiser um broker seu:

```bash
cd servidor/mqtt
./preparar.sh <endereço do servidor>      # cria a autoridade (ca.pem) e o certificado do servidor
./usuario.sh no-sala campus               # cria um usuário que só acessa redelora/campus/#
docker compose up -d
./testar.sh                               # 7 testes de segurança (abaixo)
```

- Ninguém entra sem usuário e senha (`allow_anonymous false`).
- Cada usuário só acessa o tópico da sua rede, por ACL.
- O tráfego vai cifrado (TLS 1.2, porta 8883). O `ca.pem` vai para o cartão SD dos nós (`internet.certificado`).
- `testar.sh` confere: sem senha é recusado; senha errada é recusada; usuário certo com TLS é aceito; certificado de outra autoridade é recusado; nó da mesma rede recebe; usuário de outra rede não recebe; e não consegue publicar nela.

## Receptor (`servidor/receptor`)

Programa em Dart que se conecta ao MQTT **como se fosse um usuário da rede**, com ID próprio (`ID_RECEPTOR`, padrão `C0`). Ele:

- recebe as leituras das estações (`T=23.5;U=61;bat=87`, ou no projeto `cliques=11;luz=72`), confirma com ACK e grava em `estacoes/<id>/leituras` no Firestore;
- lê a coleção `comandos` (escrita pelo site e pelo app da estação) a cada 15 s, envia o comando à estação pela rede e registra o andamento (`pendente → enviado → entregue → respondido`);
- guarda o estado (mensagens a caminho) em `estado/` para continuar depois de reiniciar;
- pode exigir criptografia (`EXIGIR_CRIPTOGRAFIA=sim`): descarta o que chegar sem cifra.

Ferramentas em `tool/`: `simular_estacao.dart` (uma estação falsa pelo MQTT), `autorizar.dart` (dá acesso a uma conta do site), `publicar_regras.dart` (regras do Firestore), `limpar_testes.dart` (apaga dados de teste) e `contato.dart`. Detalhes em `servidor/receptor/README.md` e [estacao_monitoramento.md](estacao_monitoramento.md).

O receptor não guarda estado no servidor que não esteja no Firestore ou em `estado/`. Por isso, se a AWS cair, um receptor ligado no notebook com o mesmo `.env` assume na hora. Isso foi usado em 13/12/2026 e repetido nos testes de reprodução.

## Servidor de arquivos (`servidor/ipfs`)

Pelo rádio LoRa uma mensagem leva no máximo ~30 kB, e devagar. Fotos e vídeos vão pela internet: o aplicativo **cifra** o arquivo, envia ao servidor de arquivos e manda pelo rádio só a referência (~60 bytes). Formato e segurança em [arquivos_ipfs.md](arquivos_ipfs.md).

| Peça | Função |
|---|---|
| `ipfs` (kubo v0.32.1) | guarda os arquivos fixados (*pin*); só acessível pela rede interna do Docker |
| `api` (`api/servidor.py`, só biblioteca padrão do Python) | `POST /arquivos` com `Authorization: Bearer <TOKEN>`; `GET /arquivos/<multihash ou CID>`; `GET /saude` |
| `caddy` (só na AWS) | HTTPS com certificado Let's Encrypt automático, no endereço `<IP com traços>.sslip.io` |

- Envio só com o `TOKEN`. O download é livre, mas devolve só bytes cifrados: a chave de cada arquivo viaja pela rede LoRa, não pelo servidor.
- Arquivos mais velhos que `RETENCAO_DIAS` (padrão 30) são despinados e apagados. O tamanho máximo é `MAX_MB` (padrão 200).
- `testar.sh` confere o servidor local em 12 testes: saúde; envio sem token e com token errado (401); envio com token; download pelo multihash e pelo CID (bytes iguais); arquivo desconhecido, CID de fora e identificador inválido (404); arquivo acima do limite (413); arquivo vazio (400); arquivo fixado no IPFS.

## Anunciador (`servidor/anunciador`)

O aplicativo precisa saber **onde** está o servidor de arquivos e qual **token** usar. O anunciador publica isso, retido, em `redelora/<rede>/arquivos`:

```json
{"url": "https://34-196-221-113.sslip.io", "token": "…"}
```

- A cada `INTERVALO` (60 s), confere se o servidor responde em `/saude` antes de anunciar.
- Com endereço fixo (`URL_FIXA`, como na AWS), anuncia esse endereço. Sem ele, lê o endereço de um túnel rápido da Cloudflare (`TUNEL`), útil para rodar no notebook sem IP público.
- Ao cair, o MQTT publica o *Last Will* `{}`, e o aplicativo para de usar o endereço antigo.
- O aplicativo testa `/saude` antes de adotar o endereço anunciado.

O token vai no anúncio, então quem tem o usuário MQTT de leitura do aplicativo consegue enviar arquivos. É uma escolha consciente: os arquivos são cifrados e expiram.

## Testes

| Servidor | Teste automático | Comando |
|---|---|---|
| Receptor | testes do núcleo, das leituras e das cópias | `cd servidor/receptor && dart test` |
| Anunciador | montagem do anúncio e leitura do túnel | `cd servidor/anunciador && dart test` |
| Servidor de arquivos | 12 testes no servidor no ar | `cd servidor/ipfs && ./testar.sh` |
| Mosquitto | 7 testes de segurança | `cd servidor/mqtt && ./testar.sh` |
| Ponta a ponta | leitura simulada confirmada e gravada | `dart run tool/simular_estacao.dart …` (ver [testes_reproducao.md](testes_reproducao.md)) |
