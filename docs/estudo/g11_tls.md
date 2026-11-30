# Gabarito do módulo 11: TLS e certificados

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare. Os vetores e as medições foram recalculados por programa na construção do livro.

## Derivação guiada

**D1.**
(a) HMAC-SHA256(chave "key", mensagem "The quick brown fox jumps over the lazy dog") = `f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8` (a implementação manual do D1 e a biblioteca coincidem).
(b) PRK = `077709362c2e32df0ddc3f0dc47bba6390b6c73bb50f9c3122ec844ad7c2b3e5`; OKM (42 bytes) = `3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865`.
(c) Em hashes iterativos (SHA-256), H(K ‖ m) permite a extensão de comprimento: quem conhece H(K ‖ m) calcula H(K ‖ m ‖ preenchimento ‖ x) sem K. A construção aninhada trava a saída interna sob uma segunda aplicação com outra chave derivada.
(d) *Extract* concentra a entropia de um material não uniforme (como o segredo DH) em uma chave pseudoaleatória uniforme; *Expand* deriva várias chaves independentes por rótulo.

**D2.**
(a) RTT = 80 ms: TCP 80 ms + TLS 80 ms = **160 ms** até o cliente enviar o CONNECT do MQTT; o CONNACK chega em 240 ms. Se o cliente espera o CONNACK para publicar: **240 ms** para a primeira publicação; com *pipelining* (publicar logo após o CONNECT), 160 ms.
(b) Chaves efêmeras: sigilo futuro. Certificado: liga a chave pública a um nome. Assinatura: prova que o servidor possui a chave privada e que ela cobre a transcrição. *Finished*: MAC sobre toda a conversa; detecta alterações de opções negociadas.
(c) No TLS 1.3 as chaves de handshake saem do DH logo após o ServerHello, então o resto do handshake, inclusive o certificado, já vai cifrado; no 1.2 o certificado vai em claro (revela a identidade).
(d) Segredo inicial → segredo de handshake (com o DH) → segredos de tráfego de handshake do cliente e do servidor → segredo mestre → segredos de tráfego de aplicação do cliente e do servidor. De cada segredo saem uma chave e um IV por HKDF-Expand-Label.

**D3.**
(a) Com relógio em 1970 a hora atual fica **antes** de `notBefore` e o certificado é "ainda não válido"; com 2050, **depois** de `notAfter` e é "expirado". A validação depende de comparar horas.
(b) De 18/11/2026 a 15/01/2038 faltam **≈ 11,2 anos**. O `time_t` de 32 bits com sinal estoura em **19/01/2038, 03:14:07 UTC**, 3 dias depois da raiz expirar. Sistemas com esse tipo não representam datas posteriores; certificados com validade depois de 2038 já falham ao serem lidos.
(c) Qualquer intermediário se passa pelo servidor: leitura e alteração de tudo, roubo de usuário e senha.
(d) (1) Lista pública: sobrevive a renovações e troca de autoridade, mas exige um repositório grande no dispositivo. (2) Raiz fixada: sobrevive às renovações da folha; quebra se a autoridade mudar de raiz. (3) Folha fixada: quebra a cada renovação do certificado do servidor.
(e) Para um servidor público medido (example.com): 1 002 + 742 + 824 + 1 090 = **3 658 bytes**.

**D4.**
(a) Registro = 154 + 22 = **176 bytes**; eficiência = 154/(176 + 40) = **71%**.
(b) O número de sequência entra no nonce e na tag: um registro repetido ou reordenado é decifrado com o nonce errado e falha na autenticação.
(c) Dois buffers de 16 KiB (entrada e saída) = 32 KiB, mais estado, certificados e a pilha: uma ordem de grandeza de dezenas de KB por sessão (ordem de grandeza, valor da biblioteca: confira). A extensão de tamanho máximo de fragmento permite buffers menores.

**D5.**
(a) Obter a hora por NTP (UDP) antes de abrir o TLS; sem hora válida o certificado parece "ainda não válido" e muitas bibliotecas mostram apenas uma falha genérica de *handshake*.
(b) Na flash junto do programa: seguro, mas exige regravar para trocar. Em arquivo no sistema de arquivos ou no cartão: mais fácil de atualizar, porém exige proteger o arquivo.
(c) Raiz fixada: a renovação da folha não quebra; trocar a raiz (a autoridade muda) quebra.
(d) O servidor autentica o dispositivo por certificado do cliente; vale quando cada dispositivo precisa de identidade criptográfica própria e revogável.

