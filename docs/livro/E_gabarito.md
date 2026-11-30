# Respostas dos exercícios

Tente resolver **antes** de ler. Cada resposta indica onde conferir no guia ou no código. Se a sua resposta divergir, volte ao capítulo e releia o trecho; em caso de dúvida, vale o código e os testes do repositório.

## Capítulo 1

**1.1.** Com TTL 7 na origem, o primeiro vizinho recebe TTL 7 e repassa com 6; o segundo repassa com 5; e assim por diante. O nó que recebe TTL 1 **não** repassa (repassaria com 0). Em linha reta, a mensagem chega a nós a até **7 saltos** da origem e **6 nós** a repassam. Um TTL em saltos é preferível a um TTL em tempo porque os nós **não têm relógio em comum** (a placa nem tem data), e contar saltos é uma regra local, simples e que limita o alcance físico independentemente do atraso.

**1.2.** (a) **Privacidade:** no nível 1 só o destinatário tem a chave; se o nó cifrasse, teria de conhecê-la e veria o conteúdo. (b) **Simplicidade e memória:** o nó tem pouca RAM; a compressão (33 kB) e a criptografia ficam num dispositivo mais capaz, e o nó só guarda e repassa bytes, sem precisar entender o conteúdo.

**1.3.** Ela é entregue quando o destinatário **conecta e registra** o ID num nó que a guarda: o nó entrega por BLE tudo que tem para ele. Ela não circula para sempre por causa da **deduplicação** (cada nó repassa uma vez), do **TTL**, do **ACK** (que faz todos pararem de reenviar) e da **expiração** (72 h para pendentes, 7 dias para registros).

## Capítulo 2

**2.1.** O rádio usa o barramento HSPI (GPIO 8 a 14) e o cartão o FSPI (GPIO 4 a 7). Pôr os dois no mesmo barramento fez o rádio sumir (`Radio ERRO -2`) no primeiro teste, porque a biblioteca da Heltec escolhe o HSPI para o rádio.

**2.2.** O callback roda em **outra tarefa** do FreeRTOS, enquanto o `loop()` também mexe na tabela: mexer nela dos dois lados ao mesmo tempo causaria **corrida de dados**. O projeto transforma o callback em um **evento numa fila**, processada no `loop()`.

**2.3.** O cartão SD é removível, de maior capacidade, guarda as mensagens e permite editar o `config.ini` no computador; precisa do módulo. A LittleFS é a memória interna: sem hardware extra, configurada pela serial ou pelo `uploadfs`, e guarda o `ca.pem`. Use o cartão quando houver o módulo (persistência das mensagens e edição fácil); use a LittleFS em nós sem cartão. Se houver os dois, o do cartão tem prioridade.

## Capítulo 3

**3.1.** `Ts = 2,048 ms`. Símbolos de cabeçalho e dados: `n = 8 + ceil(1028/40) × 5 = 8 + 26 × 5 = 138`. Preâmbulo: `(8 + 4,25) = 12,25` símbolos = 25,1 ms. Total: `150,25 × 2,048 ≈ 307,7 ms`.

**3.2.** Nós em SFs diferentes **não se escutam**: um nó em SF9 não demodula um pacote SF10 e a mensagem não atravessaria. Um SF só faz de todos os nós vizinhos possíveis e simplifica (decisão D-14).

**3.3.** O tempo no ar de 128 bytes passa de **308 ms para 1 231 ms** (quatro vezes mais). A sensibilidade melhora cerca de **6 dB** (3 dB por redução de metade da largura), com mais alcance; mas, com 125 kHz, a norma exigiria salto de frequência.

**3.4.** `FSPL = 32,44 + 20·log10(5) + 20·log10(917) = 32,44 + 13,98 + 59,25 ≈ 105,7 dB`. `Prx = 14 + 3 + 3 − 105,7 = −85,7 dBm`. Margem sobre −126 dBm: **≈ 40 dB** (em espaço livre; na prática, bem menos).

## Capítulo 4

**4.1.** `ceil(3000/121) = 25` blocos; mais o cabeçalho, **26 pacotes**. No limite superior, 25 × 308 ms ≈ **7,7 s** de ar (o último bloco é menor, 96 bytes), mais o cabeçalho (82 ms), sem contar as pausas entre pacotes.

