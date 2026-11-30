# O aplicativo

O aplicativo é um único programa **Flutter** (Android e Linux), a versão 2, que reúne o antigo app de mensagens e o antigo app de feed. Está em `flutter/rede_lora_v2/`. Os dois aplicativos anteriores e o firmware não foram alterados.

## Estrutura do código

{{fig:app|Camadas do aplicativo}}

| Pasta | Conteúdo |
|---|---|
| `lib/comum/` | o que as duas telas dividem: `rede.dart` (conexão BLE), `identidade.dart` (par de chaves), `arquivos.dart` (cliente do servidor de arquivos, tipos e salvar em Download) |
| `lib/conversas/` | modelo, serviço e telas das mensagens individuais e dos grupos |
| `lib/feed/` | modelo (formato dos eventos), serviço, `moderacao.dart` (assinatura) e telas |
| `lib/app.dart` | monta os serviços e as duas abas |
| `lib/main.dart`, `lib/main_admin.dart` | entradas do app normal e do app do moderador |

A biblioteca `rede_lora` (`flutter/rede_lora/lib/`) contém o que é comum a qualquer aplicação: o protocolo (`protocolo.dart`), a fragmentação, a compressão, a criptografia e o cliente BLE (`cliente_ble.dart`). O firmware em C++ e essa biblioteca em Dart são testados com os **mesmos vetores de teste** e precisam produzir exatamente os mesmos bytes.

## Uma identidade e uma conexão

As duas telas usam **um só par de chaves** (`identidade.json`) e **uma só conexão Bluetooth**. Assim, o ID que um contato vê nas conversas é o mesmo que aparece como autor no feed.

A classe `RedeBle` encapsula o cliente BLE. Como dois serviços (conversas e feed) tentam conectar a cada 12 s, a conexão tem uma **trava**: se uma busca já está em andamento, a segunda espera pelo mesmo resultado. O app procura nós com nome `RL-XXXX`, prefere o último usado e, se ele não estiver ao alcance, escolhe o de melhor sinal. Se o nó some, volta a procurar sozinho.

A cada nova conexão, o app **registra** no nó: seu ID e a lista de grupos. A partir daí, o nó entrega as mensagens guardadas.

## Dados no aparelho

Tudo é guardado em arquivos JSON na pasta de dados do app, gravados de forma segura (grava num arquivo temporário e troca, para que fechar o app no meio não estrague nada):

| Arquivo | Guarda |
|---|---|
| `identidade.json` | chave privada |
| `rede_lora.json` | contatos, grupos, mensagens das conversas |
| `feed.json` | posts, comentários, curtidas, nomes, avatares, moderação |
| `midias/`, `arquivos/` | fotos, vídeos e arquivos baixados ou enviados |

O feed guarda no máximo 400 posts; ao passar disso, os mais antigos saem junto com a mídia, os comentários e as curtidas.

## Aba Conversas

- **Lista de conversas**, com última mensagem, hora e contador de não lidas.
- **Contatos:** adicionados lendo o QR code do outro ou colando o código `RL1:...`. Também dá para adicionar só pelo ID (por exemplo, um ESP32 sem criptografia): as mensagens vão em claro.
- **Grupos:** públicos (só o ID) ou privados (nome e senha).
- **Estado de cada mensagem enviada:** *fila* (sem nó) → *enviada* (entregue ao nó) → *aceita* (✓, o nó vai transmitir) → *entregue* (✓✓, o destinatário confirmou) ou *erro*. Uma mensagem em erro pode ser reenviada.
- **Arquivos:** o app cifra, envia ao servidor e manda o aviso pelo rádio. No recebimento, baixa, decifra, mostra foto ou vídeo na conversa e salva em `Download/Rede Lora`.
- A opção "só aceitar mensagens cifradas" vale apenas nas conversas e não afeta o feed.

## Aba Feed

**Publicar.** O texto vai direto ao grupo público (até 280 caracteres, nome de até 24). Uma foto é reduzida (lado maior 1280 px, JPEG qualidade 70); um vídeo é recomprimido (H.264, 540p, até 30 s); o resultado não passa de 12 MB. A mídia sobe cifrada ao servidor, e pelo rádio segue só a referência.

**Um post só.** A legenda e a mídia viajam em duas mensagens, mas viram **um único cartão** na tela. A legenda é marcada e leva o número de ordem da mídia menos 1; o receptor junta as duas, em qualquer ordem de chegada.

