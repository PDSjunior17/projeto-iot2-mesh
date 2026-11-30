# Gabarito do módulo 13: Redes IP, HTTP e túneis

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare. Os números foram recalculados por programa.

## Derivação guiada

**D1.**
(a) `100.64.0.0/10`: 2²² = **4 194 304** endereços. `10.0.0.0/8`: 2²⁴ = **16 777 216**.
(b) Sub-redes /26 de `192.168.10.0/24`: `.0–.63` (hosts .1–.62, difusão .63), `.64–.127` (hosts .65–.126, difusão .127), `.128–.191` (hosts .129–.190, difusão .191), `.192–.255` (hosts .193–.254, difusão .255).
(c) Dois endereços estão na mesma sub-rede se (IP₁ E máscara) = (IP₂ E máscara).
(d) Se o endereço de WAN do roteador está em `100.64.0.0/10` (ou é privado), existe um NAT da operadora entre você e a internet. Redirecionar portas no seu roteador não adianta: o NAT da operadora descarta o tráfego de entrada.

**D2.**
(a) Navegador → resolvedor DNS (nome → endereço da borda) → borda da Cloudflare → túnel (conexão de saída já aberta pelo `cloudflared`) → `cloudflared` → serviço local. O TLS do navegador termina **na borda**; o trecho borda–`cloudflared` usa a conexão do túnel (protegida pelo próprio túnel) e o último salto local costuma ser HTTP simples.
(b) Redirecionar porta: exige IP público e controle do roteador; expõe o seu IP. DDNS: nome que acompanha o IP dinâmico; exige redirecionar porta. Túnel: só exige uma conta (ou nada, no túnel rápido) e conexão de saída; não expõe o seu IP, mas depende do provedor.
(c) O túnel rápido recebe um nome aleatório a cada execução; reiniciar gera outro. O cliente precisa descobrir o novo endereço (digitando, ou por uma mensagem retida do MQTT).
(d) A borda vê o conteúdo HTTP em claro. Se o aplicativo cifra o arquivo antes do envio, o provedor vê só bytes cifrados, o tamanho e o horário.

**D3.**
(a) Até **300 s (5 min)**.
(b) O nome (CNAME) aponta para o identificador do túnel nomeado, que não muda quando o conector reinicia.
(c) O recursivo busca e guarda respostas para clientes; o autoritativo é a fonte oficial das respostas de uma zona.

**D4.**
(a) BDP = 35·10⁶·0,08/8 = **350 kB** (≈ 353 kB), muito maior que 64 kB: é preciso **escala de janela** para usar o canal.
(b) MSS = 1 460·8 bits; RTT = 50 ms, p = 10⁻⁴: **28,5 Mbit/s**; RTT = 80 ms: **17,8 Mbit/s**; p = 10⁻², RTT = 50 ms: **2,85 Mbit/s**. A perda pesa muito: 100× mais perda divide a vazão por 10.
(c) 200 MiB = 1 677 721 600 bits; a 10 Mbit/s: **167,8 s**. 47,5 s ⇒ **35,3 Mbit/s**.
(d) O TCP começa com janela pequena e a dobra a cada RTT; arquivos pequenos terminam antes de atingir a banda, e o tempo é dominado pelo RTT e pelas negociações.

**D5.**
(a) Requisição:

```text
POST /arquivos HTTP/1.1
Host: exemplo.trycloudflare.com
Authorization: Bearer <token>
Content-Type: application/octet-stream
Content-Length: 5

hello
```

Resposta de sucesso: `HTTP/1.1 201 Created` com `Content-Type: application/json` e um corpo com o identificador.
(b) Para não gastar rede e disco lendo um corpo que seria recusado; código **413**.
(c) Sem TLS o token vai em claro e qualquer um no caminho o captura.
(d) `GET` é seguro e idempotente: repetir não muda nada. `POST` pode criar duas vezes; a repetição exige identificador de requisição ou idempotência.
(e) Limite de `Content-Length`, limite de tempo para o corpo (clientes lentos) e leitura em blocos.