**4.2.** Faltam os blocos 2 e 4: no byte 0 do bitmap valem 1 os bits 2 e 4 (`0b00010100 = 0x14`); os demais bytes ficam em 0. Se o cabeçalho também faltasse, o **bit 255** (byte 31, bit 7, `0x80`) também valeria 1.

**4.3.** Em até 20 s ±20 % o nó ouve a **presença** do vizinho (`VIZINHO`); como ficou mais de 60 s sem ser ouvido, é tratado como novo e dispara a sincronização. Em 1 a 4 s sai o **resumo**; quem o recebe marca como entregue o que o vizinho lista como entregue, **reenvia em 1 a 8 s** as pendentes que ele não tem e responde com o próprio resumo. Sem isso, a troca só ocorreria no próximo **reenvio periódico** (a cada 2 h, depois de 2, 10 e 30 min).

**4.4.** Se o destinatário está conectado **neste** nó, a mensagem já chegou ao fim do caminho: repassar gastaria ar à toa. Num grupo há vários destinatários, alguns em outros nós; entregar aos membros locais não alcança os demais, então o nó **sempre repassa**. (E grupos não têm ACK, então não há sinal de que "acabou".)

## Capítulo 5

**5.1.** Com MTU 23 sobram 20 bytes úteis por operação, menos que o pacote de até 128 bytes da rede. O projeto exige **no mínimo 131** (128 + 3 de cabeçalho ATT) para um pacote caber numa escrita, e pede 185.

**5.2.** O caminho é: usuário no nó B → BLE → LoRa → nó A → BLE → celular. Se o celular está conectado ao A quando a mensagem chega, ele a recebe na hora. Se só conectar 5 h depois, o nó A a mantém **pendente** (até 72 h) e a entrega ao **REGISTRAR**: o evento REGISTRADO informa quantas mensagens guardadas vêm a seguir.

**5.3.** A resposta ao *scan* (um segundo pacote) às vezes se perdia, e o anúncio clássico tem só 31 bytes. Com nome e UUID **no próprio anúncio**, o dispositivo acha o nó sem depender da resposta ao scan (conexões falhavam de forma intermitente).

## Capítulo 6

**6.1.** **Não.** `K` depende de `X25519(e, R)`, em que `e` é a chave efêmera, **descartada** depois do envio; sem `e` ou a chave privada de Bob, o espião não calcula `K`. A privada de Alice só dá `X25519(s, R)`, que sozinho não basta. É a propriedade "vazar a chave de S não abre o que S já enviou".

**6.2.** Dados cifrados parecem aleatórios e **não comprimem**; comprimir depois de cifrar não reduziria nada. Comprimindo antes, o conteúdo encolhe, o que economiza tempo de ar.

**6.3.** Individual: `114 − 48 = 66` bytes. Grupo privado: `114 − 40 = 74` bytes.

**6.4.** O campo `destino` faz parte dos **dados associados (AD)** autenticados pelo MAC. Trocá-lo faz a verificação do MAC **falhar**, a decifragem devolve "nada", e a mensagem é entregue como **ilegível** (e confirmada ao nó).

## Capítulo 7

**7.1.** 180 + 48 = **228 bytes**. Não cabe num IDI 0 (máximo 114). `ceil(228/121) = 2` blocos (121 + 107), mais o cabeçalho: **3 pacotes**.

**7.2.** Pela estrutura de remontagem (`Remontador`): para cada `msg_id` há uma entrada parcial com um mapa de blocos e o cabeçalho (opcional); os blocos entram no mapa quando chegam e a mensagem completa quando o cabeçalho existe e o número de blocos guardados é igual a `n_blocos`.

**7.3.** O máximo é 255 × 121 = **30 855 bytes** de conteúdo já comprimido e cifrado. Na prática o limite é menor: a **memória** (tabela de 48 kB; 33 kB temporários para comprimir; limite de 64 kB na descompressão) e o **tempo de ar** (30 855 bytes são mais de 80 s). Por isso acima de poucos kB o caminho certo é o IPFS.

## Capítulo 8

