# TLS e certificados: canal seguro e confiança

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Dizer o que o TLS garante (autenticação do servidor, confidencialidade, integridade) e o que não garante.
2. Calcular HMAC e HKDF e explicar como o TLS 1.3 deriva as chaves do segredo de Diffie-Hellman.
3. Descrever o *handshake* do TLS 1.3 e calcular o tempo até a primeira mensagem de aplicação a partir do RTT.
4. Explicar a **validação de cadeia de certificados** (assinaturas, validade no tempo, nomes, âncora de confiança) e por que um dispositivo precisa de **relógio correto**.
5. Usar o OpenSSL para inspecionar certificados e conexões, e instalar uma âncora de confiança em um dispositivo.
6. Avaliar o custo em bytes, em RAM e em tempo do TLS em um microcontrolador e decidir entre autoridade, fixação e certificado próprio.

Critério: 70% dos problemas A e B; projeto com verificação correta e três falhas provocadas e diagnosticadas.

## Pré-requisitos e diagnóstico

Módulos 9 e 10; redes básicas (apêndice D).

1. O que é uma função de hash e o que é um MAC?
2. O que é uma assinatura digital e quem a cria e verifica?
3. O que significa "o relógio do dispositivo está errado"?
4. O que um aperto de mão (*handshake*) acrescenta de latência?
5. Qual a diferença entre cifrar e autenticar?

## Leituras-fonte

- {{ref:rfc8446|seções 1, 2, 4 (handshake), 5 (registros), 7.1 (escalonamento de chaves)}}
- {{ref:rfc5280|seção 6: validação de caminho de certificação}}
- {{ref:rfc2104|HMAC}}, {{ref:rfc5869|HKDF}}
- {{ref:openssl_sclient|comando para inspecionar conexões TLS}}
- {{ref:mbedtls|biblioteca TLS usada em microcontroladores}}, {{ref:letsencrypt|autoridade gratuita e automação}}

## Derivação guiada

**Premissas:** o adversário controla a rede mas não as chaves privadas; as primitivas (X25519, AEAD, SHA-2) são seguras; o relógio do verificador está correto dentro de uma tolerância. **[modelo]**

### D1. HMAC e HKDF

**Passos demonstrados.** O HMAC com hash H, bloco B (64 bytes para SHA-256) e chave K:

```text
HMAC(K, m) = H( (K' ⊕ opad) ‖ H( (K' ⊕ ipad) ‖ m ) )
```

em que K' é K completada com zeros até B bytes (ou o hash de K, se maior), ipad = 0x36 repetido, opad = 0x5C repetido. O HKDF tem duas etapas: **extrair** PRK = HMAC(sal, IKM) e **expandir** T(1) = HMAC(PRK, info ‖ 0x01), T(i) = HMAC(PRK, T(i−1) ‖ info ‖ i), concatenando até L bytes.

**Lacunas:**
- (a) Calcule HMAC-SHA256 com chave "key" e mensagem "The quick brown fox jumps over the lazy dog" por programa seu **sem** a função pronta de HMAC e confira com a biblioteca. (valor de conferência no gabarito)
- (b) Reproduza o caso de teste 1 da RFC 5869 (IKM = 22 bytes 0x0b; sal = 00..0c; info = f0..f9; L = 42).
- (c) Por que usar duas aplicações do hash (e não H(K ‖ m)) contra a extensão de comprimento (módulo 9)?
- (d) Por que separar "extrair" de "expandir": o que cada etapa garante (concentrar entropia; derivar várias chaves)?

### D2. O handshake do TLS 1.3

**Passos demonstrados.**
1. *ClientHello*: o cliente envia versões, conjuntos de cifras e uma **parte da chave** (*key share*, por exemplo, uma chave pública X25519) e o nome do servidor (SNI).
2. *ServerHello*: o servidor escolhe a cifra e envia a sua parte da chave. Os dois calculam o segredo DH (módulo 9) e, a partir daqui, **tudo é cifrado**.
3. O servidor envia seu **certificado**, uma **assinatura** (*CertificateVerify*) sobre a transcrição e um MAC (*Finished*).
4. O cliente verifica (D3), envia o seu *Finished* e passa a enviar dados.

Com 1 viagem de ida e volta (RTT) para o TLS, e 1 RTT para o TCP, os primeiros dados de aplicação do cliente partem após **2 RTT**.