**D6.**
(a) Enchimento de disco por qualquer um, abuso, varredura, força bruta no token.
(b) Autenticação com token longo e aleatório, limite de tamanho e de taxa, retenção com limpeza, monitoramento e processo sem privilégio.
(c) Uma política de acesso por identidade barra quem não for autorizado antes de chegar ao serviço; para um aplicativo móvel complica, porque exige autenticar o aplicativo na camada do provedor (por exemplo, com chaves de serviço).

## Reflexão (referência)

1. Havia 2³² endereços para bilhões de dispositivos; o NAT permite muitos hosts atrás de um endereço. O IPv6 (128 bits) elimina a escassez.
2. A conexão iniciada de dentro cria uma entrada na tabela do NAT; sem entrada, o pacote de fora não tem destino e é descartado.
3. Partida lenta, *handshakes* (TCP, TLS) e a rampa da janela de congestionamento.
4. O conector é um ponto único; mitigue com vários conectores e um caminho de recuo.
5. Endereço aleatório e sem garantia de disponibilidade.
6. O intermediário vê o conteúdo se termina o TLS; com cifra no cliente, vê só tamanho e horário.
7. Mostra a requisição, a resposta, os cabeçalhos e a negociação TLS.
8. Quando só os seus dispositivos precisam acessar e você não quer expor nada à internet pública.

## Problemas

**A1.** `172.16.5.130/27`: bloco de 32 endereços; rede `172.16.5.128`, difusão `172.16.5.159`, máscara `255.255.255.224`, hosts `.129–.158` (30). `172.16.5.140` está na mesma sub-rede (128 ≤ 140 ≤ 159).

**A2.** 100 Mbit/s × 20 ms = 2 Mbit = **250 kB**; 5 Mbit/s × 300 ms = 1,5 Mbit = **187,5 kB**.

**A3.** 50 MiB = 419 430 400 bits; a 8 Mbit/s: **52,4 s**; a 80 Mbit/s: **5,24 s** (sem contar a partida lenta).

**A4.** MQTT: 5 conexões × ≈ 5,5 kB (com TLS) ≈ 27 kB/dia. HTTP periódico a cada 5 min: 288 consultas/dia × ≈ 1 kB (conexão mantida) = 288 kB/dia, ou ≈ 1,4 MB/dia se cada consulta abrir uma conexão TLS nova. A conexão sob demanda ao MQTT gasta uma ordem de grandeza a menos.

**B1.** Resposta aberta; critérios: lê `Content-Length`, compara com o limite e responde 413 antes de ler o corpo; compara o token em tempo constante; responde 201 com um identificador.

**B2.** O `cloudflared` expõe seu endereço no endpoint local de métricas `/quicktunnel` (observado em bancada) e nos logs; o script lê e publica. Quando muda: o cliente precisa descobrir o novo valor (mensagem retida, notificação, ou configuração manual).

**B3.** `100.64.x.x` é a faixa de NAT da operadora (CGNAT): o seu roteador não tem endereço público, e o NAT da operadora descarta conexões de entrada, então redirecionar portas não funciona.

**C1.** Resposta aberta; esperado: túnel rápido (grátis, endereço instável, sem garantia); túnel nomeado (endereço fixo, exige domínio, sem cota de banda conhecida); DDNS (grátis, exige IP público e roteador); VPN de malha (seguro, mas exige cliente instalado); VPS (estável, custa e dá manutenção).

**C2.** O provedor vê: tamanho do arquivo cifrado, horário, endereço de origem, nome do servidor, o *token* (se for em claro dentro do TLS terminado na borda); não vê o conteúdo nem a semente. Ainda vaza: tamanho, horário e frequência.

## Quiz

1. 62 hosts.
2. NAT da operadora; `100.64.0.0/10`.
3. Porque a conexão é iniciada de dentro e o tráfego de volta usa essa conexão.
4. BDP = banda × RTT; vazão ≈ (MSS/RTT)(1,22/√p).
5. 401, 411, 413.
6. Sem TLS o token trafega em claro.
7. Por quanto tempo o resolvedor guarda a resposta.
8. O nome é aleatório por execução.

**Reconstrução.** Celular (dados móveis) → resolvedor DNS (nome → borda) → borda da Cloudflare (TLS termina) → túnel de saída → `cloudflared` no notebook → serviço local (HTTP). DNS no primeiro passo; TLS entre celular e borda.
