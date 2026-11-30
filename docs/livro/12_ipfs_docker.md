# Arquivos grandes: IPFS, Docker e túnel

Pela rede LoRa uma mensagem vai até 30 855 bytes, e devagar. Fotos, áudios e documentos seguem outro caminho: **o arquivo vai pela internet para um servidor e só um aviso de ~60 bytes viaja pelo LoRa** (pacote IDI 3). Quem recebe o aviso baixa o arquivo quando tiver internet.

{{fig:ipfs|O arquivo cifrado vai ao servidor; pelo LoRa viaja só a referência}}

## IPFS: endereçar pelo conteúdo

O **IPFS** (*InterPlanetary File System*) é um sistema de arquivos distribuído em que cada arquivo é identificado pelo **hash do seu conteúdo**, e não por um lugar. O identificador se chama **CID** (*Content Identifier*).

- O mesmo conteúdo sempre gera o mesmo CID; mudar um byte muda o CID.
- Por isso o identificador também funciona como **verificação de integridade**: quem baixa confere que recebeu exatamente aquele conteúdo.
- O **multihash** é o hash com um prefixo que diz qual algoritmo e que tamanho. Aqui: `0x12 0x20` (SHA-256, 32 bytes) mais os 32 bytes do hash: **34 bytes**. O **CID v0** é esse multihash escrito em **base58** (`Qm...`).
- **Pin** (fixar) diz ao nó IPFS para não apagar um arquivo na limpeza (*garbage collection*).

O **kubo** é o programa oficial que implementa um nó IPFS. Neste projeto ele **não** está ligado à rede IPFS pública (a porta 4001 fica fechada): funciona como um **depósito local endereçado por hash**, escondido atrás de uma API.

## A referência de arquivo (IDI 3)

```
versão(1) = 1 | multihash(34) | semente(16) | nome(0..15 bytes UTF-8)
```

Dá 51 a 66 bytes: **cabe num único pacote mesmo com os 48 bytes da criptografia nível 1**; por isso o nome é limitado a 15 bytes.

- A **semente** é sorteada por arquivo. A chave do arquivo é `BLAKE2b-256("RedeLoRa-arquivo" ‖ semente)`.
- O arquivo é cifrado com **XChaCha20-Poly1305**, nonce 0 (cada arquivo tem a sua chave). No servidor fica `cifrado ‖ mac(16)`.
- A referência é tratada como qualquer mensagem: guardada nos nós, entregue ao conectar, confirmada com ACK. Se o remetente tem a chave do destinatário, ela vai cifrada; senão vai em claro, e aí **quem captar o aviso consegue baixar e abrir o arquivo** (nível 0).

### Quem vê o quê

| Quem | Vê |
|---|---|
| Servidor de arquivos e quem o invadir | bytes cifrados, tamanho e horário; **não a chave** |
| Nós LoRa e nó de internet | a referência cifrada (nível 1) ou em claro (nível 0) |
| Destinatário | tudo |

O **MAC** garante que o arquivo baixado é exatamente o que foi enviado: um servidor que troque os bytes é detectado na decifragem.

## A API de arquivos (`servidor/ipfs/api`)

Um programa em Python (só biblioteca padrão) na frente do kubo:

| Rota | Função |
|---|---|
| `POST /arquivos` | corpo = bytes cifrados; cabeçalho `Authorization: Bearer <TOKEN>`; fixa no IPFS e responde `{"cid", "mh", "tamanho"}` |
| `GET /arquivos/<multihash ou cid>` | devolve os bytes; **sem token** |
| `GET /saude` | `{"ok": true}` |

Regras:

- **Envio só com token** (comparação em tempo constante); download livre, mas **só de arquivos enviados por esta API**: o servidor não vira um gateway aberto do IPFS (um índice guarda o que entrou).
- Limite por arquivo: `MAX_MB` (padrão 200 MB; o servidor grava em disco e repassa ao IPFS em blocos, sem carregar tudo na memória). Códigos: 401 token, 411 falta tamanho, 400 vazio, 413 grande demais, 404 desconhecido.
- **Retenção:** uma tarefa de hora em hora desafixa e apaga arquivos com mais de `RETENCAO_DIAS` (padrão 30; 0 guarda para sempre).
- O token **não é segredo de usuário final**: quem tiver o aplicativo com o token embutido pode enviar arquivos. O risco é encher o disco; os limites de tamanho e a retenção seguram o estrago.