**Lacunas:**
- (a) Para RTT = 80 ms, quanto tempo até o cliente poder enviar o primeiro PUBLISH (TCP + TLS 1.3 + CONNECT/CONNACK do MQTT)?
- (b) Qual o papel de cada elemento: chaves efêmeras (sigilo futuro), certificado (identidade), assinatura (prova de posse da chave privada), *Finished* (integridade da conversa e das opções negociadas)?
- (c) Por que o TLS 1.3 cifra o certificado, e o TLS 1.2 não?
- (d) Esboce o escalonamento de chaves: `segredo_handshake = HKDF-Extract(derivado, segredo_DH)`; `traffic_secret = HKDF-Expand-Label(segredo, rótulo, hash(transcrição), tamanho)`; liste que chaves saem de cada um (cliente e servidor, handshake e aplicação).

### D3. Certificados e validação de cadeia

**Passos demonstrados.** Um certificado X.509 liga um **nome** (ou nomes) a uma **chave pública**, com **período de validade** (`notBefore`, `notAfter`), assinado por um **emissor**. Uma **cadeia** vai do certificado do servidor (folha), passa por intermediários e termina em uma **âncora de confiança** (certificado raiz instalado no dispositivo).

**Algoritmo (simplificado):**
1. Para cada certificado da cadeia, verifique a assinatura com a chave do emissor.
2. Verifique que a hora atual está em [notBefore, notAfter] em todos.
3. Verifique que o nome do servidor consta no certificado folha (SAN).
4. Verifique que os emissores intermediários têm permissão de emitir (restrições básicas).
5. Verifique que o último emissor é uma âncora de confiança.
6. (Opcional) verifique a revogação.

**Lacunas:**
- (a) Explique por que a hora do dispositivo entra na validação. O que acontece com `notBefore` se o relógio marca 1970? E com `notAfter` se marca 2050?
- (b) Para a raiz "DigiCert Global Root G2" (válida até 15/01/2038), quantos anos restam a partir de hoje, e que relação há com o limite de 2038 dos inteiros de 32 bits com sinal (`time_t`)?
- (c) Que ataques se tornam possíveis se o cliente **não verifica** o certificado (modo "inseguro")?
- (d) Compare três estratégias de confiança para um dispositivo: (1) lista de autoridades públicas, (2) **fixar** a raiz de uma autoridade específica, (3) fixar o certificado do servidor. Que acontece quando o servidor renova o certificado em cada uma?
- (e) Qual o custo em bytes da cadeia? (medição no gabarito)

### D4. O registro e o custo

**Passos demonstrados.** Os dados de aplicação vão em **registros**: cabeçalho de 5 bytes, conteúdo, 1 byte de tipo interno e uma tag de 16 bytes (AEAD). Sobrecarga: 5 + 1 + 16 = **22 bytes** por registro. O nonce de cada registro é o IV de 12 bytes combinado por XOR com o número de sequência de 64 bits, que sobe a cada registro: nonces nunca se repetem na conexão.

**Lacunas:**
- (a) Para o PUBLISH de 154 bytes do módulo 10, qual o tamanho do registro e a eficiência (carga MQTT/total TLS + TCP/IP)?
- (b) Por que o número de sequência implícito protege contra repetição e reordenação de registros?
- (c) Estime a RAM de uma sessão TLS em um microcontrolador, sabendo que o tamanho máximo de registro é 16 384 bytes e que há buffers de entrada e saída. Por que bibliotecas permitem reduzir o tamanho máximo de fragmento?

### D5. Desafios práticos em dispositivos

**Lacunas:**
- (a) O dispositivo sem bateria de relógio liga com a hora errada. Como obter a hora (NTP) **antes** do TLS, e como a primeira conexão pode falhar sem aviso claro?
- (b) Onde guardar a âncora de confiança: na flash do programa, em um arquivo no sistema de arquivos, no cartão? Compare atualizar o programa contra trocar um arquivo.
- (c) Quando o certificado do servidor muda, o que quebra e o que não quebra com a raiz fixada?
- (d) O que são certificados de **cliente** (TLS mútuo) e quando valeriam a pena?

## Perguntas de reflexão

