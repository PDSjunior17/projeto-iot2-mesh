# Redes IP, HTTP e túneis da Cloudflare

## Objetivos e critério de domínio

Ao terminar, sem consultar, você consegue:

1. Descrever as camadas de rede (enlace, IP, transporte, aplicação) e o caminho de uma requisição HTTP, do DNS ao servidor.
2. Fazer contas de **endereçamento IP**: máscaras, prefixos CIDR, número de hosts, sub-redes e faixas privadas e de NAT de operadora (CGNAT).
3. Explicar por que um servidor atrás de **NAT** não é alcançável de fora e como um **túnel de saída** resolve isso.
4. Calcular **produto banda-atraso**, tempo de transferência e a vazão do TCP pela fórmula de Mathis.
5. Ler e escrever requisições HTTP à mão (métodos, cabeçalhos, códigos, `Content-Length`) e depurar com `curl`.
6. Configurar e operar um túnel (rápido e nomeado), saber seus limites e planejar a descoberta de endereço quando ele muda.

Critério: 70% dos problemas A e B; projeto com serviço acessível de fora da sua rede por túnel e medição de vazão.

## Pré-requisitos e diagnóstico

Módulos 10, 11 e 12.

1. Quantos bits tem um endereço IPv4 e quantos endereços existem?
2. O que é uma porta e para que serve?
3. O que o DNS faz?
4. O que é um *firewall*?
5. Qual a relação entre MB/s e Mbit/s?

## Leituras-fonte

- {{ref:rfc9110|HTTP: métodos, códigos de estado, cabeçalhos, `Content-Length`}}
- {{ref:rfc1035|DNS: formato e TTL}}, {{ref:rfc4632|CIDR}}, {{ref:rfc1918|endereços privados}}, {{ref:rfc6598|espaço de endereços compartilhados (CGNAT)}}
- {{ref:cftunnel|Cloudflare Tunnel}}, {{ref:cfquick|túneis rápidos}}
- {{ref:tailscale|alternativa de rede privada}}, {{ref:ngrok|alternativa de túnel}}

## Derivação guiada

**Premissas:** o caminho IP é de melhor esforço (pode perder, atrasar, reordenar); o TCP oferece fluxo confiável por retransmissão; o NAT traduz endereços privados para um público. **[modelo]**

### D1. Endereços, máscaras e CIDR

**Passos demonstrados.** Um endereço IPv4 tem 32 bits. Um prefixo `/n` fixa os n primeiros bits (rede) e deixa 32 − n para hosts. O número de endereços é 2^(32−n); os utilizáveis são 2^(32−n) − 2 (menos rede e difusão). Exemplo: `192.168.10.0/26` tem 2⁶ = 64 endereços, 62 de hosts, difusão em `192.168.10.63`, máscara `255.255.255.192`. Faixas privadas (RFC 1918): `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`. A faixa `100.64.0.0/10` é reservada ao NAT de operadora (CGNAT, RFC 6598).

**Lacunas:**
- (a) Quantos endereços tem `100.64.0.0/10`? E `10.0.0.0/8`?
- (b) Divida `192.168.10.0/24` em 4 sub-redes iguais; escreva o prefixo, a faixa de hosts e a difusão de cada uma.
- (c) Como saber se dois endereços estão na mesma sub-rede por **operação E bit a bit** com a máscara?
- (d) Como detectar CGNAT: o IP "de saída" que um serviço externo vê é diferente do que o seu roteador mostra, e o do roteador cai em `100.64.0.0/10`. O que isso impede (redirecionar portas)?

### D2. NAT e por que o túnel funciona

**Passos demonstrados.** Um NAT mantém uma tabela (IP privado, porta) → (IP público, porta). Conexões de **dentro para fora** criam entradas; conexões de **fora para dentro** não têm entrada e são descartadas. Um **túnel de saída** (como o `cloudflared`) abre uma conexão de saída até a borda do provedor e a mantém; quando alguém acessa o endereço público, a borda envia a requisição **por essa conexão já aberta**, de volta ao serviço local. O NAT não bloqueia porque a conexão foi iniciada de dentro.

