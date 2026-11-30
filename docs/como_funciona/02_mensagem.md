# O caminho de uma mensagem

Este capítulo segue uma mensagem do aparelho de quem envia até o aparelho de quem recebe, nas diversas situações que podem acontecer. Todas as situações usam o mesmo formato de pacote, descrito na seção 2.1.

## Preparando a mensagem no celular

Quando alguém toca em "enviar", o aplicativo executa três passos, sempre nesta ordem:

1. **Comprimir.** O texto passa pelo *deflate* (o mesmo algoritmo do ZIP). Se o resultado não ficar menor, a mensagem segue sem compressão.
2. **Cifrar** (se houver a chave do destinatário). Só o destinatário consegue ler. Se o remetente não tem a chave, a mensagem sai em claro: é o que acontece nos grupos públicos e no feed.
3. **Dividir em blocos.** Um pacote de rádio carrega no máximo 114 bytes de conteúdo. Mensagens maiores viram um **cabeçalho** e vários **blocos** de 121 bytes, até um máximo de 30 855 bytes.

No fim, o aplicativo envia os pacotes ao nó por Bluetooth, um por vez, esperando a resposta de cada escrita (controle de fluxo).

## Os tipos de pacote

Todo pacote começa com um **byte de controle** (3 bits para o tipo, mais bits para "cifrado", "grupo" e "comprimido"), seguido de um **TTL** (quantos saltos ainda pode dar) e do **identificador da mensagem** (4 bytes).

| Tipo | Nome | Para quê |
|---|---|---|
| 0 | Mensagem | mensagem completa que cabe num pacote (até 114 bytes) |
| 1 | Bloco | um pedaço de mensagem longa (até 121 bytes) |
| 2 | Cabeçalho | diz quantos blocos a mensagem tem |
| 3 | IPFS | aviso de arquivo: guarda só a referência do arquivo no servidor |
| 4 | ACK | "o destinatário recebeu" |
| 5 | NACK | "faltam estes blocos" (com um mapa de bits) |
| 6 | Presença | "estou aqui" (a cada 20 s) |
| 7 | Resumo | lista do que o nó tem, para sincronizar com um vizinho que acabou de aparecer |

IDs de usuário, de grupo e de mensagem têm 4 bytes. A integridade vem do **CRC do próprio rádio LoRa**: um pacote corrompido nem chega ao programa.

## Caso A: dois celulares ligados ao mesmo nó

A situação mais simples. Ana e Bruno estão perto e usam o mesmo nó.

1. O app da Ana envia os pacotes ao nó por Bluetooth.
2. O nó confere que o remetente é quem se registrou e responde ao app com o evento **ACEITA** (a mensagem inteira chegou ao nó).
3. O nó vê que o destinatário, Bruno, está conectado **nele mesmo**. Entrega por Bluetooth e **não transmite nada pelo rádio**.
4. O app do Bruno remonta, descomprime, decifra e **confirma** ao nó. O nó marca a mensagem como entregue e avisa a Ana com o evento **ENTREGUE**.

Na tela da Ana, o estado da mensagem passa de "esperando um nó" para um tique (aceita) e depois dois tiques (entregue).

## Caso B: dois nós ao alcance do rádio

Agora Bruno está em outro nó, a poucos quilômetros.

1. O nó da Ana aceita a mensagem e a **guarda**. O destinatário não está nele, então ele a transmite por rádio.
2. Antes de transmitir, o nó **escuta o canal** (mede a potência no ar e faz uma detecção de atividade, o CAD) e espera um **atraso aleatório** de 0,1 a 1,2 s. Isso evita que dois nós falem ao mesmo tempo.
3. O nó do Bruno recebe o pacote. Se o Bruno está conectado, entrega por Bluetooth.
4. Quando o app do Bruno confirma, o nó dele guarda só o registro de que a mensagem foi entregue, apaga o conteúdo e **espalha um ACK** pelo rádio.
5. O ACK volta pelos nós até o nó da Ana, que avisa o app dela: **ENTREGUE**.

Os nós que ouvirem o ACK também marcam a mensagem como entregue e param de reenviá-la.

## Caso C: vários saltos e "guarda e entrega"

Entre a Ana e o Bruno pode haver um ou mais nós intermediários, e o Bruno pode estar fora do alcance neste momento.

**Alagamento controlado (*flooding*).** Cada nó que recebe uma mensagem nova a guarda e a retransmite com o TTL diminuído em 1. O TTL padrão é 7: no máximo 7 saltos. Cada nó guarda os identificadores que já viu e **ignora duplicatas**, o que evita laços. Se um nó ouve outro vizinho repassando a mesma mensagem, ele **adia o próprio reenvio**.

