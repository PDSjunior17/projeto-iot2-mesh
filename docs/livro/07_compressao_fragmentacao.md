# Compressão e fragmentação

O LoRa carrega 128 bytes por pacote; as mensagens podem ser maiores. Dois mecanismos adaptam uma coisa à outra: **compressão** (para encolher) e **fragmentação** (para dividir o que ainda não couber). Ambos ocorrem no dispositivo do usuário.

{{fig:pipeline|O caminho da mensagem até os pacotes, e de volta}}

## Compressão

### Deflate

O **deflate** (RFC 1951) é o algoritmo do `zip` e do `gzip`. Ele combina duas ideias:

- **LZ77:** substitui repetições por referências ("volte 20 bytes e copie 5").
- **Código de Huffman:** dá códigos mais curtos aos símbolos mais frequentes.

O projeto usa o **deflate cru**, sem o cabeçalho e o rodapé do formato zlib. Ele existe em todas as linguagens: `ZLibCodec(raw: true)` no Dart; no ESP32 um compressor próprio.

### O compressor do ESP32

O compressor da ROM do chip precisaria de cerca de 165 kB de RAM, mais do que há disponível. O projeto escreveu um compressor próprio (LZ77 mais Huffman fixo) que usa cerca de **33 kB temporários**. A saída é deflate válido: nos testes a ida e a volta são conferidas com a zlib do computador, e o Dart lê tanto o deflate do ESP32 quanto o gerado pela zlib.

### Só quando ajuda

Para textos muito curtos a compressão pode **aumentar** o tamanho. Por isso o dispositivo comprime e compara: se o resultado não for menor, envia o conteúdo cru e deixa o bit "comprimido" em 0.

### Descomprimir com segurança

Um atacante poderia mandar dados que descomprimem para um tamanho enorme (*decompression bomb*). A biblioteca Dart limita a saída (padrão de 64 kB) e lança uma exceção se passar; o dispositivo, nesse caso, **não confirma** a mensagem.

## Fragmentação

### Quando divide

- Até **114 bytes**: um pacote **IDI 0** (mensagem).
- Acima disso: um **cabeçalho IDI 2** (diz quantos blocos) seguido de **blocos IDI 1** de até 121 bytes, numerados de 0 a n−1.
- O máximo é **255 blocos**: 255 × 121 = **30 855 bytes**. O número de blocos cabe em 1 byte; o bit 255 do bitmap do NACK é reservado para "falta o cabeçalho".

Exemplo: uma mensagem de 3 000 bytes (já comprimida e cifrada) vira ⌈3 000 / 121⌉ = **25 blocos**, mais 1 cabeçalho: 26 pacotes. Os 24 primeiros blocos têm 121 bytes e o último tem 96.

### Remontagem

O nó (e o dispositivo) junta os pacotes de cada `msg_id`:

- os blocos podem chegar **fora de ordem**, **repetidos** ou **antes do cabeçalho**;
- um bloco com número maior que o `n_blocos` do cabeçalho é descartado;
- completa quando há o cabeçalho e todos os blocos de 0 a n−1;
- mensagens **incompletas paradas** há muito tempo são descartadas (no dispositivo, 1 min; no receptor, 10 min).

Um defeito encontrado nos testes: cópias atrasadas de uma mensagem já remontada **recriavam remontagens "fantasma"** que nunca completavam. A correção foi guardar a lista das mensagens recém-concluídas e ignorar blocos delas.

### Quem faz o quê

| Etapa | Onde | Por quê |
|---|---|---|
| Comprimir, cifrar, dividir | dispositivo do usuário | o nó não precisa ver o conteúdo (privacidade no nível 1) |
| Juntar e dividir de novo | nó | para **guardar** e **reenviar** a mensagem inteira (TTL cheio) |
| Remontar, decifrar, descomprimir | dispositivo do destinatário | só ele tem a chave |

## Arquivos grandes: o outro caminho

Uma mensagem de 30 855 bytes ocuparia mais de 80 segundos de ar. Fotos, áudios e documentos seguem outro caminho: o arquivo vai pela internet a um servidor IPFS e **só um aviso de 51 a 66 bytes** (pacote IDI 3) viaja pelo rádio (capítulo 12).

!!! exercicio "Exercício 7.1"
    Uma mensagem de 500 bytes comprime para 180 bytes e é cifrada no nível 1. Quantos bytes tem o conteúdo a transmitir? Cabe num pacote IDI 0? Se não, quantos blocos?

!!! exercicio "Exercício 7.2"
    Por que o dispositivo pode receber os blocos de uma mensagem **antes** do cabeçalho e ainda assim remontar? Que estrutura permite isso?

!!! exercicio "Exercício 7.3"
    Qual é o maior texto que cabe, nos melhores casos, na rede sem usar IPFS? Por que, na prática, o limite é menor?
