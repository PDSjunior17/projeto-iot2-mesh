# Aplicativo de mensagens

Aplicativo Flutter (Android e Linux) em `flutter/rede_lora/example`. É um
mensageiro comum por fora; por baixo, as mensagens saem por Bluetooth para o
nó mais próximo e seguem por rádio LoRa, de nó em nó.

> **Aplicativo final:** `flutter/rede_lora_v2` (APK `App_Mensagens_Rede_LoRa.apk`,
> na release do GitHub) junta estas conversas e o [feed público](feed_publico.md)
> num só aplicativo, com duas abas e uma identidade. As telas e os recursos de
> conversa descritos aqui são os mesmos; o que é só do v2 (feed, comentários,
> curtidas e moderação) está em `flutter/rede_lora_v2/README.md`.

| Conversas | Conversa | Sem nó (tema escuro) |
|---|---|---|
| ![](imagens/app_conversas.png) | ![](imagens/app_conversa.png) | ![](imagens/app_conversa_escuro.png) |

| Grupo | Perfil e QR | Novo contato |
|---|---|---|
| ![](imagens/app_grupo.png) | ![](imagens/app_perfil.png) | ![](imagens/app_novo_contato.png) |

## O que faz

| Recurso | Como funciona |
|---|---|
| Lista de conversas | última mensagem, hora, não lidas, cadeado nas conversas cifradas |
| Balões com estado | 🕓 na fila (sem nó) → enviada ao nó → **✓** o nó vai transmitir → **✓✓** o destinatário recebeu |
| Conexão automática | procura um nó a cada 12 s, prefere o último usado, reconecta sozinho; a faixa no topo mostra o estado |
| Fila sem nó | dá para escrever sem nó por perto; as mensagens saem quando um nó aparecer |
| Identidade | no primeiro uso o aplicativo gera o par de chaves; o ID vem da chave |
| Contatos | pelo **código de contato** (colar ou ler o QR no Android) → conversa cifrada; ou só pelo **ID** (ex.: um ESP32) → em claro |
| Meu QR | perfil mostra o QR e o código `RL1:...` para copiar |
| Código recebido por mensagem | vira um balão com o botão "salvar chave e cifrar a conversa" |
| Grupos | privado (nome + senha, cifrado) ou público (só o ID); no grupo aparece o nome de quem escreveu |
| Arquivos | anexar envia o arquivo cifrado ao [servidor IPFS](arquivos_ipfs.md) e o aviso pela rede; quem recebe toca para baixar e o arquivo abre no próprio aplicativo (foto com zoom, vídeo com reprodução); o botão de baixar copia para a pasta `Download/Rede Lora` |
| Só cifradas | opção que recusa enviar e receber em claro |
| Guardado no aparelho | contatos, grupos, mensagens e a chave ficam num arquivo JSON do aplicativo |
| Temas | claro e escuro, conforme o sistema |

## O que um mensageiro comum tem e aqui não existe (e por quê)

- **"Online", "digitando…", "visto por último"**: custariam transmissões de
  rádio só para status. A rede é lenta e compartilhada.
- **Confirmação de leitura**: o ✓✓ significa *entregue ao aparelho*, não *lido*.
- **✓✓ em grupos**: mensagem de grupo não tem ACK (vários destinatários); fica em ✓.
- **Áudio, vídeo e chamadas**: não cabem no LoRa. Arquivos vão pela internet (IPFS).
- **Histórico em outro aparelho / backup na nuvem**: não há servidor. Trocar
  de aparelho = identidade nova (ou copiar o arquivo de dados).
- **Entrega na hora**: uma mensagem leva de segundos a minutos, e pode
  esperar até 72 h guardada nos nós se o destinatário estiver fora do alcance.
- **Notificações com o aplicativo fechado**: só recebe enquanto está aberto e
  ligado a um nó; ao abrir, o nó entrega o que estava guardado.

## Instalar e rodar