**Lacunas:**
- (a) Desenhe o fluxo de uma requisição: navegador → DNS → borda da Cloudflare → túnel → `cloudflared` → serviço local. Em que ponto o TLS termina?
- (b) Compare três formas de expor um serviço: redirecionar porta no roteador, DDNS (nome dinâmico) e túnel. Que condições cada uma exige (IP público, controle do roteador, conta) e que riscos traz?
- (c) Por que o endereço de um **túnel rápido** muda quando o contêiner reinicia e o que isso exige do cliente? (veja a descoberta por mensagem retida, módulo 10)
- (d) O que o provedor do túnel enxerga do tráfego (se o TLS termina na borda)? O que muda se o conteúdo já vem cifrado de ponta a ponta (módulos 9 e 14)?

### D3. DNS

**Passos demonstrados.** O cliente pergunta a um resolvedor, que consulta recursivamente raiz → TLD → servidor autoritativo e guarda a resposta pelo **TTL** (segundos). Registros: A (IPv4), AAAA (IPv6), CNAME (apelido), TXT, MX.

**Lacunas:**
- (a) Se o TTL é 300 s e você troca o endereço, por quanto tempo clientes antigos ainda podem usar o antigo?
- (b) Por que um nome em um túnel nomeado (CNAME para a borda) não muda quando o endereço do túnel muda?
- (c) Qual a diferença entre um resolvedor recursivo e um servidor autoritativo?

### D4. Transporte e desempenho

**Passos demonstrados.** O **produto banda-atraso** (BDP) é o volume em voo necessário para encher o canal: BDP = banda × RTT. A vazão do TCP em regime de perda aleatória p é aproximada por Mathis et al. (1997): **[modelo]**

```text
vazão ≈ (MSS / RTT) · (C / √p),   C ≈ 1,22
```

**Lacunas:**
- (a) Para banda 35 Mbit/s e RTT 80 ms, calcule o BDP em kB e compare com a janela de 64 kB sem escala.
- (b) Aplique Mathis para MSS = 1 460 bytes, RTT = 50 ms e 80 ms, p = 10⁻⁴; e para p = 10⁻². Comente.
- (c) Calcule o tempo para enviar 200 MiB a 10 Mbit/s, e a que vazão o envio levou ≈ 47,5 s (valor medido em um teste de bancada com túnel rápido).
- (d) Por que o TCP começa devagar (partida lenta) e o que isso faz com arquivos pequenos?

### D5. HTTP

**Passos demonstrados.** Uma requisição tem linha inicial (`POST /arquivos HTTP/1.1`), cabeçalhos (`Host`, `Authorization`, `Content-Length`, `Content-Type`), linha em branco e corpo. A resposta tem código (200 OK, 201 Criado, 400, 401, 404, 411 Comprimento exigido, 413 Corpo grande demais, 502/504 falha do intermediário) e cabeçalhos. `Content-Length` informa o tamanho do corpo; sem ele, o corpo pode vir em pedaços (`Transfer-Encoding: chunked`).

**Lacunas:**
- (a) Escreva à mão a requisição para enviar 5 bytes com um *token* de portador e a resposta esperada de sucesso.
- (b) Por que o servidor deve checar `Content-Length` **antes** de ler o corpo, e que código retorna se for grande demais? Relacione com o limite de 200 MB do servidor de arquivos.
- (c) Por que `Authorization: Bearer …` só é seguro sobre TLS?
- (d) Diferencie `GET` (idempotente e seguro) de `POST`, e por que isso importa para repetir requisições após falhas.
- (e) Como proteger o servidor contra corpos gigantes e contra clientes lentos (limites de tamanho e de tempo)?

### D6. Segurança de um serviço exposto

**Lacunas:**
- (a) Liste ameaças a um serviço de upload público: enchimento de disco, abuso por qualquer um, varredura de endereços, ataques de força bruta ao token.
- (b) Mitigações: autenticação, limite de tamanho, limite de taxa, retenção, monitoramento e isolamento (contêiner sem privilégio).
- (c) O que uma camada de acesso do provedor (por exemplo, política de acesso por identidade) acrescenta e o que complica para um aplicativo móvel?

## Perguntas de reflexão

1. Por que o IPv4 acabou e que papel o NAT teve? O que muda com o IPv6?
2. Autoexplicação: por que uma conexão iniciada de dentro atravessa o NAT, mas uma iniciada de fora não?
3. Por que 200 MB demora mais que a conta banda/tamanho no início da conexão?
4. O que significa "o túnel é um ponto único de falha" e como mitigar (vários conectores, endereço de recuo)?
5. Autoexplicação: por que um túnel rápido é adequado a testes e não a produção?
6. Que informações um intermediário de TLS vê, e como a cifra no cliente as protege?
7. Por que `curl -v` é a ferramenta mais útil para depurar HTTP?
8. Em que casos uma VPN de malha (como WireGuard ou Tailscale) é melhor que um túnel público?