1. Por que um canal cifrado sem autenticação do servidor não impede o homem no meio?
2. Autoexplicação: por que a assinatura do *CertificateVerify* é sobre a transcrição do handshake?
3. Por que o TLS é a segurança do **trecho**, e a criptografia de ponta a ponta do módulo 9 a da **conversa**? Dê um exemplo em que cada uma falha.
4. Por que "aceitar qualquer certificado" em um protótipo é perigoso se chega à produção?
5. Autoexplicação: por que reduzir a vida útil dos certificados (por exemplo, 90 dias) melhora a segurança, e como a automação (ACME) viabiliza isso?
6. O que é a lista de revogação e por que ela é difícil em dispositivos pequenos?
7. Por que o TLS 1.3 removeu cifras antigas (RC4, CBC, trocas estáticas)?
8. Quais informações um observador da rede ainda vê em uma conexão TLS 1.3?

## Exemplo resolvido

**Tarefa:** inspecionar uma conexão e a cadeia de um servidor público, e calcular seu custo de bytes.

```bash
echo | openssl s_client -connect example.com:443 -servername example.com -showcerts
```

1. A saída mostra o protocolo (TLS 1.3), a cifra, a verificação (`Verification: OK`) e a cadeia.
2. Medido em 18/11/2026 neste servidor: 4 certificados com 1 002, 742, 824 e 1 090 bytes: **3 658 bytes** de cadeia.
3. Mais o ClientHello (centenas de bytes), ServerHello, assinatura e *Finished*: cerca de **4 a 5 kB** em um handshake completo.
4. Em um enlace de 100 kbit/s isso são 0,3 a 0,4 s só de bytes, além de 2 RTT.

**Comentário.** Com a raiz **fixada** no dispositivo, o servidor ainda envia a cadeia inteira, mas o dispositivo só precisa validar até a âncora: a memória e o tempo de CPU dependem do tamanho da cadeia e do algoritmo de assinatura.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule HMAC-SHA256 manualmente (D1) e confira o valor do gabarito.
- **A2** [GUIADO] Calcule a eficiência de um PUBLISH de 154 bytes em TLS + TCP/IP, e o tempo até a primeira publicação com RTT = 40 ms e 300 ms.
- **A3** [GUIADO] Use `openssl x509 -noout -subject -issuer -dates -fingerprint -sha256` em um certificado raiz do seu sistema e anote validade e impressão digital.
- **A4** [GUIADO] **Intercalado (módulo 3):** o Unix tem `time_t` de 32 bits com sinal em alguns sistemas embarcados. Calcule a data em que ele estoura e diga o que isso faz com a validação de certificados que expiram depois.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Escreva em pseudocódigo (ou em uma linguagem) o algoritmo de validação de cadeia do D3, e depois teste com três cadeias: válida, expirada e com nome errado.
- **B2** [EXPLORADOR] **Intercalado (módulo 10):** provoque três falhas em um cliente MQTT sobre TLS (relógio errado, âncora ausente, nome do servidor diferente do certificado) e registre a mensagem de erro de cada uma e como diagnosticá-las.
- **B3** [SEM CONSULTA] Calcule o número de registros TLS e a sobrecarga para um arquivo de 200 MB enviado por HTTPS com registros de 16 KiB.

**Nível C (desafio)**

- **C1** Projete a política de confiança de uma frota de 50 dispositivos que se conectam a um *broker* gerenciado: onde fica a raiz, como ela é atualizada, o que acontece se a autoridade trocar de raiz, e como provar na bancada que o dispositivo **rejeita** um servidor falso.
- **C2** **Intercalado (módulo 9):** compare o TLS 1.3 com um protocolo "Noise" (módulo 9) para a ponte nó–broker: o que cada um autentica, como cada um trata a identidade (certificado ou chave estática) e o custo de bytes de cada um.

## Simulador (especificação)

**Pergunta:** quando um cliente aceita ou rejeita uma conexão TLS, e quanto custa o *handshake*?

**Modelo.** Um verificador de cadeia (D3) sobre certificados sintéticos (nome, validade, emissor, "assinatura" simulada por hash com a chave do emissor), um cliente com relógio configurável e âncoras configuráveis, e um modelo de tempo e bytes do handshake (D2 e D4).

**Hipóteses:** assinaturas simuladas (não criptografia real); sem revogação.

**Parâmetros:** RTT, relógio do cliente, validades, âncoras, tamanho da cadeia, largura de banda.

**Saídas:** aceitou ou rejeitou, motivo, tempo até a primeira mensagem, bytes.

**Testes de validação obrigatórios:**
1. Cadeia correta é aceita.
2. Relógio antes de `notBefore` rejeita; depois de `notAfter` rejeita.
3. Nome errado rejeita; assinatura adulterada rejeita; âncora ausente rejeita.
4. O tempo até a primeira mensagem é 2 RTT + bytes/largura de banda.
5. Os valores de HMAC e HKDF do D1 batem com os vetores.