## Reflexão (referência)

1. Sem autenticar o servidor, o atacante estabelece um canal cifrado com o cliente e outro com o servidor e lê tudo no meio.
2. Para amarrar a assinatura a *esta* conversa: reaproveitar a assinatura em outra seria impossível.
3. O TLS protege o trecho entre os dois extremos do TLS (o broker lê o conteúdo); a ponta a ponta protege entre os usuários. O TLS falha se o broker for malicioso; a ponta a ponta não esconde metadados.
4. O protótipo "inseguro" vai para produção por esquecimento e vira um MITM possível.
5. Vida curta reduz a janela de uso de uma chave vazada; a automação (ACME) remove o custo manual.
6. A revogação exige consultar listas ou serviços online, o que um dispositivo pequeno e offline raramente faz.
7. Eram vulneráveis ou difíceis de implementar com segurança.
8. Endereços IP, o tamanho e o momento dos registros, e (sem ECH) o nome do servidor no SNI.

## Problemas

**A1.** `f7bc83f4…3cd8`, como em D1(a).

**A2.** Eficiência = 154/216 = **71,3%**. RTT = 40 ms: CONNACK em 3·40 = **120 ms** (80 ms se publicar logo após o CONNECT). RTT = 300 ms: **900 ms** (600 ms).

**A3.** Exemplo: DigiCert Global Root G2: emitente e titular iguais; válido de 01/08/2013 a 15/01/2038; SHA-256 `CB:3C:CB:B7:60:31:E5:E0:13:8F:8D:D3:9A:23:F9:DE:47:FF:C3:5E:43:C1:14:4C:EA:27:D4:6A:5A:B1:CB:5F` (conferido no sistema usado na construção; o seu pode ter outra versão).

**A4.** 2³¹ − 1 s após 1970 = **19/01/2038 03:14:07 UTC**. Datas posteriores viram números negativos; validar certificados que expiram depois dessa data falha ou dá resultado errado.

**B1.** Pseudocódigo: para i de folha até a raiz: verificar assinatura(cert[i], chave(cert[i+1])); verificar `notBefore ≤ agora ≤ notAfter`; para a folha, o nome em SAN; para os intermediários, `CA = verdadeiro`; no fim, o emissor da última está nas âncoras. Três testes: válida (aceita), expirada (rejeita por validade), nome errado (rejeita por nome).

**B2.** Relógio errado: "certificate is not yet valid" (ou "expired"). Âncora ausente: "unable to get local issuer certificate" (OpenSSL) ou falha de verificação genérica. Nome diferente: "Hostname mismatch". As mensagens variam por biblioteca; diagnostique conferindo hora, âncora instalada e o nome de conexão.

**B3.** 200·1 024/16 = **12 800 registros**; sobrecarga 12 800·22 = 281 600 bytes ≈ **275 KiB** (0,14% de 200 MiB).

**C1.** Resposta aberta: raiz fixada em arquivo atualizável por um canal autenticado; plano para a mudança de raiz (carregar duas raízes durante a transição); teste na bancada com um servidor de teste de certificado autoassinado (deve ser rejeitado) e com o relógio errado.

**C2.** TLS: identidade por certificados e autoridades, custo de ≈ 4 a 5 kB de handshake e 2 RTT; Noise: identidade por chave estática conhecida, handshake de poucas centenas de bytes e 1 RTT; cada um tem trade-offs de infraestrutura de confiança.

## Quiz

1. HMAC(K, m) = H((K′ ⊕ opad) ‖ H((K′ ⊕ ipad) ‖ m)).
2. Extrair (PRK = HMAC(sal, IKM)) e expandir (T(i)).
3. ClientHello, ServerHello, certificado + assinatura + Finished do servidor, Finished do cliente, dados.
4. Assinaturas, validade, nome, permissão de emissão, âncora.
5. 22 bytes.
6. 2 RTT (TCP + TLS) até o primeiro dado do cliente.
7. A validade do certificado depende da hora atual.
8. Lista pública, raiz fixada, folha fixada.

**Reconstrução.** RTT = 100 ms: t = 0 SYN; t = 100 SYN-ACK; t = 100 ClientHello (cliente envia); t = 200 recebe ServerHello e tudo; envia Finished e já pode enviar dados em t = 200.
