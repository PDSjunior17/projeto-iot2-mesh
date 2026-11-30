# Arquivos grandes (IPFS)

Pela rede LoRa uma mensagem vai até 30 855 bytes, e devagar. Fotos, áudios e
documentos seguem outro caminho: **o arquivo vai pela internet para um
servidor IPFS e só um aviso de ~60 bytes viaja pelo LoRa** (pacote IDI 3).
Quem recebe o aviso baixa o arquivo quando tiver internet.

```
remetente                      servidor IPFS                    destinatário
   │ cifra o arquivo                 │                               │
   │── POST /arquivos (cifrado) ────▶│ pin                           │
   │◀── multihash ───────────────────│                               │
   │── IDI 3: referência ══ rede LoRa (cifrada, nível 1) ═══════════▶│
   │                                 │◀── GET /arquivos/<multihash> ─│
   │                                 │── bytes cifrados ────────────▶│ decifra
```

## Referência (conteúdo do IDI 3)

```
versão(1) = 1 | multihash(34) | semente(16) | nome(0..15 bytes UTF-8)
```
- `multihash` = `0x12 0x20` + SHA-256: é o CID v0 do IPFS em binário (o
  `Qm...` é o mesmo valor em base58).
- `semente`: sorteada por arquivo. Chave do arquivo =
  `BLAKE2b-256("RedeLoRa-arquivo" ‖ semente)`; cifra XChaCha20-Poly1305 com
  nonce 0 (cada arquivo tem a sua chave). No servidor fica `cifrado ‖ mac(16)`.
- 51 a 66 bytes: **cabe num único pacote mesmo com os 48 bytes da
  criptografia nível 1**, por isso o nome é limitado a 15 bytes.

A referência é tratada como qualquer mensagem: guardada nos nós, entregue ao
conectar, confirmada com ACK. Se o remetente tem a chave do destinatário (ou
do grupo privado), ela vai cifrada; senão vai em claro, e aí **quem captar o
aviso consegue baixar e abrir o arquivo** — é o nível 0.

## Quem vê o quê

| Quem | Vê |
|---|---|
| Servidor IPFS e quem o invadir | bytes cifrados, tamanho e horário; não a chave |
| Rede IPFS pública (se a porta 4001 for aberta) | os mesmos bytes cifrados |
| Nós LoRa e nó de internet | a referência cifrada (nível 1) ou em claro (nível 0) |
| Destinatário | tudo |

O `mac` garante que o arquivo baixado é exatamente o que foi enviado: um
servidor que troque os bytes é detectado na decifragem.

## Servidor (`servidor/ipfs/`)

Um nó IPFS (**kubo**) e uma API mínima na frente, os dois em Docker; só a
API (porta 8090) fica exposta.

```bash
cd servidor/ipfs
cp exemplo.env .env        # troque o TOKEN
docker compose up -d --build
./testar.sh
```

| Rota | Função |
|---|---|
| `POST /arquivos` | corpo = bytes; `Authorization: Bearer <TOKEN>`; fixa (pin) no IPFS e responde `{"cid", "mh", "tamanho"}` |
| `GET /arquivos/<mh ou cid>` | devolve os bytes; sem token |
| `GET /saude` | `{"ok": true}` |

- **Envio só com token**; download livre, mas só de arquivos enviados por
  esta API (não vira um gateway aberto do IPFS).
- Limite por arquivo: `MAX_MB` (padrão 200). Vale para o arquivo original; o servidor aceita 16 bytes
  a mais, a etiqueta da cifra. O servidor grava o envio em disco e o repassa ao IPFS em blocos de
  1 MiB, sem carregar o arquivo inteiro na memória.
- Medido em 2026-11-18 (notebook, túnel Cloudflare): 200 MB sobem em ~48 s e descem em ~34 s com
  `curl`; o teste completo com cifra no Dart (`tool/teste_ipfs.dart <url> <token> 200`) levou
  ~10 min, quase todo na cifra em Dart puro. Num celular o tempo e a memória serão maiores:
  teste antes de contar com arquivos grandes.
- **Retenção**: arquivos com mais de `RETENCAO_DIAS` (padrão 30) são
  despinados e coletados; 0 guarda para sempre.
- Na internet, ponha a API atrás de HTTPS (um proxy como Caddy ou nginx): o
  token viaja no cabeçalho.
- Numa máquina na nuvem: qualquer uma com Docker serve (2 GB de RAM, disco
  conforme o volume de arquivos); libere só a porta do proxy HTTPS. **Não foi
  implantado numa máquina na nuvem.**
- **Endereço público sem servidor próprio (usado em 2026-11-16):** um túnel
  rápido da Cloudflare publica a API local com HTTPS, sem abrir porta no
  roteador:
  ```bash
  docker run -d --name tunel-rede-lora --network host cloudflare/cloudflared:latest \
    tunnel --no-autoupdate --url http://localhost:8090
  docker logs tunel-rede-lora 2>&1 | grep trycloudflare.com    # mostra o endereço
  ```
  O endereço `https://<nome>.trycloudflare.com` **muda a cada vez que o túnel
  é criado** e só existe com o computador ligado: serve para demonstração.
  Ele também responde em `http://`; use sempre `https://`, senão o token
  viaja sem cifra.

## Bibliotecas

Dart:
```dart
final servidor = ServidorArquivos('http://192.168.0.10:8090', token: 'meu-token');
final ref = await servidor.enviar('foto.jpg', bytes);     // cifra e envia
await cliente.enviarArquivo(idDestino, ref);              // aviso pelo LoRa

cliente.mensagens.listen((m) async {
  final ref = m.arquivo;                                   // null se não for arquivo
  if (ref != null) final bytes = await servidor.baixar(ref);
});
```

C++ (ESP32 com Wi-Fi conectado):
```cpp
redelora::ReferenciaArquivo ref;
if (redelora::enviarArquivoHttp("http://192.168.0.10:8090", "meu-token", "leitura.csv", dados, tam, ref))
  rede.enviarArquivo(idDestino, ref);

// ao receber: if (m.ipfs) { ReferenciaArquivo::ler(...); baixarArquivoHttp(servidor, ref, conteudo); }
```
No ESP32 o arquivo inteiro fica na RAM (cifrado e em claro): serve para
arquivos de dezenas de kB. Sem Wi-Fi, o ESP32 ainda pode **receber e
repassar** a referência.

## Testes

- Vetores comuns (`test_vectors/cripto.json`, seção `arquivos`): C++ e Dart
  cifram para os mesmos bytes e montam a mesma referência; arquivo alterado,
  semente errada e referência malformada são recusados.
- Simulador (`test_aviso_de_arquivo_ipfs`): referência cifrada num único
  pacote, entrega, ACK e abertura do arquivo; nível 0 para quem não tem chave.
- Servidor (`servidor/ipfs/testar.sh`), 2026-11-14, kubo 0.32.1: 12 de 12
  (token, limites, pin, download por multihash e por CID, CID de fora recusado).
- Ponta a ponta com o servidor real (`flutter/rede_lora/tool/teste_ipfs.dart`):
  5 de 5 — 200 kB enviados cifrados, baixados sem token e conferidos.
- Pelo endereço público do túnel, 2026-11-16: `teste_ipfs.dart` 5 de 5 e
  envio sem token recusado (401), a partir do notebook que hospeda o servidor.
- **Não testado:** envio/download HTTP no ESP32 (compila; precisa de Wi-Fi) e
  acesso ao túnel a partir de outro aparelho.
