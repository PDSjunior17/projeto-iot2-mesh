# Rede LoRa v2

Conversas e feed público num só aplicativo, mais um aplicativo do moderador. Foi feito
copiando `rede_lora/example` (conversas) e `rede_lora/feed`; **os dois originais e o firmware não foram alterados**.

## O que tem

- **Duas abas** (menu de baixo, só ícones, estilo X): Conversas (mensagens diretas e grupos) e Feed.
- **Uma identidade e uma conexão BLE** para as duas: o ID que um contato vê é o mesmo que aparece como autor no feed. Nome e servidor de arquivos são compartilhados.
- **Feed:** post de texto, foto e vídeo; legenda e mídia formam um post só; comentários com contador; curtidas com contador; botão "N novos posts" em vez de a lista pular.
- **Moderação** sem mexer no firmware (abaixo).

## Comentários e curtidas

Tocar no post ou no ícone de balão abre a tela do post: o post no alto, os comentários embaixo em ordem de envio e a caixa de escrever. "Responder" num comentário coloca a `@menção` da pessoa na caixa (como no Instagram). O número ao lado do balão é a contagem de comentários; ao lado do coração, as curtidas.

Tudo viaja no grupo público `0x00000001` como texto, no formato `nome␟número␟corpo`. Quando o corpo começa com `RS` (U+001E) é um evento:

| Corpo | O que é |
|---|---|
| `RS a texto` | legenda de uma mídia (a mídia vem logo depois, com o número da legenda + 1) |
| `RS c <post> RS texto` | comentário; `<post>` = `AUTOR(8 hex):número` |
| `RS l <post>` / `RS d <post>` | curtir / desfazer |
| `RS x <letra> RS <alvo> RS <assinatura>` | comando do moderador |

Curtida: vale o aviso mais novo de cada pessoa por post. Comentários e curtidas feitos sem nó esperam na fila, como os posts.

## Moderação

O moderador tem uma chave **Ed25519**. A chave pública está embutida no aplicativo (`lib/feed/moderacao.dart`, `chavePublicaModerador`); a privada fica só no aplicativo do moderador. Cada comando leva uma assinatura sobre `tipo | alvo | número`, e todo aparelho confere antes de aplicar. Como o grupo é público e o remetente pode ser falsificado, **só a assinatura vale**.

| Letra | Comando | Efeito |
|---|---|---|
| `p` | apagar post | some de todos os aparelhos (com mídia, comentários e curtidas); se o post chegar de novo, é ignorado |
| `c` | apagar comentário | idem |
| `b` | bloquear | tudo o que o ID bloqueado publicar, comentar ou curtir é descartado |
| `u` | liberar | desfaz o bloqueio; vale o comando de número mais novo (repetir um comando velho não desfaz) |

**Usar:** instale o aplicativo admin (abaixo); na primeira vez ele pede a chave privada (64 caracteres, arquivo `moderador_semente.hex`). No feed, segure um post (menu `…`) → "Apagar para todos" ou "Bloquear"; segure um comentário para apagá-lo; o menu lateral tem o painel "Moderação" (bloqueados, comandos emitidos, reenviar).

**Limites que importam**
- Quem estava sem rádio na hora perde o comando. O painel tem "Reenviar" para repetir todos os comandos; aparelhos novos só recebem o que os nós ainda guardam.
- O bloqueio é por **ID do aplicativo** (4 bytes do hash da chave). Quem reinstala ganha outro ID. O ID do nó não chega ao aplicativo sem mexer no firmware, então não dá para bloquear por ele.
- Quem tem a chave privada modera tudo: guarde `~/Downloads/emqx-iot2/moderador_semente.hex` fora do repositório. Para trocar de moderador: gerar outro par e recompilar com `--dart-define=MOD_PUB=<hex>`.

## Compilar

```bash
export TMPDIR=$HOME/tmp-flutter   # o /tmp pequeno enche durante os testes e o build
cd flutter/rede_lora_v2
flutter pub get
flutter test                       # 75 testes

# aplicativo normal (id br.iot2.rede_lora_v2)
flutter build apk --release --dart-define=MQTT_USUARIO=feed --dart-define=MQTT_SENHA=<senha>

# aplicativo do moderador (id br.iot2.rede_lora_v2.admin, instala ao lado do normal)
ADMIN=1 flutter build apk --release -t lib/main_admin.dart --dart-define=MQTT_USUARIO=feed --dart-define=MQTT_SENHA=<senha>
```

## Estrutura

```
lib/comum/      rede.dart (BLE, com trava para as duas telas), identidade.dart, arquivos.dart
lib/conversas/  modelo, serviço e telas das mensagens diretas e grupos
lib/feed/       modelo (formato dos eventos), serviço, moderacao.dart (assinatura), telas
lib/app.dart    as duas abas e a sincronização de nome e servidor
lib/main.dart, lib/main_admin.dart
```

Diferenças em relação aos originais: o "exigir criptografia" vale só nas conversas (não derruba o feed, que é em claro); o grupo `0x00000001` não aparece na lista de conversas; a lista do feed mostra o post mais novo primeiro e não se reordena enquanto a pessoa lê mais abaixo.
