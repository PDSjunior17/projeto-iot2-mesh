# Glossário

| Termo | Significado |
|---|---|
| **ACK** | Confirmação de entrega (pacote IDI 4); o destinatário o gera e a rede o espalha |
| **ACL** | Lista de permissões do servidor MQTT: quem publica e lê cada tópico |
| **AD** (dados associados) | Parte de uma mensagem cifrada que viaja em claro mas é autenticada (remetente, destino, flags) |
| **AEAD** | Cifra que também autentica (XChaCha20-Poly1305) |
| **Argon2id** | Função lenta que transforma uma senha em chave; usada nos grupos privados |
| **Assíncrona** | Rede em que remetente e destinatário não precisam estar conectados ao mesmo tempo |
| **BLAKE2b** | Função de hash usada na derivação de chaves e na identidade |
| **BLE** | Bluetooth Low Energy: a ligação entre o dispositivo do usuário e o nó |
| **Bloco** | Pacote IDI 1 com um pedaço (até 121 bytes) de uma mensagem longa |
| **BW** | *Bandwidth*: largura de banda do canal LoRa (125, 250 ou 500 kHz) |
| **CA** (autoridade certificadora) | Entidade que assina certificados; o nó confia na raiz indicada em `ca.pem` |
| **CAD** | *Channel Activity Detection*: o rádio procura um preâmbulo LoRa antes de transmitir |
| **Central (BLE)** | Quem procura e conecta; o celular é a central e o nó o periférico |
| **Chirp** | Varredura de frequência que forma o símbolo LoRa |
| **CID** | Identificador de conteúdo do IPFS (hash do arquivo) |
| **Código de contato** | Texto `RL1:…` com a chave pública (e o nome) de uma pessoa; trocado por QR ou texto |
| **Conta de serviço** | Identidade de um programa no Firebase; a chave `.json` ignora as regras |
| **Contêiner** | Programa em execução isolado no Docker |
| **CR** | *Coding rate*: redundância de correção de erros (4/5 a 4/8) |
| **CRC** | Verificação de erros; o do LoRa descarta pacotes corrompidos, sem reenviar |
| **Deduplicação** | Descartar o que já foi visto, pelo `msg_id` |
| **Deflate** | Compressão do zip/gzip (RFC 1951) |
| **Deep sleep** | Modo de baixíssimo consumo do ESP32; a RAM se perde |
| **Docker / Compose** | Execução de contêineres / descrição de vários contêineres num arquivo |
| **Eco** | Repetição rápida na origem se nenhum vizinho repassar (12 s) |
| **Entregue** | Estado de mensagem com ACK; guarda só o registro |
| **Estação** | ESP32 com sensores que envia leituras pela rede |
| **Firestore** | Banco de documentos do Firebase |
| **Flooding** | Cada nó repassa o que recebe; a mensagem se espalha |
| **FreeRTOS** | Sistema operacional de tempo real do ESP32; tarefas e filas |
| **GATT** | Estrutura de serviços e características do BLE |
| **Grupo (público/privado)** | Destino com vários membros; o privado tem nome e senha e é cifrado |
| **Half-duplex** | O rádio não transmite e recebe ao mesmo tempo |
| **Hosting** | Hospedagem de sites estáticos do Firebase |
| **IDI** | Tipo do pacote (0 a 7), nos 3 bits altos do byte de controle |
| **Incompleta** | Estado de mensagem a que faltam blocos |
| **IPFS** | Sistema de arquivos endereçado por conteúdo |
| **kubo** | Programa oficial de um nó IPFS |
| **LittleFS** | Sistema de arquivos na flash interna da placa |
| **LoRa / LoRaWAN** | Modulação de longo alcance / protocolo de rede sobre ela (não usado aqui) |
| **MAC** (código de autenticação) | Marca de 16 bytes que detecta alteração de uma mensagem cifrada |
| **MQTT** | Protocolo de publicar e assinar para IoT |
| **msg_id** | Identificador de 4 bytes de uma mensagem na rede |
| **Multihash** | Hash com prefixo do algoritmo e do tamanho (34 bytes: `0x12 0x20` + SHA-256) |
| **MTU** | Maior pacote numa operação BLE |
| **NACK** | Pedido de blocos faltantes (IDI 5) |
| **Nível 0 / nível 1** | Sem criptografia / criptografia ponta a ponta |
| **Nó** | Placa Heltec V3 que forma a rede |
| **Nó de internet** | Nó com Wi-Fi que liga redes distantes por MQTT |
| **Nonce** | Número que não pode se repetir com a mesma chave |
| **NTP** | Protocolo de acerto de hora pela internet |
| **Pendente** | Estado de mensagem completa, guardada, sem ACK |
| **Pin (IPFS)** | Fixar um arquivo para não ser apagado |
| **Presença** | Anúncio periódico (IDI 6) de que o nó está no ar |
| **Preâmbulo** | Chirps iniciais de um pacote LoRa, para sincronização |
| **Receptor** | Serviço que age como destinatário, grava as leituras e confirma |
| **Referência de arquivo** | Pacote IDI 3 (51 a 66 bytes) com o CID e a semente |
| **Registro (BLE)** | O dispositivo informa seu ID e grupos ao nó (REGISTRAR) |
| **Regras de segurança** | Texto que define quem lê e grava no Firestore |
| **Resumo** | Lista de IDs que um nó tem (IDI 7), para sincronizar |
| **RSSI / SNR** | Potência do sinal recebido / relação sinal-ruído |
| **SF** | *Spreading factor* (7 a 12): mais alcance e mais lento |
| **SX1262** | Chip de rádio LoRa da Semtech |
| **Store-and-forward** | Guardar a mensagem e repassar depois |
| **Tabela (do nó)** | Memória de mensagens: estado, blocos, tempos |
| **TLS** | Criptografia do canal (o "S" do HTTPS); usada no MQTT |
| **Tópico** | Endereço hierárquico de mensagens MQTT |
| **TTL** | Número máximo de saltos de uma mensagem |
| **Túnel (Cloudflare)** | Endereço HTTPS público que leva a um servidor local |
| **UUID** | Número de 128 bits que identifica serviços e características do BLE |
| **Vetores de teste** | Pacotes de exemplo com o resultado esperado, usados pelas linguagens |
| **Volume (Docker)** | Pasta do computador montada num contêiner |
| **X25519** | Acordo de chaves por curva elíptica (Diffie-Hellman) |
| **XChaCha20-Poly1305** | Cifra autenticada de nonce grande, usada no nível 1 |