**Ordem dos posts.** Ordenar pela hora do celular dá erros: dois aparelhos com o relógio um pouco diferente trocam a ordem, e duas mensagens no mesmo segundo empatam. O app usa um **relógio lógico híbrido**: cada post leva um número em milissegundos, calculado como `max(relógio do aparelho, maior número já visto + 1)`. Assim, uma resposta fica sempre depois do post que ela responde, e todos os aparelhos chegam à mesma ordem. Um número mais de 2 minutos adiantado é tratado como "agora", para que um relógio errado não puxe o de todos para o futuro.

**Lista estável.** Os mais recentes ficam em cima. Se a pessoa está lendo mais abaixo e chegam posts novos, a lista **não se mexe**: aparece o botão "N novos posts", como no X.

**Comentários.** Tocar no post ou no balão abre a tela do post: o post no alto, os comentários embaixo em ordem de envio, e a caixa de escrever. "Responder" num comentário coloca a `@menção` da pessoa na caixa. O número ao lado do balão é a contagem de comentários.

**Curtidas.** Um coração com contador. O aviso mais novo de cada pessoa, por post, é o que vale. Curtidas e comentários feitos sem nó esperam na fila e saem quando houver conexão.

**Mídia sem internet.** O post aparece com um espaço reservado, e a fila baixa a mídia assim que houver internet e servidor, com a opção de baixar só no Wi-Fi.

**Foto de perfil.** Reduzida a 256 px, sobe ao servidor, e pelo grupo segue um aviso especial. Como os nós guardam mensagens por tempo limitado, quem tem foto repete o aviso a cada 6 horas.

**Perfil de outros autores.** Mostra os posts da pessoa e permite ocultá-la (só neste aparelho).

## Moderação

O grupo é público e o remetente pode ser falsificado, então a moderação **não confia em quem manda**, e sim em uma **assinatura digital**.

- O moderador tem uma chave **Ed25519**. A chave pública está embutida em todos os aplicativos; a privada só existe no app administrativo.
- Cada comando carrega o tipo, o alvo e o número de ordem, assinados. Todo aparelho confere a assinatura antes de aplicar. Um comando falsificado é ignorado.
- Comandos: **apagar post**, **apagar comentário**, **bloquear usuário** e **liberar usuário**. Apagar remove o post, a mídia, os comentários e as curtidas, e se o post chegar de novo, é ignorado. Bloquear faz o aparelho descartar tudo o que o ID bloqueado publicar, comentar ou curtir. Entre dois comandos sobre o mesmo usuário vale o de número mais novo; repetir um comando velho não desfaz o mais recente.
- **App administrativo:** instalado ao lado do app normal (`br.iot2.rede_lora_v2.admin`). Na primeira abertura, o moderador escolhe, pelo explorador de arquivos, o arquivo com a chave privada. No feed, o menu de cada post oferece "Apagar para todos" e "Bloquear"; segurar um comentário o apaga. Um painel mostra bloqueados, comandos emitidos e o botão **Reenviar**.

**Limites.** Quem estava sem rádio na hora perde o comando; o "Reenviar" repete todos. O bloqueio é por **ID do app**: quem reinstala ganha outro ID. O firmware não participa, então o ID do nó não está disponível para bloquear.

## Servidor de arquivos: descoberta automática

O usuário não digita endereço nenhum. O servidor de arquivos roda no computador do projeto, atrás de um **túnel rápido da Cloudflare**, cujo endereço (`https://xxxx.trycloudflare.com`) muda a cada vez que o túnel é recriado. O **anunciador** resolve isso:

1. Lê o endereço atual no túnel (`localhost:20241/quicktunnel`).
2. Confere que o servidor responde em `/saude`.
3. Publica no MQTT, com a marca **retain**, no tópico `redelora/<rede>/arquivos`, o JSON `{"url", "token"}`.

O app assina esse tópico. Ao receber o anúncio, testa `/saude` e só então adota o endereço. Como a mensagem é retida, quem abre o app depois a recebe na hora. As conversas usam o mesmo servidor que o feed descobre.

## Telas e navegação

Um menu de baixo com dois ícones (conversas e feed). O feed tem um menu lateral com perfil e configurações; o botão flutuante abre o compositor em tela cheia, com contador circular de caracteres. O tema segue o do celular (claro ou escuro), com o azul do X como cor de destaque.