**Guarda e entrega.** Se o Bruno não está em lugar nenhum, a mensagem fica "pendente" nos nós. Eles a reenviam de tempos em tempos: depois de 2 min, 10 min, 30 min e, em seguida, a cada 2 h. Uma mensagem não entregue expira em **72 horas**; o registro de uma mensagem entregue dura **7 dias**, para que cópias atrasadas não "ressuscitem" a mensagem.

**Volta ao alcance.** Cada nó anuncia presença a cada 20 s (só aos vizinhos). Se um vizinho novo aparece, ou volta depois de mais de 60 s sem ser ouvido, os dois nós **sincronizam**: trocam a lista do que têm (pacote Resumo) e cada um manda só o que falta ao outro. O resumo também vale como ACK. Quando o Bruno liga o app e se registra no nó dele, o nó entrega tudo o que estava guardado para ele (o evento REGISTRADO diz quantas mensagens vêm a seguir).

**Eco na origem.** Depois de transmitir, o nó da Ana espera 12 s para ouvir um vizinho repassar a mensagem. Se não ouvir e houver vizinhos ativos, repete a transmissão (até 2 vezes). Isso cobre a perda no primeiro salto sem esperar o reenvio de 2 minutos.

{{fig:saltos|Mensagem em vários saltos, com guarda e entrega}}

## Caso D: mensagem longa e blocos perdidos

Uma mensagem de, por exemplo, 500 bytes não cabe num pacote. O app a divide em um cabeçalho e blocos numerados; cada nó remonta quando todos chegam. Os blocos podem chegar fora de ordem, e até antes do cabeçalho.

Se um bloco se perde, o nó que está remontando espera 5 s sem novidade e envia um **NACK** (só aos vizinhos diretos) com um mapa dos blocos que faltam. Um vizinho que os tenha responde com eles, depois de um atraso aleatório; se ouvir outro vizinho respondendo primeiro, cancela a sua resposta. São até 3 tentativas; depois, vale o reenvio periódico.

Os pacotes de controle (ACK, NACK, presença, resumo) passam à frente dos dados na fila de transmissão, porque são curtos e perdem o valor se esperarem.

## Caso E: mensagem para um grupo

Um grupo tem um ID de 4 bytes. Cada celular, ao se registrar, informa os grupos de que participa (até 8). O nó entrega a mensagem a **todos os membros conectados** e **sempre a retransmite**, porque pode haver membros em outros nós.

Mensagens de grupo **não têm ACK**: não existe um "destinatário" único que confirme. Quem estiver fora de alcance no momento pode não receber. Existem dois tipos:

- **Grupo público:** basta combinar um ID. Não há cifra. O feed usa o grupo público `0x00000001`.
- **Grupo privado:** nome e senha geram uma chave e o ID do grupo; só quem sabe os dois lê.

## Caso F: mensagem cifrada ponta a ponta

Com a chave do destinatário, o app cifra **depois** de comprimir. Os nós, o servidor MQTT e quem escuta o rádio veem só bytes cifrados; o firmware do nó nem precisa saber. Ele apenas vê o bit "cifrado" ligado.

- Cada usuário tem um par de chaves **X25519**. O ID é composto pelos 4 primeiros bytes do hash BLAKE2b-256 da chave pública.
- Para escrever cifrado a alguém, é preciso ter a chave pública dela. Ela vem no **código de contato** (`RL1:...`), que cabe num QR code. Os dois lados trocam o código antes de conversar.
- A cada mensagem, o remetente sorteia uma chave efêmera, combina-a com as chaves dos dois e deriva a chave da mensagem. A cifra é **XChaCha20-Poly1305**, e o cabeçalho (remetente, destino, flags) entra como dado autenticado, então não pode ser trocado sem ser notado. Custo: 48 bytes por mensagem.
- Se o destinatário recebe uma mensagem cifrada de alguém de quem não tem a chave, o app a marca como **ilegível** e a confirma ao nó, para que a rede não a reenvie para sempre.

O que a cifra **não** esconde: remetente, destinatário, tamanho e horário, porque os nós precisam deles para entregar.

## Caso G: pelo nó de internet

Um nó configurado como **nó de internet** age como um nó normal e, além disso, tem uma ponte para a internet.

1. Tudo que ele **transmite no rádio**, ele também **publica** no servidor MQTT, no tópico `redelora/<rede>/p`.
2. Os outros nós de internet da mesma rede recebem, e tratam o pacote **como se tivesse chegado pelo rádio**: guardam, entregam por BLE se o destinatário estiver ali e retransmitem no rádio local com o TTL diminuído. A internet conta como um salto.
3. Presença, NACK e respostas a NACK **não** vão para a internet, porque só interessam a vizinhos de rádio.
4. Se o Wi-Fi ou o servidor cai, o nó segue funcionando só por rádio; a mensagem fica guardada e atravessa no próximo reenvio.