## Exemplo resolvido

**Tarefa:** diagnosticar por que o upload de 200 MB falha com "413" em um servidor atrás de túnel.

1. `curl -v -X POST --data-binary @arquivo https://<endereço>/arquivos` mostra a requisição, o `Content-Length: 209715200` e a resposta `413`.
2. O corpo da resposta (`arquivo maior que N bytes`) vem do **servidor de aplicação**, não do túnel: o intermediário não rejeitou, o limite configurado é menor que o arquivo.
3. Calcule: 200 MiB = 209 715 200 bytes; o limite deve ser ≥ esse valor mais o *overhead* da cifra (16 bytes).
4. Aumente o limite e repita; confirme `201`.

**Comentário.** Medido em bancada (túnel rápido, notebook em rede doméstica): 200 MB em ≈ 47,5 s para subir (≈ 35 Mbit/s) e ≈ 34 s para baixar (≈ 49 Mbit/s). Valores dependem da rede; servem de ordem de grandeza.

## Problemas

**Nível A (moderado)**

- **A1** [GUIADO] Calcule rede, difusão, máscara e hosts de `172.16.5.130/27`. Está `172.16.5.140` na mesma sub-rede?
- **A2** [GUIADO] Calcule o BDP para 100 Mbit/s e RTT 20 ms, e para 5 Mbit/s e RTT 300 ms.
- **A3** [GUIADO] Calcule o tempo de upload de 50 MiB a 8 Mbit/s e a 80 Mbit/s.
- **A4** [GUIADO] **Intercalado (módulo 10):** um aplicativo conecta ao MQTT 5 vezes ao dia e baixa 100 bytes retidos. Compare o tráfego com uma consulta HTTP periódica a cada 5 minutos.

**Nível B (difícil)**

- **B1** [EXPLORADOR] Escreva um servidor HTTP mínimo (qualquer linguagem) que aceita `POST`, valida `Content-Length` e token, recusa o excesso com o código correto e responde `201`. Teste com `curl` e com um corpo maior que o limite.
- **B2** [EXPLORADOR] **Intercalado (módulo 12):** coloque o servidor em um contêiner e exponha-o por um túnel rápido. Documente o endereço, descubra-o por script (a `cloudflared` publica o nome no próprio processo) e escreva o que deve ser feito quando o endereço muda.
- **B3** [SEM CONSULTA] Explique por que um IP "100.64.x.x" no seu roteador indica que não adianta redirecionar portas.

**Nível C (desafio)**

- **C1** Compare, em uma tabela de decisão, túnel rápido, túnel nomeado, DDNS com redirecionamento de portas, VPN de malha e *relay* alugado (VPS pequeno) para um projeto universitário de custo zero: custo, esforço, estabilidade do endereço, limites de banda, riscos.
- **C2** **Intercalado (módulo 11):** o provedor termina o TLS e vê o tráfego em claro. Mostre que, se o aplicativo cifra o arquivo antes do envio (módulo 9), o provedor vê só bytes cifrados e o tamanho; liste o que ainda vaza.

## Simulador (especificação)

**Pergunta:** quanto tempo leva uma transferência em função de banda, RTT, perda e partida lenta?

**Modelo.** Simulação do TCP simplificada em tempo discreto por RTT: janela de congestionamento com partida lenta (dobra por RTT até o limiar) e crescimento aditivo; perda aleatória de pacotes com probabilidade p reduz a janela à metade; limite da banda do enlace.

**Hipóteses:** uma conexão; sem filas compartilhadas; MSS fixo.

**Parâmetros:** banda, RTT, p, tamanho do arquivo, MSS.

**Saídas:** tempo total, vazão média, evolução da janela.

**Testes de validação obrigatórios:**
1. Sem perda e com janela grande, o tempo ≈ tamanho/banda + RTT·(partida lenta).
2. Com p = 0, a vazão tende à banda do enlace.
3. A vazão média com perda concorda com Mathis dentro de uma margem (±30%) para p entre 10⁻⁴ e 10⁻².
4. Arquivos pequenos (< 100 kB) são dominados pelo RTT, não pela banda.
5. O resultado é determinístico com semente fixa.