## Docker

O **Docker** executa programas em **contêineres**: ambientes isolados que levam consigo as dependências do programa.

| Conceito | Significado |
|---|---|
| **Imagem** | o "molde" de um contêiner (sistema de arquivos + programa), vem de um registro como o Docker Hub |
| **Contêiner** | uma imagem em execução |
| **Volume** | pasta do computador montada dentro do contêiner, para guardar dados fora dele (`./dados`, `./indice`) |
| **Porta publicada** | `8090:8090` liga a porta 8090 do computador à do contêiner |
| **Docker Compose** | descreve vários contêineres num arquivo `docker-compose.yml` e os sobe com `docker compose up -d` |
| **Política de reinício** | `restart: unless-stopped` reinicia o contêiner se ele cair |

O servidor de arquivos sobe assim:

```bash
cd servidor/ipfs
cp exemplo.env .env          # troque o TOKEN (ex.: openssl rand -hex 24)
docker compose up -d --build
./testar.sh                  # 12 de 12
```

O `docker-compose.yml` tem dois serviços: `ipfs` (a imagem `ipfs/kubo:v0.32.1`, perfil `server`) e `api` (construída da pasta `api/`). **Só a porta 8090 (API) fica exposta**; o kubo só é acessível pela API.

## HTTPS por túnel

A API fala **HTTP puro**, e o token viaja no cabeçalho. Fora da rede local isso é inaceitável: é preciso **HTTPS**. Em vez de abrir portas no roteador e arranjar um domínio, o projeto usa um **túnel rápido da Cloudflare**:

```bash
docker run -d --name tunel-rede-lora --network host cloudflare/cloudflared:latest \
  tunnel --no-autoupdate --url http://localhost:8090
docker logs tunel-rede-lora 2>&1 | grep trycloudflare.com      # o endereço
```

O `cloudflared` abre uma conexão **de saída** do notebook para a Cloudflare, que publica um endereço `https://<nome>.trycloudflare.com` e repassa por essa conexão tudo o que chega nele. Por isso não precisa de porta aberta nem de IP fixo.

!!! aviso "Aviso: limites do túnel rápido"
    O endereço é **sorteado a cada vez** que o túnel é criado, e só existe com o computador ligado. Serve para demonstração; um uso contínuo exigiria um túnel nomeado (conta e domínio) ou uma máquina com endereço fixo. O endereço também responde em `http://`; use sempre `https://`, senão o token viaja sem cifra.

## No aplicativo e nas bibliotecas

No aplicativo, em **Perfil**, informe o endereço (`https://...`) e o token. Quem só recebe precisa apenas do endereço. Em código Dart:

```dart
final servidor = ServidorArquivos('https://exemplo.trycloudflare.com', token: 'meu-token');
final ref = await servidor.enviar('foto.jpg', bytes);      // cifra e envia
await cliente.enviarArquivo(idDestino, ref);               // aviso pelo LoRa
// ao receber:  final ref = m.arquivo;  final bytes = await servidor.baixar(ref);
```

O ESP32 também pode enviar e baixar (`enviarArquivoHttp`, `baixarArquivoHttp` em `arquivo_http.*`), mas essa parte **ainda não foi testada numa placa**; o arquivo inteiro fica na RAM (cifrado e em claro), então serve para dezenas de kB.

!!! exercicio "Exercício 12.1"
    Por que o aviso de arquivo tem no máximo 66 bytes? De onde vem esse limite e o que ele determina no nome do arquivo?

!!! exercicio "Exercício 12.2"
    O servidor de arquivos é invadido. O que o invasor consegue ler dos arquivos guardados? E o que ele consegue fazer com o token?

!!! exercicio "Exercício 12.3"
    Explique a diferença entre uma imagem e um contêiner Docker, e para que serve um volume no servidor de arquivos.

!!! exercicio "Exercício 12.4"
    O túnel da Cloudflare mudou de endereço. Quais peças do projeto precisam ser atualizadas?