**Experimentos:** preveja o efeito de um relógio em 1970; simule. Varie o RTT de 20 ms a 1 s e trace o tempo até a primeira publicação.

**Limitações:** sem criptografia real nem revogação; não substitui ferramentas de teste de TLS reais.

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** conectar um programa ao *broker* MQTT por TLS **verificando** o servidor, e documentar as falhas típicas.

**Restrições:** nunca usar modo inseguro; a âncora de confiança é um arquivo que você baixa e confere (impressão digital) antes de instalar; sem copiar tutorial pronto.

**Critérios de aceitação:**
1. A conexão verificada funciona e a impressão digital da raiz foi conferida em uma fonte independente.
2. As três falhas do B2 foram reproduzidas, com mensagem de erro e solução.
3. Um servidor falso (um certificado autoassinado com o mesmo nome) é **rejeitado**.
4. O tempo medido até a primeira publicação concorda com 2 RTT + 1 RTT (MQTT) dentro de 25%.

**Marcos:** M1 conexão verificada; M2 três falhas; M3 servidor falso; M4 medição de tempo.

**Limite de tempo por bloqueio:** 45 minutos.

**Escada de dicas:** (1) `openssl s_client` mostra o que o servidor apresenta; (2) a data do sistema é a primeira suspeita; (3) o nome do servidor usado na conexão tem de casar com o certificado.

**Riscos e segurança:** nunca imprima chaves privadas; use certificados de teste.

**Debrief:** que falha foi mais difícil de diagnosticar e por quê?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:wireguard|WireGuard}} | túnel de rede com chaves estáticas e Noise, sem certificados nem autoridades | identidade por chave pública conhecida previamente | [EXPLORADOR] liste o que é preciso distribuir em cada modelo para 50 dispositivos |
| {{ref:noise|Noise Protocol Framework}} | apertos de mão mínimos entre pares que já conhecem as chaves | custo de bytes e de estado muito menor que o TLS | [EXPLORADOR] estime o tamanho de um handshake Noise XX |
| {{ref:letsencrypt|Let's Encrypt (ACME)}} | emissão automática e gratuita de certificados curtos | automação como política de segurança | [SEM CONSULTA] explique o que a vida curta do certificado resolve |
| Fixação de chave pública (*pinning*) | confia só em uma chave conhecida | segurança maior, com perigo de bloqueio na troca | [EXPLORADOR] projete a rotação de chaves sem perder acesso |

## Verificação sem consulta

**Quiz:**

1. Fórmula do HMAC e o papel de ipad e opad.
2. Etapas do HKDF.
3. Passos do handshake do TLS 1.3.
4. Algoritmo de validação de cadeia.
5. Sobrecarga de um registro TLS 1.3.
6. Tempo até a primeira mensagem de aplicação.
7. Por que o relógio importa?
8. Três estratégias de confiança.

**Tarefa de reconstrução:** com o texto fechado, desenhe a linha do tempo do handshake com RTT = 100 ms, indicando em que instante o cliente envia o primeiro dado.

## Registro

| Campo | Valor |
|---|---|
| Nível A: acertos / total | |
| Nível B: acertos / total | |
| Nível C: acertos / total | |
| Diagnóstico: acertos / 5 | |
| Tempo gasto (horas) | |
| Bloqueios principais | |
| Dívida cognitiva | |

Lembre-se do checklist de verificação humana da apresentação.

## Dicas em três níveis

!!! dica1 "Nível 1: conceito"
    A1: duas aplicações do hash. B1: uma validação por elo da cadeia. B2: cada falha tem uma causa e um sintoma. C1: quem confia em quem.

!!! dica2 "Nível 2: estratégia"
    A2: eficiência = carga / (carga + sobrecargas). A4: 2³¹ − 1 segundos desde 1970. B3: ⌈200 MiB / 16 KiB⌉ registros vezes 22 bytes.

!!! dica3 "Nível 3: primeiro passo"
    A1: K' = "key" completada com zeros até 64 bytes. B3: 200·1024/16 = 12 800 registros.

## Referências

- {{ref:rfc8446}}
- {{ref:rfc5280}}
- {{ref:rfc2104}}
- {{ref:rfc5869}}
- {{ref:openssl_sclient}}
- {{ref:mbedtls}}
- {{ref:letsencrypt}}
- {{ref:wireguard}}
- {{ref:noise}}
