# Gabarito do módulo 8: BLE

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) Propaganda: 37 → RF 0 → **2402 MHz**; 38 → RF 12 → **2426 MHz**; 39 → RF 39 → **2480 MHz**. Dados 0 → RF 1 → **2404 MHz**; dados 36 → RF 38 → **2478 MHz**.
(b) Os canais de Wi-Fi 1, 6 e 11 ocupam cerca de 2401–2423, 2426–2448 e 2451–2473 MHz. O canal 37 (2402) fica na borda inferior do canal 1; o 38 (2426) fica na fresta entre os canais 1 e 6; o 39 (2480) fica acima do canal 11. Assim, mesmo com Wi-Fi nos canais mais comuns, ao menos um canal de propaganda costuma ficar livre.
(c) O salto reparte a transmissão por muitos canais, de modo que uma interferência estreita atinge só uma fração. Um Wi-Fi de 22 MHz cobre 22/2 = 11 dos 40 canais de RF (≈ 27%); o salto adaptativo exclui os canais ruins.

**D2.**
(a) t(27) = 8·37 = **296 µs**; t(0) = 8·10 = **80 µs**; troca = 296 + 150 + 80 + 150 = **676 µs**; vazão = 20/676 µs = 29,6 kB/s = **236,7 kbit/s**.
(b) t(251) = 8·261 = 2 088 µs; troca = 2 088 + 150 + 80 + 150 = **2 468 µs**; 244/2 468 µs = 98,9 kB/s = **790,9 kbit/s**.
(c) 4 trocas·20 B/30 ms = **2,67 kB/s** (21,3 kbit/s).
(d) 3·2 468 = 7 404 µs ≤ 7 500 µs: 3 trocas cabem. 3·244/7,5 ms = **97,6 kB/s** (781 kbit/s).
(e) Retransmissões por erro, outros dispositivos no ar, limites de buffer do controlador e do sistema operacional, que raramente permite uma troca após outra sem pausa; intervalos mínimos impostos pelo sistema (celulares), e a pilha de aplicação.

**D3.**
(a) MTU mínima = P + 3: para P = 128, **131**; para P = 129, **132**.
(b) 20 bytes por notificação: ⌈128/20⌉ = 7. Com 1 byte de cabeçalho (bit de fim e índice) cabem 19: ⌈128/19⌉ = 7; desperdício de cabeçalho = 7 bytes (5,5%).
(c) Leitura: o cliente pede e o servidor responde. Escrita: o cliente envia e o servidor confirma. Escrita sem resposta: sem confirmação ATT (mais rápida). Notificação: o servidor envia sem confirmação ATT. Indicação: o servidor envia e o cliente confirma. Para fluxo contínuo do periférico: **notificação**, com confirmação e controle de fluxo na aplicação se necessário.
(d) No pacote de propaganda (para filtros do SO) ou na resposta de varredura. O pacote legado tem 31 bytes; um UUID de 128 bits ocupa 16 bytes + 2 bytes de cabeçalho = 18, e as *flags* 3 bytes: sobram 10 bytes para o nome.

**D4.**
(a) 30 ms: Ī = 15 µA·s/0,03 s + 3 = **503 µA**. 1 s: 15 + 3 = **18 µA**.
(b) 200 mAh/0,503 mA = **398 h ≈ 16,6 dias**; 200/0,018 = **11 111 h ≈ 463 dias** (ideal; a autodescarga e outros consumos reduzem).
(c) O dado do periférico pode esperar até 1 s para sair (latência alta).
(d) Com tempo limite curto, uma interferência que impeça poucos eventos derruba a conexão, sem tempo para recuperar.

**D5.**
(a) O central ouve um canal por vez, com fração de tempo d = 10%. O periférico emite nos três canais, então há sempre um pacote no canal que o central escuta; a probabilidade de coincidir com a janela é ≈ d = 0,1 por evento. O número médio de eventos até a primeira descoberta ≈ 1/d = **10**.
(b) 10·100 ms ≈ **1 s**.
(c) A corrente média de propaganda é proporcional ao número de eventos por segundo: reduzir o intervalo de 1 s para 100 ms multiplica por ≈ **10** a energia gasta com propaganda.

**D6.**
(a) A aplicação deve **autenticar** quem se conecta e **cifrar** o conteúdo por conta própria (módulo 9); não dá para confiar no enlace.
(b) Ambos usam troca de chaves por curva elíptica (P-256 e Curve25519). O pareamento protege a confidencialidade do enlace e, com comparação numérica ou chave digitada, resiste a *man-in-the-middle*. Não protege metadados (presença, endereços) nem o conteúdo ponta a ponta além do enlace.
(c) Em versões recentes do Android, as permissões de Bluetooth (busca e conexão) são pedidas em tempo de execução; em versões antigas, a de localização. Confira na documentação do Android para a sua versão alvo. **SEM_FONTE** neste livro.
(d) O central guarda em cache a tabela de serviços do periférico por endereço. Se você muda os serviços, o central pode usar a tabela velha e falhar; é preciso invalidar o cache (por exemplo, esquecer o dispositivo ou reiniciar o Bluetooth).