Android (APK já compilado, assinado com a chave de depuração):
```
flutter/rede_lora/example/build/app/outputs/flutter-apk/app-release.apk
```
Copie para o celular e instale (é preciso permitir "instalar apps
desconhecidos"), ou com o celular no USB: `adb install -r <caminho do apk>`.
Para gerar de novo: `cd flutter/rede_lora/example && flutter build apk --release`.
Na primeira vez o aplicativo pede a permissão de "dispositivos próximos"
(Bluetooth) e, ao ler um QR, a de câmera.

Linux:
```bash
cd flutter/rede_lora/example
flutter run -d linux                                  # ou: flutter build linux
REDE_LORA_DADOS=/tmp/perfil2 flutter run -d linux     # um segundo perfil no mesmo computador
```

## Primeiro uso, passo a passo

1. Abra o aplicativo perto de um nó ligado: a faixa fica verde, "Ligado ao nó RL-XXXX".
2. Perfil (ícone no canto): escreva seu nome; ali estão seu QR e seu código.
3. Botão de nova conversa → **Novo contato** → cole o código da outra pessoa
   (ou leia o QR dela). Ela faz o mesmo com o seu.
4. Escreva. O ✓ aparece quando o nó aceita; o ✓✓ quando o aparelho dela recebe.
5. Para falar com um ESP32 de exemplo (`estacao_sensor`, ID `E5`): novo
   contato → "só o ID" → `E5`; depois mande `status` ou `led on`. Para a
   estação aceitar seus comandos, o ID dela para a central (`C0` no exemplo)
   tem que ser o seu: o seu ID aparece no perfil — coloque-o em `ID_CENTRAL`.

## Como é feito

| Arquivo (`example/lib/`) | Papel |
|---|---|
| `modelo.dart` | contatos, grupos, mensagens, gravação em JSON |
| `rede.dart` | interface `Rede`; `RedeBle` usa a biblioteca `rede_lora` (BLE) |
| `servico.dart` | conexão automática, fila de saída, estados, recebimento, arquivos |
| `arquivos.dart`, `telas/arquivo.dart` | tipo do arquivo (pelo nome ou pelo conteúdo), nome curto para a rede, visualizador e cópia para `Download/Rede Lora` |
| `tema.dart`, `telas/` | aparência e telas (início, conversa, novo contato/grupo, perfil) |
| `teste_ble.dart`, `teste_app.dart` | testes com BLE real (abaixo) |

A lógica fica em `Servico`, que só conhece a interface `Rede`: nos testes
entra uma rede falsa e tudo roda sem Bluetooth.

## Testes

```bash
cd flutter/rede_lora/example
flutter test                                   # 19 testes, sem hardware
flutter test test/imagens_test.dart --update-goldens   # regenera as imagens desta página
flutter run -d linux -t lib/teste_app.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514
```

- **Sem hardware** (`test/app_test.dart`): identidade criada e mantida; fila
  → enviada → ✓ → ✓✓; erro "sem espaço" e reenvio; queda de conexão no meio;
  repetidas e não lidas; grupos; contato por código e por ID; grupo privado e
  limite de 8; tudo guardado e recarregado; arquivo de dados estragado;
  exigir criptografia; e as telas (início, conversa, ilegível, código de
  contato recebido, perfil).
- **Com BLE real**, 2026-11-14, notebook + 2 nós (`teste_app.dart`): 18 de 18
  — dois perfis, um em cada nó: conexão automática ao nó preferido, mensagem
  curta e longa cifradas, destinatária desligada por 40 s, ilegível sem a
  chave, ✓✓ pelo LoRa, resposta cifrada, grupo privado, fila sem nó e
  reconexão sozinha.
- Esse teste achou dois defeitos, corrigidos: a biblioteca informava
  "conectado" antes de terminar o registro no nó, e o aplicativo marcava como
  erro a mensagem enviada nesse intervalo.

- **Android**, 2026-11-16: instalado num celular e num tablet, com os dois
  nós; conversa entre os dois aparelhos e envio e recebimento de um arquivo
  pelo servidor publicado por túnel. Foi uso manual, sem roteiro automatizado.
- Depois desse uso o recebimento de arquivos mudou (visualizador no
  aplicativo e cópia para `Download/Rede Lora`). **Essa versão ainda não foi
  testada num aparelho**; `test/arquivos_test.dart` cobre só as regras de nome
  e de tipo.

O nome do arquivo viaja pela rede em até 15 bytes. O aplicativo corta o meio
do nome e mantém a extensão (`IMG_20261116_203015.jpg` vira
`IMG_2026111.jpg`); se o nome chegar sem extensão (remetente antigo ou
ESP32), o tipo é descoberto pelos primeiros bytes do conteúdo.

## Limitações conhecidas

- A chave privada fica no arquivo de dados do aplicativo, sem senha.
- O `flutter_blue_plus` exige licença para uso comercial.
- No Linux a busca de nós depende do BlueZ e às vezes demora alguns ciclos.