**8.1.** Ao ligar: serial e display; barramento e montagem do cartão; LittleFS; leitura do `config.ini` (cartão, depois memória interna, depois padrões); rádio; servidor BLE; persistência e tabela; e, no modo internet, a ponte. Sem cartão: aparece `Sem cartao SD`, a configuração vem da memória interna ou dos padrões, e a tabela fica só na RAM (**reiniciar apaga as mensagens**).

**8.2.** Para a gravação ser **atômica**. Se faltar energia no meio, a versão anterior continua intacta e o `.tmp` incompleto é apagado ao ligar; sem isso, um arquivo pela metade corromperia a mensagem.

**8.3.** `configuracao.h` (campo e padrão), `carga_config.cpp` (leitura e validação da faixa), `no.cpp` (uso), o modelo `cartao_sd/config.ini` (gerado/comparado em teste), `docs/configuracao.md` e os testes (`pio test -e native`).

## Capítulo 9

**9.1.** Para poder **trocar a rede por uma falsa** nos testes: a lógica (fila, estados, erros, queda de conexão, persistência) é testada sem Bluetooth, de forma rápida e determinística, e o aplicativo não fica preso a um pacote de BLE específico (por exemplo, por causa da licença).

**9.2.** `relatório .pdf` (14 bytes): "relatório" ocupa 10 bytes UTF-8 (o `ó` tem 2), mais o espaço (11), mais `.pdf` (4) = 15; o aplicativo corta o meio e mantém a extensão.

**9.3.** A estação segue enviando; as leituras ficam **pendentes nos nós** (até 72 h) e são reenviadas periodicamente. Quando a central voltar, elas chegam. Se a própria estação ficar sem nó, ela guarda as leituras numa fila limitada e as envia quando reconectar.

## Capítulo 10

**10.1.** Se o C++ e o Dart se baseassem um no outro, um erro igual nos dois passaria despercebido. Uma **terceira implementação independente** (Python com a libsodium) funciona como árbitro neutro.

**10.2.** O simulador não reproduz a **física do rádio** real (propagação, ruído, antena), as **particularidades das pilhas** de BLE (BlueZ, Android), falhas **de hardware** (cartão, contato, alimentação), o limite de **memória** real do ESP32 e as pilhas de Wi-Fi e TLS.

**10.3.** Os rádios ainda se ouvem, porque 8 MHz de diferença não bastam a poucos centímetros com o mesmo SF. Mude **também o SF** (ou aumente a distância) até os logs mostrarem nenhum pacote recebido por rádio.

## Capítulo 11

**11.1.** Um certificado tem **validade** (início e fim). Sem a hora correta o nó não sabe se o certificado já expirou ou ainda não valeu. O ESP32 não tem hora ao ligar: o nó a pede por **NTP** (`pool.ntp.org`, `time.google.com`) e espera até 10 s antes de conectar.

**11.2.** A rede LoRa já tem confirmação **ponta a ponta** (ACK) e reenvio periódico; o MQTT é só um trecho do caminho e uma perda ali é recuperada pelos reenvios. A biblioteca usada (PubSubClient) só publica com QoS 0, e QoS 1 e 2 aumentam o custo e a complexidade.

**11.3.** Redes com nomes diferentes **não** trocam pacotes (tópicos diferentes). Com o **mesmo nome**, sim: todo nó de internet da mesma rede recebe tudo, em qualquer cidade. Para separar regiões, use nomes diferentes.

**11.4.** Ele vê o tópico, o ID do nó de origem, o tamanho e o horário de cada pacote, e os campos do cabeçalho em claro (tipo, TTL, `msg_id`, remetente e destino). **Não** vê o conteúdo (cifrado) nem a referência de arquivo, quando também cifrada.

## Capítulo 12

**12.1.** Um IDI 3 leva até 114 bytes depois do cabeçalho comum; a criptografia nível 1 gasta 48, sobrando **66**. A referência fixa ocupa `1 + 34 + 16 = 51` bytes, então o **nome** pode ter no máximo `66 − 51 = 15` bytes.