## Reflexão (referência)

1. Eventos curtos e esparsos com longos períodos de sono; o Bluetooth clássico mantém um enlace contínuo.
2. A MTU deve caber nos buffers do controlador; a extensão de comprimento aumenta o pacote de enlace de 27 para 251 bytes e reduz a fragmentação.
3. Para economizar tempo e energia, o ATT não espera confirmação na notificação. A aplicação cria confirmações com números de sequência e mensagens de resposta.
4. Handles são atribuídos pelo servidor na ordem de criação e podem mudar; UUIDs identificam o tipo do atributo de forma estável.
5. O salto distribui a energia em muitos canais, e uma rajada de Wi-Fi só atinge alguns.
6. A latência permite pular eventos quando não há dado, poupando energia; atrapalha quando se precisa responder rápido.
7. Colidiriam de novo em cada evento; por isso o atraso aleatório.
8. O celular fala BLE nativamente, não exige rede nem emparelhamento complexo e gasta pouca energia; Wi-Fi e USB trazem outras desvantagens (rede, cabo).

## Problemas

**A1.** 37: 2402; 38: 2426; 39: 2480; 0: 2404; 36: 2478 MHz. Uma carga de 100 bytes não cabe no pacote sem extensão (máximo 27); com extensão de comprimento: t = 8·(10 + 100) = **880 µs**.

**A2.** Uma troca por evento a 30 ms: sem extensão 20 B/30 ms = **0,67 kB/s**; com extensão 244 B/30 ms = **8,1 kB/s**. Quatro trocas por evento a 30 ms: **2,67 kB/s** e **32,5 kB/s** (4·2 468 = 9,9 ms cabe).

**A3.** 503 µA e 16,6 dias; 18 µA e 463 dias.

**A4.** Bit 7 = último; bits 6–0 = índice (0–127). Remontagem: acumule por índice até receber o fragmento com bit de fim; verifique que os índices são contíguos. Máximo de 128 fragmentos; com MTU 23 e 19 bytes úteis por fragmento: 128·19 = **2 432 bytes**.

**B1.** Com extensão: L = 4 + 3 + 128 = 135 ≤ 251: um pacote de 8·(10 + 135) = 1 160 µs; troca = 1 160 + 150 + 80 + 150 = 1 540 µs. SPI: 131·8/10⁷ = 104,8 µs. Total ≈ **1,65 ms**, cerca de 0,5% de 308 ms: o rádio é o gargalo.

**B2.** Resposta aberta; exemplo: serviço com UUID próprio; característica TX (escrita e escrita sem resposta) para o app enviar quadros; RX (notificação) para quadros recebidos da rede; STATUS (leitura e notificação) com versão, fila e bateria. Queda no meio: numere os quadros, descarte remontagens incompletas ao desconectar e retome do último quadro confirmado.

**B3.** Pior caso: (4 + 1)·50 = **250 ms**. Tempo limite > (1 + 4)·50·2 = 500 ms, logo escolha ≥ 510 ms (por exemplo, 600 ms).

**C1.** Resposta aberta: leia a versão do protocolo, negocie a MTU (≥ 131) e rejeite se menor; troque identificadores e autentique (módulo 9); quadros numerados com confirmações da aplicação; limites de fila; recuperação após queda. O BLE não resolve: autenticação da aplicação, ordenação de mensagens entre sessões, entrega fim a fim, controle de fluxo da malha.

**C2.** A rede entrega 1/0,308 = 3,25 quadros/s. Uma rajada de 50 quadros leva 15,4 s para drenar. Opções: fila de ≥ 50 quadros no nó; notificação de "pronto" ou créditos (janela) para o celular só enviar o que o nó aceita; armazenamento na tabela do nó (armazena e encaminha).

## Quiz

1. f = 2402 + 2k MHz.
2. t(L) = 8·(10 + L) µs.
3. MTU − 3.
4. 236,7 kbit/s sem e 790,9 kbit/s com extensão, uma troca sem intervalo.
5. (latência + 1) × intervalo.
6. A indicação exige confirmação ATT; a notificação não.
7. Evita colisão com UUIDs atribuídos e permite identificar o seu serviço.
8. Autenticação e confidencialidade da aplicação: precisam ser feitas na aplicação.

**Reconstrução.** Hierarquia: um serviço (UUID de 128 bits) com TX (escrita), RX (notificação, CCCD) e STATUS (leitura). MTU mínima 131; com extensão de comprimento 1 pacote de enlace de 135 bytes; sem extensão ⌈135/27⌉ = 5 pacotes.
