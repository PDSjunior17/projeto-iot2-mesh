# Feed público (aplicativo alternativo)

Branch `feed-publico`. Aplicativo à parte em `flutter/rede_lora/feed/`; o aplicativo de conversas (`example/`) e o firmware não foram alterados.

## Ideia

Quem instala entra sozinho no **grupo público `0x00000001`**. Tudo que se publica vai para todos, como numa linha do tempo, com foco em texto. Foto e vídeo curtos vão como anexo.

## Arquitetura

```
 Tela Feed / Novo post / Perfil
          │
   ServicoFeed ── Dados (feed.json: posts, nomes, ocultos, config)
    │    │    │    │
    │    │    │    └─ Descoberta (MQTT, mensagem retida) → endereço + token do servidor
    │    │    └────── Conectividade (connectivity_plus) → acorda a fila de download
    │    └─────────── CompressorMidia (foto → JPEG 1280 px q70; vídeo → H.264 540p, até 30 s)
    └──────────────── Rede (BLE → nó → LoRa), a mesma biblioteca `rede_lora` do app original
```

- **Post de texto:** pacote de grupo com `nome␟texto` (até 24 + 280 caracteres, comprimido pelo deflate da biblioteca). Vai só pelo rádio.
- **Foto/vídeo:** comprimido no aparelho de quem posta, cifrado e enviado ao servidor de arquivos (IPFS) pela internet; pelo rádio segue só a referência (CID + semente, 49 bytes). A legenda vai antes, em outra mensagem.
- **Quem recebe a referência** cria o post com a mídia "pendente". Uma fila baixa uma de cada vez, a mais nova primeiro, quando há internet e servidor (e Wi-Fi, se a opção "só no Wi-Fi" estiver ligada). Falhas têm nova tentativa com espera de 15 s dobrando até 30 min; a internet voltando tenta tudo na hora.
- **Descoberta do servidor:** o aplicativo assina `redelora/<rede>/arquivos` no MQTT; o `servidor/anunciador` publica ali (retido) `{"url":..., "token":...}`. O app testa `/saude` antes de adotar o endereço.

## Ordem dos posts: relógio lógico híbrido

Ordenar pela hora do celular dava erro: dois aparelhos com o relógio levemente diferente, ou duas mensagens no mesmo segundo, apareciam trocados. Agora cada post leva um **número de ordem** em milissegundos, tirado assim: `max(relógio do aparelho, maior número já visto + 1)`. Garante que:

- uma resposta sempre fica depois do post que ela responde, mesmo com o relógio do celular atrasado;
- dois posts do mesmo aparelho nunca empatam;
- todos os aparelhos chegam à mesma ordem, inclusive um aparelho novo que sincroniza o histórico de uma vez (cada post aparece na hora em que foi enviado, não na da chegada).

Formato do texto: `nome␟número␟texto` (número em base 36, 8 caracteres). Foto e vídeo levam o número no nome do arquivo (`lq3xk9ab.jpg`). Um número mais de 2 minutos adiantado em relação ao relógio local é tratado como "agora", para um relógio errado não puxar o de todos para o futuro. Os formatos antigos (segundos, ou sem número) ainda são lidos.

## Foto de perfil

A foto (reduzida para 256 px) segue o caminho das outras mídias: sobe cifrada ao servidor e pelo grupo vai só o aviso, um aviso de arquivo com nome `a<número>.jpg`. O aplicativo não mostra esse aviso como post; guarda como a foto do autor e baixa quando há internet (antes das mídias dos posts). Como os nós guardam as mensagens por tempo limitado, quem tem foto repete o aviso a cada 6 horas. Um aviso mais novo substitui o antigo; repetição do mesmo arquivo não baixa de novo.

## Interface

Estilo Twitter/X: tema claro e escuro (acompanha o do celular), azul de destaque, foto de perfil redonda, nome + `@usuario_1234` + tempo relativo ("agora", "5 min", "3 h", "19 nov"), `@menções` em azul, mídia com cantos arredondados, botão de responder (abre o compositor já com a menção), compositor em tela cheia com contador circular, menu lateral, perfil com foto e perfil de outros autores (com os posts deles e opção de ocultar). Puxar a lista para baixo procura o nó de novo e tenta o que estava pendente.

## Limites (em `lib/externos.dart`, classe `LimitesMidia`)

| | |
|---|---|
| Foto | lado maior 1280 px, JPEG qualidade 70 |
| Vídeo | até 30 s, 540p, 24 fps |
| Depois de comprimir | no máximo 12 MB |
| Posts guardados | 400 (os mais antigos saem com a mídia) |

## Limitações conhecidas

- Grupo sem ACK: quem estiver fora de alcance na hora não recebe o post, e não há sincronização de histórico (exigiria mudar o protocolo/firmware).
- O remetente de uma mensagem em claro pode ser falsificado; o grupo é público e não há assinatura.
- O token de envio ao servidor vai no anúncio MQTT: quem tiver o usuário MQTT de leitura consegue enviar arquivos.
- Enviar foto/vídeo exige internet na hora de publicar.

## Colocar para funcionar

1. No EMQX, crie o usuário de leitura do aplicativo (ex.: `feed`) com permissão de **assinar** `redelora/campus/arquivos`.
2. Em `servidor/anunciador`: `cp exemplo.env .env`, preencha (usuário com permissão de **publicar** no mesmo tópico; pode ser o do receptor; `TOKEN` igual ao de `servidor/ipfs/.env`) e rode `./iniciar.sh`.
3. Compile o aplicativo com o usuário já embutido (os usuários não digitam nada):
   `flutter build apk --release --dart-define=MQTT_USUARIO=feed --dart-define=MQTT_SENHA=...`
   Sem isso, preencha usuário e senha na tela de perfil.

## Agentes simulados (`servidor/agentes/`)

Seis usuários simulados (Marina, Seu Jorge, Profa. Helena, Caio, Dani, Rafa) para testar a usabilidade sem precisar de gente. Eles se conectam ao MQTT como um nó de internet falso (ID `A6E0FF01`), leem o grupo do feed e publicam no mesmo grupo (IDs `A6E00001` a `A6E00006`). As falas vêm do Claude (`claude -p`, modelo haiku), uma chamada por vez.

- Respondem a pessoas reais em poucos segundos (às vezes duas respondem), conversam entre si por alguns turnos e puxam assunto novo quando o feed fica parado (cerca de 1 por minuto, ajustável com `INTERVALO`).
- De vez em quando anexam uma das 8 fotos ou 2 vídeos de teste (`ferramentas/gerar_midias.py`), enviados ao servidor de arquivos como o aplicativo faz. Fotos enviadas por pessoas são baixadas e os agentes olham a imagem.
- `./iniciar.sh` liga em segundo plano, `./parar.sh` desliga, log em `estado/agentes.log`. Precisa do `.env` (modelo em `exemplo.env`) e do `claude` logado.
- Os posts entram nos nós de internet e são retransmitidos no rádio LoRa local: com os agentes ligados o rádio do laboratório recebe tráfego contínuo. Cada chamada ao Claude gasta da sua cota.