**12.2.** Ele vê **bytes cifrados**, o tamanho e o horário; não a chave (que está só na referência e com os usuários); qualquer troca de bytes é detectada pelo MAC. Com o token ele consegue **enviar** arquivos (até o limite de tamanho e a retenção) e encher o disco, mas não ler os dos outros.

**12.3.** A **imagem** é o molde (sistema de arquivos e programa); o **contêiner** é uma execução dela. O **volume** guarda dados (o repositório IPFS, o índice) **fora** do contêiner, para sobreviverem a reinícios e reconstruções.

**12.4.** Só o **endereço do servidor de arquivos no perfil** de cada aparelho (quem envia e quem recebe). A referência de arquivo não contém endereço; só o hash, a semente e o nome.

## Capítulo 13

**13.1.** A `apiKey` só **identifica** o projeto e é feita para ficar no site; quem protege os dados são as regras e o login. A chave de serviço é uma **credencial** que ignora as regras e dá acesso total.

**13.2.** **Não.** A função `autorizado()` exige um documento em `/admins/<uid>`; uma conta nova não tem. Só "estar logado" não basta.

**13.3.** O identificador do documento é o `msgId`; gravar no mesmo caminho **substitui ou mescla** o mesmo documento, em vez de criar outro.

**13.4.** (1) A conta **não está em `/admins`**: rode `dart run tool/autorizar.dart` para ver o `uid` e autorize. (2) As **regras não foram publicadas** ou o **ID do banco** está errado no `config.js`: confira no console e rode `dart run tool/publicar_regras.dart`.

## Capítulo 16

**16.1.** Impacto máximo: enviar arquivos até `MAX_MB` cada, enchendo o disco até a retenção apagá-los (30 dias); não lê os de outros (precisa do hash) e não vê conteúdo (cifrado). Para fechar: trocar o `TOKEN` no `.env`, `docker compose up -d`, atualizar o perfil nos aparelhos e, se preciso, apagar os arquivos indevidos.

**16.2.** Em 10 h, as leituras ficam **pendentes nos nós** e são reenviadas (a 2 min, 10 min, 30 min e depois a cada 2 h) pelo nó de internet; quando o receptor voltar, o próximo reenvio as entrega. Mas a **tabela tem 96 mensagens**: 120 leituras (10 h a cada 5 min) excedem o limite, e as **mais antigas são apagadas** (erro 3). Em 4 dias (96 h), as leituras com mais de 72 h **expiram** e a tabela só guarda as mais recentes: há **perda**. O receptor só aumenta a folga se estiver no ar.

**16.3.** Exemplos: senha do Wi-Fi (no `config.ini` do nó; `config+ senha = …` e reiniciar); chave de serviço do Firebase (arquivo `.json` fora do repositório; revogar no IAM e gerar outra); token de arquivos (`.env` do servidor e perfil dos aparelhos; novo `TOKEN` e `docker compose up -d`).

## Capítulo 17

**17.1.** Muda a linha que monta o texto da leitura na estação (por exemplo, `"T=%.1f;U=%.1f;P=%.1f;bat=%d"`). No site, os gráficos novos **aparecem sozinhos** (um por chave); a pressão `P` e a bateria `bat` já têm nome, unidade e cor.

**17.2.** Peças: as **regras** (estação, variável, limite, histerese, ação); a **avaliação** a cada leitura gravada, guardando o estado da regra; a **mensagem de comando** (`led on`) montada e publicada no MQTT como um nó de internet faria; a **rede** guardando e reenviando até o ACK; o **tratador de comandos** da estação (já existe); a criptografia (identidade do receptor e contato da estação, se exigida); e os **testes**. A **histerese** evita ligar e desligar repetidamente perto do limite: liga acima de 30 °C e só desliga abaixo de, por exemplo, 28 °C.

**17.3.** (1) O contador `millis()` volta a zero ao acordar, então o tempo dormido não conta na **idade** das mensagens (expiração de 72 h e reenvios errados): é preciso acumular o tempo dormido em memória RTC. (2) Dormindo, o nó **não ouve o rádio nem atende BLE** e perde a **RAM** (precisa do cartão SD): ele só recebe o que perdeu pela **presença e resumo** ao acordar, por isso a janela acordada deve ser longa o bastante (30 a 40 s) e o nó não pode ser repasse de outros.