A conexão usa **TLS** (e o nó confere o certificado do servidor), com usuário e senha. O Wi-Fi e o MQTT rodam numa tarefa separada, para o nó não deixar de ouvir o rádio enquanto conecta.

{{fig:internet|Duas regiões ligadas por nós de internet}}

## Caso H: foto, vídeo e arquivos (IPFS)

O rádio não aguenta arquivos. Então **o arquivo vai pela internet e só um aviso curto vai pelo rádio**.

1. O app cifra o arquivo com uma chave própria, derivada de uma *semente* sorteada.
2. Envia os bytes cifrados ao servidor de arquivos (`POST /arquivos`, com um token). O servidor fixa (*pin*) o arquivo no IPFS e responde com seu identificador, o **multihash**.
3. O app monta a **referência**: versão, multihash (34 bytes), semente (16 bytes) e um nome de até 15 bytes. Isso dá de 51 a 66 bytes e cabe num único pacote **IDI 3**, mesmo com a cifra ponta a ponta.
4. O aviso viaja pelo rádio como qualquer mensagem: guardado, repassado, confirmado.
5. O destinatário baixa o arquivo (`GET /arquivos/<multihash>`, sem token), **confere e decifra**. O código de autenticação da cifra garante que o arquivo é exatamente o que foi enviado.

No feed, o download é automático: uma fila baixa as mídias, a mais nova primeiro, quando há internet e servidor. Falhas têm nova tentativa com espera de 15 s que dobra até 30 min. O aplicativo descobre o endereço do servidor sozinho (seção 4.7).

{{fig:arquivo|Arquivo: bytes pela internet, aviso pelo rádio}}

## Caso I: leituras de sensores até o painel

A estação (ESP32 com sensores) usa a biblioteca `RedeLoRa` para mandar leituras como `T=23.5;U=61.0;bat=87` a um destinatário especial: o **receptor**.

1. A estação se liga a um nó por Bluetooth e envia a leitura. O nó a transmite pelo rádio até um **nó de internet**.
2. O nó de internet a publica no MQTT. O **receptor** (programa Dart em Docker) assina o tópico, remonta os blocos, decifra e descomprime.
3. Se a mensagem é uma leitura, ele a grava no **Firestore**. **Só depois de gravar com sucesso** publica o ACK. Se o Firestore falhar, não confirma: os nós reenviam por até 72 horas, então nenhuma leitura se perde.
4. O **site** lê o Firestore em tempo real e desenha os gráficos. O acesso exige login, e só os administradores listados no banco leem os dados.

Comandos podem fazer o caminho inverso (`led on`, `intervalo 30`), já que a estação também é uma destinatária.

{{fig:estacao|Da estação ao painel}}

## Caso J: o feed público

O feed é construído **por cima** dos grupos públicos, sem mudar o protocolo nem o firmware. Tudo é texto no grupo `0x00000001`, no formato `nome␟número␟corpo`. Quando o corpo começa com um caractere de controle, é um evento especial:

| Evento | O que faz |
|---|---|
| post de texto | corpo comum (até 280 caracteres) |
| legenda | texto de uma foto/vídeo, enviado logo antes do aviso da mídia |
| comentário | referência ao post (`autor:número`) e texto |
| curtir / desfazer | referência ao post |
| comando do moderador | tipo, alvo e **assinatura digital** |

Como o grupo é público e sem confirmação, cada aparelho guarda o que recebe e **decide sozinho** o que mostrar: ordena os posts, junta legenda e mídia, conta comentários e curtidas e aplica os comandos de moderação.

## Resumo: qual caminho a mensagem faz

| Situação | Caminho | Confirmação |
|---|---|---|
| Dois celulares no mesmo nó | BLE, sem rádio | sim |
| Nós vizinhos | BLE → LoRa → BLE | sim (ACK) |
| Vários saltos | BLE → LoRa × n → BLE | sim; fica guardada se o destino sumiu |
| Mensagem longa | cabeçalho e blocos; NACK repõe o que faltou | sim |
| Grupo | BLE → LoRa → todos os membros | não |
| Entre regiões | LoRa → nó de internet → MQTT → nó de internet → LoRa | sim |
| Arquivo | internet até o servidor; aviso pelo rádio | o aviso sim; o download é à parte |
| Leitura de sensor | LoRa → nó de internet → MQTT → receptor → Firestore | ACK só depois de gravar |
