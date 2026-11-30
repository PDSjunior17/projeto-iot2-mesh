# Receptor das estações

Serviço que recebe as leituras das estações pelo servidor MQTT dos nós de
internet e grava no Firestore. Ele age como o destinatário da rede (ID de
usuário `ID_RECEPTOR`): monta mensagens em blocos, descomprime, decifra
(nível 1, opcional) e **só confirma a entrega depois de gravar** — se o
Firestore falhar, os nós reenviam e nada se perde.

```
estação ~~LoRa~~ nó de internet ==MQTT== receptor ──▶ Firestore ──▶ site
```

## Usar

Em segundo plano, num contêiner que reinicia sozinho (precisa de Dart ou Flutter e de Docker):

```bash
cp exemplo.env .env        # preencha (o .env não vai para o git)
./iniciar.sh               # compila o executável e sobe o contêiner
docker compose logs -f     # acompanhar
docker compose down        # parar
```

O executável é compilado no computador e só ele entra na imagem (`debian:stable-slim`);
a chave de serviço do Firebase fica fora da imagem e entra no contêiner só para leitura.
O contêiner roda sem privilégios, com o sistema de arquivos somente leitura e reinicia
se o processo cair (testado matando o processo: voltou em segundos). Reiniciar o
computador também o religa, desde que o serviço do Docker esteja ativo no boot.

Sem Docker, para desenvolver:

```bash
dart pub get
dart run bin/receptor.dart
```

Cada leitura `T=23.5;U=61.0` vira `estacoes/<ID>/leituras/<msgId>` com os
`valores`, e `estacoes/<ID>` guarda a `ultima` leitura e quando a estação foi
vista. Outras mensagens vão para `estacoes/<ID>/mensagens`.

Sem placas: `dart run tool/simular_estacao.dart "T=24;U=70"` publica uma
leitura no MQTT e espera a confirmação do receptor.

## Testes

```bash
dart test        # núcleo sem rede: 6 testes
```

Na nuvem (2026-11-17), no contêiner: leitura simulada recebida, gravada e confirmada; depois de matar o processo, o contêiner voltou e voltou a confirmar.

## Cuidados

- A chave de serviço do Firebase dá acesso total ao banco: guarde fora do
  repositório e use só no `.env` do receptor.
- O ID do banco é o do console (`FIREBASE_BANCO`); o padrão do Firebase é
  `(default)`, mas o console permite outro nome, e o site precisa usar o mesmo.