**Experimentos:** preveja o tempo de 200 MiB a 50 Mbit/s e RTT 80 ms com p = 10⁻⁴ (Mathis); depois simule.

**Limitações:** não modela filas, ECN nem variantes (CUBIC, BBR).

## Projeto

**Modo:** [EXPLORADOR].

**Objetivo:** expor o serviço de arquivos do módulo 12 pela internet por túnel, medir desempenho e documentar a operação.

**Restrições:** sem abrir portas no roteador; só o serviço de arquivos acessível; token obrigatório; limites de tamanho.

**Critérios de aceitação:**
1. O serviço responde `200` em `/saude` por HTTPS, de uma rede diferente (por exemplo, o celular em dados móveis).
2. Um arquivo de 50 MB sobe e desce com hash igual; o tempo medido concorda com a conta do D4 (±30%).
3. Sem token, a resposta é `401`; com corpo acima do limite, `413`.
4. Ao reiniciar o túnel, o novo endereço é descoberto por script e a sua documentação diz como o cliente é informado.
5. Um relatório de uma página lista as ameaças e as mitigações do D6.

**Marcos:** M1 serviço local; M2 túnel; M3 testes de erro; M4 medição; M5 relatório.

**Limite de tempo por bloqueio:** 45 minutos.

**Escada de dicas:** (1) `curl -v`; (2) os logs do túnel mostram a conexão com a borda; (3) mude uma variável por vez.

**Riscos e segurança:** não publique segredos; use um servidor sem privilégios; remova o túnel ao terminar o teste.

**Debrief:** o que o túnel acrescentou de latência? O que você faria para endereço fixo?

## Projetos semelhantes com outras tecnologias ou abordagens

| Projeto | O que faz diferente | O que aprender | Exercício comparativo |
|---|---|---|---|
| {{ref:tailscale|Tailscale e WireGuard}} | rede privada entre seus dispositivos, sem expor serviço à internet pública | segurança por não expor; custo: cada cliente precisa do software | [EXPLORADOR] descreva o que mudaria para o aplicativo do celular |
| {{ref:ngrok|ngrok}} | túnel como serviço, com domínio estático em alguns planos | modelo comercial de túnel com limites de uso | [SEM CONSULTA] liste os limites que o tornam impróprio para arquivos de 200 MB (confira a página de limites) |
| DDNS com redirecionamento de portas | nome fixo para um IP residencial dinâmico | depende de IP público e de controle do roteador | [EXPLORADOR] verifique se a sua rede tem IP público |
| VPS pequeno com proxy reverso | servidor alugado com IP fixo | endereço estável ao custo de manter um servidor | [EXPLORADOR] estime o custo anual e as responsabilidades |

## Verificação sem consulta

**Quiz:**

1. Quantos hosts tem um `/26`?
2. O que é CGNAT e que faixa usa?
3. Por que o túnel atravessa o NAT?
4. O que é BDP e a fórmula de Mathis?
5. Quais códigos HTTP indicam 401, 411 e 413?
6. Por que `Bearer` exige TLS?
7. O que o TTL do DNS controla?
8. Por que o endereço do túnel rápido muda?

**Tarefa de reconstrução:** sem consultar, desenhe o caminho de uma requisição do celular em dados móveis até o serviço local atrás de um túnel e marque onde há TLS e onde há DNS.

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
    A1: use os 5 últimos bits do último byte. A3: tempo = bits/banda. B3: o NAT da operadora fica entre você e a internet. C1: critérios por coluna.

!!! dica2 "Nível 2: estratégia"
    A1: tamanho do bloco = 2^(32−27) = 32. B1: leia `Content-Length` antes do corpo. C2: o que o provedor vê: tamanho, horário, endereços.

!!! dica3 "Nível 3: primeiro passo"
    A1: 130 ÷ 32 = 4, resto 2: o bloco começa em 128. A3: 50·1 048 576·8 bits.

## Referências

- {{ref:rfc9110}}
- {{ref:rfc1035}}
- {{ref:rfc4632}}
- {{ref:rfc1918}}
- {{ref:rfc6598}}
- {{ref:cftunnel}}
- {{ref:cfquick}}
- {{ref:tailscale}}
- {{ref:ngrok}}
- {{ref:wireguard}}
