"""Figuras do guia (SVG, sem dependências). Cada função devolve uma string SVG sem linhas em branco."""
import math

AZUL, LARANJA, VERDEAGUA, VIOLETA, VERDE, VERMELHO = '#2a78d6', '#eb6834', '#1baf7a', '#6250d6', '#008300', '#e34948'
CINZA, TINTA, TINTA2, GRADE = '#898781', '#0b0b0b', '#52514e', '#d9d8d2'
FUNDO_AZUL, FUNDO_LARANJA, FUNDO_VERDE, FUNDO_VIOLETA, FUNDO_CINZA = '#eaf2fc', '#fdefe9', '#e6f6ef', '#efecfb', '#f2f1ee'
FONTE = 'Liberation Sans, Arial, sans-serif'


def svg(w, h, corpo, max_w=None):
    estilo = f' style="max-width:{max_w}px"' if max_w else ''
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="100%"{estilo} font-family="{FONTE}">'
            '<defs>'
            f'<marker id="ponta" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8 z" fill="{TINTA2}"/></marker>'
            f'<marker id="pontaA" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8 z" fill="{AZUL}"/></marker>'
            f'<marker id="pontaL" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8 z" fill="{LARANJA}"/></marker>'
            '</defs>' + corpo + '</svg>')


K = 1.25  # fator de escala das fontes: os diagramas são desenhados em 900 unidades e reduzidos ao A4


def texto(x, y, s, tam=11, ancora='middle', cor=TINTA, negrito=False, italico=False):
    tam = round(tam * K, 1)
    linhas = s.split('\n')
    saida = ''
    for i, l in enumerate(linhas):
        l = l.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
        saida += (f'<text x="{x}" y="{y + i * (tam + 3)}" font-size="{tam}" text-anchor="{ancora}" fill="{cor}"'
                  f'{" font-weight=\"bold\"" if negrito else ""}{" font-style=\"italic\"" if italico else ""}>{l}</text>')
    return saida


def caixa(x, y, w, h, s, fundo=FUNDO_AZUL, borda=AZUL, tam=11, negrito=False, raio=6, cor=TINTA):
    n = len(s.split('\n'))
    tk = tam * K
    ty = y + h / 2 - ((n - 1) * (tk + 3)) / 2 + tk * 0.35
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{raio}" fill="{fundo}" stroke="{borda}" stroke-width="1.4"/>'
            + texto(x + w / 2, ty, s, tam, 'middle', cor, negrito))


def seta(x1, y1, x2, y2, cor=TINTA2, tracejada=False, rotulo=None, marcador='ponta', espessura=1.5, dx=0, dy=-5, duplo=False):
    d = ' stroke-dasharray="5,4"' if tracejada else ''
    ini = f' marker-start="url(#{marcador})"' if duplo else ''
    s = f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{cor}" stroke-width="{espessura}"{d} marker-end="url(#{marcador})"{ini}/>'
    if rotulo:
        s += texto((x1 + x2) / 2 + dx, (y1 + y2) / 2 + dy, rotulo, 10, 'middle', TINTA2)
    return s


def onda(x1, x2, y, cor=LARANJA, n=6, amp=7):
    """Seta ondulada (sinal de rádio)."""
    passo = (x2 - x1) / (n * 2)
    d = f'M{x1},{y}'
    for i in range(n * 2):
        cx = x1 + passo * (i + 0.5)
        d += f' Q{cx},{y + (amp if i % 2 == 0 else -amp)} {x1 + passo * (i + 1)},{y}'
    return f'<path d="{d}" fill="none" stroke="{cor}" stroke-width="1.8" marker-end="url(#pontaL)"/>'


# ---------------------------------------------------------------- figuras

def visao_geral():
    c = ''
    c += texto(450, 20, 'Visão geral: da mensagem à estação de monitoramento', 13, 'middle', TINTA, True)
    # rede local
    c += caixa(10, 50, 110, 46, 'Celular\n(aplicativo)', FUNDO_VERDE, VERDEAGUA)
    c += caixa(10, 120, 110, 46, 'ESP32\n(estação)', FUNDO_VERDE, VERDEAGUA)
    c += caixa(190, 85, 90, 52, 'Nó A\nHeltec V3', FUNDO_AZUL, AZUL, 11, True)
    c += seta(120, 73, 190, 100, AZUL, rotulo='BLE', dx=-6, dy=-8, marcador='pontaA')
    c += seta(120, 143, 190, 122, AZUL, rotulo='BLE', dx=-6, dy=14, marcador='pontaA')
    c += caixa(360, 85, 90, 52, 'Nó B', FUNDO_AZUL, AZUL, 11, True)
    c += onda(280, 360, 111)
    c += texto(320, 80, 'LoRa', 10, 'middle', LARANJA, True)
    c += caixa(530, 85, 110, 52, 'Nó de internet\n(Wi-Fi)', FUNDO_AZUL, AZUL, 11, True)
    c += onda(450, 530, 111)
    c += texto(490, 80, 'LoRa', 10, 'middle', LARANJA, True)
    c += texto(325, 160, 'guardam, repassam (flooding com TTL)\ne entregam por BLE ao destinatário', 10, 'middle', TINTA2)
    # internet
    c += caixa(720, 50, 150, 46, 'Servidor MQTT\n(EMQX Cloud, TLS)', FUNDO_LARANJA, LARANJA, 11, True)
    c += seta(640, 105, 720, 80, TINTA2) + texto(676, 150, 'Wi-Fi +\nMQTT/TLS', 10, 'middle', TINTA2)
    c += caixa(720, 135, 150, 46, 'Receptor\n(Docker no notebook)', FUNDO_VIOLETA, VIOLETA, 11, True)
    c += seta(795, 96, 795, 135, TINTA2, rotulo='assina o tópico', dx=48, dy=4)
    c += caixa(720, 220, 150, 46, 'Firestore\n(Firebase)', FUNDO_VIOLETA, VIOLETA, 11, True)
    c += seta(795, 181, 795, 220, TINTA2, rotulo='grava e confirma', dx=52, dy=4)
    c += caixa(530, 220, 150, 46, 'Site (Hosting)\nlogin + gráficos', FUNDO_VIOLETA, VIOLETA, 11, True)
    c += seta(720, 243, 680, 243, TINTA2, rotulo='lê', dy=-7)
    # arquivos
    c += caixa(200, 290, 190, 54, 'Servidor de arquivos\n(kubo IPFS + API, Docker)', FUNDO_CINZA, CINZA, 11, True)
    c += caixa(450, 290, 150, 54, 'Túnel Cloudflare\n(endereço HTTPS)', FUNDO_CINZA, CINZA, 11, True)
    c += seta(450, 317, 390, 317, TINTA2)
    c += seta(65, 96, 200, 300, AZUL, tracejada=True, marcador='pontaA')
    c += seta(600, 317, 700, 317, TINTA2, tracejada=True)
    c += texto(100, 235, 'arquivos grandes:\ncifrados no aparelho,\nvão pela internet', 10, 'middle', TINTA2)
    c += caixa(700, 296, 170, 42, 'Navegador / aplicativo\n(HTTPS, com token)', FUNDO_VERDE, VERDEAGUA, 10)
    c += texto(450, 380, 'Linha cheia = caminho das mensagens   |   Tracejada = arquivos pela internet   |   Onda = rádio LoRa', 10, 'middle', TINTA2)
    return svg(900, 395, c)


def rede_local():
    c = texto(450, 18, 'Rede assíncrona: guardar, repassar e entregar', 13, 'middle', TINTA, True)
    nos = [(60, 'Nó A'), (230, 'Nó B'), (400, 'Nó C'), (570, 'Nó D'), (740, 'Nó E')]
    for x, n in nos:
        c += caixa(x, 60, 100, 44, n, FUNDO_AZUL, AZUL, 12, True)
    for i in range(4):
        c += onda(nos[i][0] + 100, nos[i + 1][0], 82, LARANJA, 4, 5)
    c += caixa(5, 150, 100, 40, 'Remetente\n(BLE no nó A)', FUNDO_VERDE, VERDEAGUA, 10)
    c += seta(55, 150, 100, 104, AZUL, marcador='pontaA')
    c += caixa(790, 150, 100, 40, 'Destinatário\n(chega depois)', FUNDO_VERDE, VERDEAGUA, 10)
    c += seta(790, 150, 800, 104, AZUL, tracejada=True, marcador='pontaA')
    c += texto(450, 140, 'TTL: 7 → 6 → 5 → 4 → 3', 11, 'middle', LARANJA, True)
    c += texto(450, 160, 'cada nó guarda a mensagem inteira até o ACK (72 h no máximo)', 10, 'middle', TINTA2)
    c += texto(450, 176, 'o destinatário aparece em qualquer nó, conecta por BLE e recebe o que está guardado', 10, 'middle', TINTA2)
    c += seta(800, 215, 110, 215, VERDE, tracejada=True, rotulo='ACK volta pelo mesmo caminho, também com TTL', dy=-6)
    return svg(900, 240, c)


def chirp():
    """Frequência x tempo: chirps de LoRa (símbolo = deslocamento do início do chirp)."""
    w, h, ml, mb = 900, 300, 70, 60
    c = texto(450, 16, 'Modulação LoRa: um símbolo é um chirp cujo ponto de partida carrega os bits', 13, 'middle', TINTA, True)
    x0, x1, y0, y1 = ml, 880, 44, 300 - mb
    c += f'<line x1="{x0}" y1="{y1}" x2="{x1}" y2="{y1}" stroke="{TINTA2}"/><line x1="{x0}" y1="{y0}" x2="{x0}" y2="{y1}" stroke="{TINTA2}"/>'
    c += texto(x0 - 8, y0 + 8, 'f máx', 10, 'end', TINTA2) + texto(x0 - 8, y1, 'f mín', 10, 'end', TINTA2)
    c += texto(x1 - 20, y1 + 16, 'tempo →', 10, 'end', TINTA2)
    c += f'<text x="14" y="{(y0+y1)/2}" font-size="10" fill="{TINTA2}" transform="rotate(-90 14 {(y0+y1)/2})" text-anchor="middle">frequência (largura de banda BW)</text>'
    ts = (x1 - x0) / 4.15
    # chirp de preâmbulo (sem deslocamento) x 2, depois 1 símbolo deslocado
    def chirp_seg(xi, desloc, cor, espessura=2.4):
        """desloc em [0,1): fração da banda onde o chirp começa; ele sobe, dá a volta e termina no mesmo ponto."""
        bw = y1 - y0
        f0 = desloc
        # trecho 1: de f0 até o topo
        t1 = (1 - f0) * ts
        ya = y1 - f0 * bw
        s = f'<line x1="{xi}" y1="{ya}" x2="{xi + t1}" y2="{y0}" stroke="{cor}" stroke-width="{espessura}"/>'
        if f0 > 0:
            s += f'<line x1="{xi + t1}" y1="{y1}" x2="{xi + ts}" y2="{ya}" stroke="{cor}" stroke-width="{espessura}"/>'
            s += f'<line x1="{xi + t1}" y1="{y0}" x2="{xi + t1}" y2="{y1}" stroke="{cor}" stroke-width="1" stroke-dasharray="3,3"/>'
        return s
    c += chirp_seg(x0, 0, AZUL) + chirp_seg(x0 + ts, 0, AZUL)
    c += chirp_seg(x0 + 2 * ts, 0.35, LARANJA)
    c += chirp_seg(x0 + 3 * ts, 0.7, LARANJA, 2.4)
    c += texto(x0 + ts, y0 - 4, 'preâmbulo: chirps iguais', 10, 'middle', AZUL, True)
    c += texto(x0 + 2.5 * ts, y1 + 16, 'símbolo A', 10, 'middle', LARANJA, True)
    c += texto(x0 + 3.5 * ts, y1 + 16, 'símbolo B', 10, 'middle', LARANJA, True)
    c += texto(450, h - 6, 'quanto mais tarde na banda o chirp começa, maior o valor do símbolo (SF bits por símbolo)', 10, 'middle', TINTA2)
    return svg(w, h, c)


def pacotes():
    """Formato dos pacotes: campos proporcionais ao número de bytes (limitado)."""
    larg = 760
    linhas = [
        ('IDI 0  Mensagem', [('ctrl', 1), ('ttl', 1), ('msg_id', 4), ('destino', 4), ('remetente', 4), ('dados 0…114', 8)]),
        ('IDI 1  Bloco', [('ctrl', 1), ('ttl', 1), ('msg_id', 4), ('blk', 1), ('dados 1…121', 10)]),
        ('IDI 2  Cabeçalho', [('ctrl', 1), ('ttl', 1), ('msg_id', 4), ('destino', 4), ('remetente', 4), ('nb', 1)]),
        ('IDI 3  Arquivo (IPFS)', [('ctrl', 1), ('ttl', 1), ('msg_id', 4), ('destino', 4), ('remetente', 4), ('referência 1…114', 8)]),
        ('IDI 4  ACK', [('ctrl', 1), ('ttl', 1), ('msg_id', 4)]),
        ('IDI 5  NACK', [('ctrl', 1), ('ttl', 1), ('msg_id', 4), ('bitmap de blocos faltantes (32 bytes)', 12)]),
        ('IDI 6  Presença', [('ctrl', 1), ('ttl', 1), ('msg_id = ID do nó', 4)]),
        ('IDI 7  Resumo', [('ctrl', 1), ('ttl', 1), ('ID do nó', 4), ('pt', 1), ('np', 1), ('IDs (4 bytes cada, até 30)', 9)]),
    ]
    cores = {'ctrl': AZUL, 'ttl': AZUL, 'msg_id': LARANJA}
    c = texto(450, 16, 'Formato dos pacotes (largura proporcional aos bytes; o último campo é variável)', 13, 'middle', TINTA, True)
    y = 34
    for nome, campos in linhas:
        c += texto(8, y + 17, nome, 11, 'start', TINTA, True)
        tot = sum(b for _, b in campos)
        x = 150
        un = larg / 28
        for rot, b in campos:
            w = b * un
            fundo = FUNDO_AZUL if rot in ('ctrl', 'ttl') else (FUNDO_LARANJA if rot.startswith('msg_id') or rot == 'ID do nó' else (FUNDO_VERDE if rot in ('destino', 'remetente') else FUNDO_CINZA))
            borda = AZUL if rot in ('ctrl', 'ttl') else (LARANJA if rot.startswith('msg_id') or rot == 'ID do nó' else (VERDEAGUA if rot in ('destino', 'remetente') else CINZA))
            c += f'<rect x="{x}" y="{y}" width="{w}" height="26" fill="{fundo}" stroke="{borda}"/>'
            tam = 9 if w < 60 else 10
            c += texto(x + w / 2, y + 17, rot, tam, 'middle', TINTA)
            x += w
        y += 34
    c += texto(450, y + 6 + 0, 'ctrl = IDI(3 bits) nível(1) grupo(1) comprimido(1) reservado(2) · blk = nº do bloco · nb = nº de blocos · pt = parte · np = nº de pendentes', 10, 'middle', TINTA2)
    return svg(900, y + 16, c)


def flooding():
    c = texto(450, 16, 'Flooding com TTL e deduplicação', 13, 'middle', TINTA, True)
    xs = [70, 250, 430, 610, 790]
    for i, x in enumerate(xs):
        c += caixa(x - 40, 50, 80, 36, f'Nó {chr(65+i)}', FUNDO_AZUL, AZUL, 12, True)
    ttl = ['envia (TTL 7)', 'repassa (TTL 6)', 'repassa (TTL 5)', 'repassa (TTL 4)', 'TTL 3 …']
    for i, x in enumerate(xs):
        c += texto(x, 108, ttl[i], 10, 'middle', TINTA2)
    for i in range(4):
        c += seta(xs[i] + 40, 68, xs[i + 1] - 40, 68, LARANJA, marcador='pontaL')
    # eco/duplicata
    c += seta(xs[2] - 40, 80, xs[1] + 40, 80, CINZA, tracejada=True)
    c += texto((xs[1] + xs[2]) / 2, 150, 'B ouve C repassar a mensagem que ele mesmo enviou:\njá conhece o msg_id, descarta (deduplicação)', 10, 'middle', TINTA2)
    c += texto(450, 200, 'Regras: (1) msg_id já visto → ignora. (2) Completa e destinatário conectado aqui → entrega por BLE e não repassa.', 10, 'middle', TINTA2)
    c += texto(450, 216, '(3) Senão guarda e repassa com TTL − 1 após atraso aleatório. (4) TTL chegou a 0 → não repassa.', 10, 'middle', TINTA2)
    return svg(900, 230, c)


def sequencia():
    c = texto(450, 16, 'Entrega de uma mensagem curta (sequência no tempo)', 13, 'middle', TINTA, True)
    atores = [(70, 'Remetente'), (270, 'Nó A'), (470, 'Nó B'), (670, 'Destinatário')]
    for x, n in atores:
        c += caixa(x - 50, 28, 100, 28, n, FUNDO_AZUL, AZUL, 11, True)
        c += f'<line x1="{x}" y1="56" x2="{x}" y2="360" stroke="{GRADE}" stroke-width="1.5" stroke-dasharray="4,4"/>'
    def msg(y, a, b, s, cor=TINTA2, tr=False):
        xa, xb = atores[a][0], atores[b][0]
        return seta(xa, y, xb, y, cor, tracejada=tr) + texto((xa + xb) / 2, y - 5, s, 10, 'middle', TINTA2)
    c += msg(86, 0, 1, 'BLE: pacote(s)')
    c += msg(112, 1, 0, 'ACEITA (✓)', VERDE, True)
    c += msg(144, 1, 2, 'LoRa: mensagem (TTL 7)', LARANJA)
    c += msg(170, 1, 2, 'reenvio periódico se não houver ACK', LARANJA, True)
    c += f'<rect x="{470 - 8}" y="190" width="16" height="30" fill="{FUNDO_AZUL}" stroke="{AZUL}"/>'
    c += texto(455, 208, 'guarda', 10, 'end', TINTA2)
    c += msg(250, 3, 2, 'BLE: destinatário conecta e REGISTRA', AZUL)
    c += msg(278, 2, 3, 'BLE: entrega a mensagem guardada', AZUL)
    c += msg(306, 3, 2, 'BLE: CONFIRMAR', AZUL)
    c += msg(334, 2, 1, 'LoRa: ACK (TTL 7), repassado por todos', LARANJA)
    c += msg(352, 1, 0, 'BLE: ENTREGUE (✓✓)', VERDE, True)
    return svg(900, 372, c)


def gatt():
    c = texto(450, 16, 'Servidor GATT do nó (o dispositivo é o cliente)', 13, 'middle', TINTA, True)
    c += caixa(300, 36, 300, 40, 'Serviço 6e4c0001-7b3a-4c8e-9f2a-1a2b3c4d5e6f\nanunciado como "RL-XXXX"', FUNDO_AZUL, AZUL, 10, True)
    itens = [
        (40, 'Pacote entrada\n…0002 · write', 'dispositivo → nó\num pacote da rede por escrita (com resposta)'),
        (330, 'Pacote saída\n…0003 · notify', 'nó → dispositivo\num pacote da rede por notificação'),
        (620, 'Controle\n…0004 · write + notify', 'comandos: REGISTRAR, CONFIRMAR\neventos: REGISTRADO, ACEITA, ENTREGUE, ERRO'),
    ]
    for x, t, d in itens:
        c += seta(450, 76, x + 120, 120, TINTA2)
        c += caixa(x, 120, 240, 44, t, FUNDO_LARANJA, LARANJA, 10, True)
        c += texto(x + 120, 186, d, 10, 'middle', TINTA2)
    c += texto(450, 232, 'MTU mínimo 131 bytes (pacote de 128 + 3 de cabeçalho ATT); o dispositivo pede 185.', 10, 'middle', TINTA2)
    return svg(900, 246, c)


def cripto_individual():
    c = texto(450, 16, 'Mensagem individual (nível 1): o que entra e o que sai', 13, 'middle', TINTA, True)
    c += caixa(20, 40, 180, 44, 'chave privada do remetente s\npública S', FUNDO_VERDE, VERDEAGUA, 10)
    c += caixa(20, 100, 180, 44, 'chave pública do destinatário R', FUNDO_VERDE, VERDEAGUA, 10)
    c += caixa(20, 160, 180, 44, 'par efêmero e, E\n(novo a cada mensagem)', FUNDO_LARANJA, LARANJA, 10)
    c += caixa(280, 60, 240, 90, 'K = BLAKE2b-256(\n"RedeLoRa-n1-msg", X25519(e,R),\nX25519(s,R), E, S, R)', FUNDO_VIOLETA, VIOLETA, 10)
    for y in (62, 122, 182):
        c += seta(200, y, 300, 105, TINTA2)
    c += caixa(300, 170, 200, 40, 'dados autenticados\nAD = remetente ‖ destino ‖ flags', FUNDO_CINZA, CINZA, 10)
    c += caixa(590, 90, 160, 60, 'XChaCha20-\nPoly1305\n(K, nonce 0, AD)', FUNDO_AZUL, AZUL, 11, True)
    c += seta(500, 105, 590, 115, TINTA2) + seta(500, 190, 640, 150, TINTA2)
    c += caixa(590, 20, 160, 40, 'conteúdo (já comprimido)', FUNDO_VERDE, VERDEAGUA, 10)
    c += seta(670, 60, 670, 90, TINTA2)
    c += seta(750, 120, 790, 120, TINTA2)
    c += caixa(790, 60, 100, 120, 'E (32)\n+\ncifrado\n+\nmac (16)', FUNDO_LARANJA, LARANJA, 11, True)
    c += texto(450, 235, 'Custo: 48 bytes (efêmera + mac). Só quem tem a chave privada de R calcula X25519(e,R); só quem tem a de S ou a de R gera um mac válido.', 10, 'middle', TINTA2)
    return svg(900, 250, c)


def camadas_no():
    c = texto(450, 16, 'Firmware do nó: a lógica não conhece o hardware', 13, 'middle', TINTA, True)
    c += caixa(280, 40, 340, 60, 'lib/nucleo — lógica da rede\nno.cpp · tabela · configuração · persistência', FUNDO_AZUL, AZUL, 11, True)
    c += texto(450, 128, 'interfaces: IRadio · IBle · IRegistro · IPonte', 11, 'middle', TINTA2, True)
    c += seta(330, 100, 160, 150, TINTA2) + seta(570, 100, 740, 150, TINTA2)
    c += caixa(20, 150, 280, 120, 'NA PLACA (src/)\nradio_lora (SX1262)\nservidor_ble (NimBLE)\nponte_mqtt (Wi-Fi + MQTT/TLS)\narquivos_fs (SD, LittleFS) · painel (OLED)', FUNDO_LARANJA, LARANJA, 10)
    c += caixa(600, 150, 280, 120, 'NO PC (lib/simulador)\nrádio simulado: alcance, tempo no ar,\ncolisões, perdas · BLE · SD · internet\nrelógio virtual (7 dias em ~2 s)', FUNDO_VERDE, VERDEAGUA, 10)
    c += texto(450, 215, 'o MESMO\ncódigo\nroda nos dois', 12, 'middle', AZUL, True)
    return svg(900, 285, c)


def mqtt():
    c = texto(450, 16, 'Nó de internet: Wi-Fi, MQTT e TLS', 13, 'middle', TINTA, True)
    c += caixa(20, 60, 170, 70, 'Nó de internet\n(ESP32-S3)\ntarefa "ponte"', FUNDO_AZUL, AZUL, 11, True)
    c += caixa(360, 60, 180, 70, 'Servidor MQTT\ntópico redelora/campus/p', FUNDO_LARANJA, LARANJA, 11, True)
    c += caixa(710, 60, 170, 70, 'Receptor\n(ou outro nó de internet)', FUNDO_VIOLETA, VIOLETA, 11, True)
    c += seta(190, 85, 360, 85, TINTA2, rotulo='publica (TLS 1.2, porta 8883)', dy=-8, duplo=True)
    c += seta(540, 85, 710, 85, TINTA2, rotulo='assina', dy=-8, duplo=True)
    c += texto(275, 118, 'usuário + senha;\ncertificado conferido', 10, 'middle', TINTA2)
    c += texto(450, 170, 'Conteúdo de cada publicação: ID do nó de origem (4 bytes, little-endian) + pacote da rede (6 a 128 bytes)', 10, 'middle', TINTA2)
    c += texto(450, 186, 'O ID serve para o nó ignorar o que ele mesmo publicou. O que vem da internet entra como se viesse do rádio e é repassado com TTL − 1.', 10, 'middle', TINTA2)
    c += texto(450, 202, 'Presença, NACK e resumo nunca vão para a internet: só valem entre vizinhos de rádio.', 10, 'middle', TINTA2)
    return svg(900, 215, c)


def ipfs():
    c = texto(450, 16, 'Arquivo grande: o conteúdo vai pela internet, só um aviso vai pelo LoRa', 13, 'middle', TINTA, True)
    for x, n in ((95, 'Remetente'), (450, 'Servidor de arquivos'), (805, 'Destinatário')):
        c += caixa(x - 85, 30, 170, 30, n, FUNDO_AZUL, AZUL, 11, True)
        c += f'<line x1="{x}" y1="60" x2="{x}" y2="300" stroke="{GRADE}" stroke-width="1.5" stroke-dasharray="4,4"/>'
    c += texto(95, 84, 'cifra o arquivo\n(chave da semente)', 10, 'middle', TINTA2)
    c += seta(95, 112, 450, 112, TINTA2, rotulo='POST /arquivos (bytes cifrados, token)')
    c += seta(450, 138, 95, 138, VERDE, True, rotulo='multihash (SHA-256 do conteúdo)')
    c += seta(95, 176, 805, 176, LARANJA, rotulo='LoRa: pacote IDI 3 = multihash + semente + nome (51–66 bytes)', marcador='pontaL')
    c += seta(805, 214, 450, 214, TINTA2, rotulo='GET /arquivos/<multihash> (sem token)')
    c += seta(450, 240, 805, 240, TINTA2, True, rotulo='bytes cifrados')
    c += texto(805, 268, 'decifra com a semente\ne confere o mac', 10, 'middle', TINTA2)
    return svg(900, 300, c)


def firestore():
    c = texto(450, 16, 'Modelo de dados no Firestore', 13, 'middle', TINTA, True)
    c += caixa(20, 40, 150, 36, 'estacoes (coleção)', FUNDO_VIOLETA, VIOLETA, 11, True)
    c += caixa(230, 40, 250, 70, 'documento {ID}  ex.: 000000E5\nid · vistoEm · ultimaEm\nultima {T, U, bat…} · ultimaMensagem', FUNDO_VIOLETA, VIOLETA, 10)
    c += seta(170, 58, 230, 58, TINTA2)
    c += caixa(540, 20, 340, 50, 'leituras/{msgId}\nrecebidoEm · texto · cifrada · valores {T, U, bat…}', FUNDO_AZUL, AZUL, 10)
    c += caixa(540, 85, 340, 50, 'mensagens/{msgId}\nrecebidoEm · texto · cifrada · ilegivel', FUNDO_AZUL, AZUL, 10)
    c += seta(480, 65, 540, 45, TINTA2) + seta(480, 90, 540, 110, TINTA2)
    c += caixa(20, 170, 150, 36, 'admins (coleção)', FUNDO_LARANJA, LARANJA, 11, True)
    c += caixa(230, 165, 250, 46, 'documento {uid da conta}\nautorizadoEm', FUNDO_LARANJA, LARANJA, 10)
    c += seta(170, 188, 230, 188, TINTA2)
    c += texto(690, 175, 'Regras: lê quem fez login e tem /admins/{uid}.\nO site nunca grava; o receptor grava com\na chave de serviço, que ignora as regras.', 10, 'middle', TINTA2)
    return svg(900, 225, c)


def receptor():
    c = texto(450, 16, 'Receptor: o que acontece com cada pacote do MQTT', 13, 'middle', TINTA, True)
    passos = [
        (20, 'pacote do MQTT\n(ID do nó + pacote)', FUNDO_CINZA, CINZA),
        (190, 'decodifica e\nremonta blocos', FUNDO_AZUL, AZUL),
        (360, 'é para o\nreceptor?', FUNDO_LARANJA, LARANJA),
        (530, 'já visto?', FUNDO_LARANJA, LARANJA),
        (700, 'decifra, descomprime,\nentende "T=…;U=…"', FUNDO_AZUL, AZUL),
    ]
    for x, t, f, b in passos:
        c += caixa(x, 50, 150, 60, t, f, b, 10)
    for i in range(4):
        c += seta(passos[i][0] + 150, 80, passos[i + 1][0], 80, TINTA2)
    c += texto(445, 128, 'não → ignora, sem ACK', 10, 'middle', TINTA2)
    c += caixa(530, 150, 150, 40, 'sim → só reenvia o ACK', FUNDO_CINZA, CINZA, 10)
    c += seta(605, 110, 605, 150, TINTA2)
    c += caixa(700, 160, 150, 50, 'grava em Firestore\n(leituras + estação)', FUNDO_VIOLETA, VIOLETA, 10, True)
    c += seta(775, 110, 775, 160, TINTA2)
    c += caixa(700, 240, 150, 40, 'publica o ACK no MQTT', FUNDO_VERDE, VERDEAGUA, 10, True)
    c += seta(775, 210, 775, 240, VERDE, rotulo='gravou', dx=32, dy=3)
    c += texto(450, 262, 'se a gravação falhar: não confirma → os nós reenviam (até 72 h)', 10, 'middle', VERMELHO, True)
    c += seta(700, 195, 540, 245, VERMELHO, tracejada=True)
    return svg(900, 295, c)


def implantacao():
    c = texto(450, 16, 'Onde cada peça roda', 13, 'middle', TINTA, True)
    c += f'<rect x="10" y="30" width="270" height="250" rx="8" fill="none" stroke="{AZUL}" stroke-dasharray="6,4"/>'
    c += texto(145, 48, 'Bancada / campo', 11, 'middle', AZUL, True)
    c += caixa(30, 62, 230, 36, '2 × Heltec V3 (nós)  ·  Wi-Fi', FUNDO_AZUL, AZUL, 10)
    c += caixa(30, 108, 230, 36, 'ESP32 DevKit (estação; sem a placa)', FUNDO_CINZA, CINZA, 10)
    c += caixa(30, 154, 230, 36, 'Celular e tablet (aplicativo)', FUNDO_VERDE, VERDEAGUA, 10)
    c += caixa(30, 200, 230, 36, 'Cartão SD (opcional, a soldar)', FUNDO_CINZA, CINZA, 10)
    c += f'<rect x="300" y="30" width="290" height="250" rx="8" fill="none" stroke="{VIOLETA}" stroke-dasharray="6,4"/>'
    c += texto(445, 48, 'Notebook (Docker)', 11, 'middle', VIOLETA, True)
    c += caixa(320, 62, 250, 36, 'receptor  (reinicia sozinho)', FUNDO_VIOLETA, VIOLETA, 10)
    c += caixa(320, 108, 250, 36, 'servidor de arquivos (kubo + API)', FUNDO_VIOLETA, VIOLETA, 10)
    c += caixa(320, 154, 250, 36, 'túnel Cloudflare (HTTPS)', FUNDO_VIOLETA, VIOLETA, 10)
    c += f'<rect x="610" y="30" width="280" height="250" rx="8" fill="none" stroke="{LARANJA}" stroke-dasharray="6,4"/>'
    c += texto(750, 48, 'Nuvem (planos gratuitos)', 11, 'middle', LARANJA, True)
    c += caixa(630, 62, 240, 36, 'EMQX Cloud Serverless (MQTT/TLS)', FUNDO_LARANJA, LARANJA, 10)
    c += caixa(630, 108, 240, 36, 'Firebase: Firestore + Authentication', FUNDO_LARANJA, LARANJA, 10)
    c += caixa(630, 154, 240, 36, 'Firebase Hosting (site)', FUNDO_LARANJA, LARANJA, 10)
    c += texto(450, 300, 'O notebook precisa estar ligado para o receptor e para os arquivos. O MQTT e o site ficam na nuvem.', 10, 'middle', TINTA2)
    return svg(900, 312, c)


def pipeline():
    c = texto(450, 16, 'No dispositivo do usuário: da mensagem aos pacotes (e de volta)', 13, 'middle', TINTA, True)
    etapas = [('texto ou\ndados', FUNDO_VERDE, VERDEAGUA), ('comprimir\n(deflate cru,\nse diminuir)', FUNDO_AZUL, AZUL),
              ('cifrar\n(nível 1,\nse houver chave)', FUNDO_VIOLETA, VIOLETA), ('dividir em\nblocos de 121 B\n(se > 114 B)', FUNDO_LARANJA, LARANJA),
              ('pacotes\nIDI 0 ou\nIDI 2 + IDI 1', FUNDO_CINZA, CINZA)]
    for i, (t, f, b) in enumerate(etapas):
        c += caixa(20 + i * 178, 40, 150, 66, t, f, b, 11)
        if i:
            c += seta(20 + i * 178 - 28, 73, 20 + i * 178, 73, TINTA2)
    c += texto(450, 140, 'Recebimento: o inverso. O bit "comprimido" fica no byte de controle e é autenticado junto com o cabeçalho.', 10, 'middle', TINTA2)
    return svg(900, 155, c)


def grafico_tempo_no_ar():
    def toa(pl, sf, bw, cr=1, pre=8, crc=1, ih=0):
        ts = 2 ** sf / bw
        de = 1 if ts > 0.016 else 0
        n = 8 + max(math.ceil((8 * pl - 4 * sf + 28 + 16 * crc - 20 * ih) / (4 * (sf - 2 * de))) * (cr + 4), 0)
        return ((pre + 4.25) * ts + n * ts) * 1000
    w, h, ml, mr, mt, mb = 900, 330, 70, 200, 34, 44
    sfs = list(range(7, 13))
    series = [(125e3, 'BW 125 kHz', LARANJA), (250e3, 'BW 250 kHz', VIOLETA), (500e3, 'BW 500 kHz', AZUL)]
    ymax = 5000
    def X(sf): return ml + (sf - 7) / 5 * (w - ml - mr)
    def Y(v): return h - mb - v / ymax * (h - mt - mb)
    c = texto(450, 16, 'Tempo no ar de um pacote de 128 bytes (CR 4/5, CRC ligado, preâmbulo 8)', 13, 'middle', TINTA, True)
    for v in (0, 1000, 2000, 3000, 4000, 5000):
        c += f'<line x1="{ml}" y1="{Y(v)}" x2="{w-mr}" y2="{Y(v)}" stroke="{GRADE}"/>' + texto(ml - 8, Y(v) + 4, f'{v} ms', 10, 'end', TINTA2)
    for sf in sfs:
        c += texto(X(sf), h - mb + 18, f'SF{sf}', 10, 'middle', TINTA2)
    for bw, nome, cor in series:
        pts = [(X(sf), Y(toa(128, sf, bw))) for sf in sfs]
        c += '<polyline points="' + ' '.join(f'{x:.1f},{y:.1f}' for x, y in pts) + f'" fill="none" stroke="{cor}" stroke-width="2.2"/>'
        for x, y in pts:
            c += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="3.5" fill="{cor}" stroke="#fff" stroke-width="1.5"/>'
        x, y = pts[-1]
        c += texto(x + 10, y + 4, f'{nome}: {toa(128, 12, bw):.0f} ms', 10, 'start', cor, True)
    x, y = X(10), Y(toa(128, 10, 500e3))
    c += f'<circle cx="{x}" cy="{y}" r="7" fill="none" stroke="{TINTA}" stroke-width="1.6"/>'
    c += texto(x - 14, y - 40, f'padrão do projeto:\nSF10, 500 kHz = {toa(128,10,500e3):.0f} ms', 10, 'end', TINTA, True)
    c += texto(450, h - 6, 'spreading factor →   (fórmula do apêndice; DE = 1 quando o símbolo passa de 16 ms)', 10, 'middle', TINTA2)
    return svg(w, h, c)


FIGURAS = {f.__name__: f for f in (visao_geral, rede_local, chirp, pacotes, flooding, sequencia, gatt, cripto_individual,
                                    camadas_no, mqtt, ipfs, firestore, receptor, implantacao, pipeline, grafico_tempo_no_ar)}
