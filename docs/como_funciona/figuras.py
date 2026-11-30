"""Diagramas em SVG para os documentos (caixas e setas, sem dependências)."""
import html

AZUL, VERDE, LARANJA, CINZA = '#2a78d6', '#1a8f5a', '#d9822b', '#6b6a66'
FUNDO = {'azul': '#eaf2fc', 'verde': '#e6f5ed', 'laranja': '#fcf0e2', 'cinza': '#f1f0ec'}
COR = {'azul': AZUL, 'verde': VERDE, 'laranja': LARANJA, 'cinza': CINZA}


class Fig:
    def __init__(self, w, h):
        self.w, self.h, self.p = w, h, []

    def caixa(self, x, y, w, h, texto, cor='azul', tam=11):
        self.p.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="7" fill="{FUNDO[cor]}" stroke="{COR[cor]}" stroke-width="1.4"/>')
        linhas = texto.split('\n')
        y0 = y + h / 2 - (len(linhas) - 1) * (tam + 2) / 2 + tam * 0.35
        for i, l in enumerate(linhas):
            peso = ' font-weight="bold"' if i == 0 and len(linhas) > 1 else ''
            self.p.append(f'<text x="{x + w / 2}" y="{y0 + i * (tam + 2)}" font-size="{tam}" text-anchor="middle"{peso}>{html.escape(l)}</text>')

    def seta(self, x1, y1, x2, y2, rotulo='', cor='cinza', tracejada=False, onda=False, ambos=False, dy=-5, dx=0):
        c = COR[cor]
        d = ' stroke-dasharray="5 4"' if tracejada or onda else ''
        ini = ' marker-start="url(#a)"' if ambos else ''
        self.p.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{c}" stroke-width="1.6"{d} marker-end="url(#a)"{ini}/>')
        if rotulo:
            mx, my = (x1 + x2) / 2 + dx, (y1 + y2) / 2 + dy
            for i, l in enumerate(rotulo.split('\n')):
                self.p.append(f'<text x="{mx}" y="{my + i * 12}" font-size="9.5" fill="{c}" text-anchor="middle">{html.escape(l)}</text>')

    def texto(self, x, y, t, tam=10.5, ancora='middle', cor='#111', negrito=False):
        peso = ' font-weight="bold"' if negrito else ''
        for i, l in enumerate(t.split('\n')):
            self.p.append(f'<text x="{x}" y="{y + i * (tam + 2)}" font-size="{tam}" fill="{cor}" text-anchor="{ancora}"{peso}>{html.escape(l)}</text>')

    def passo(self, x, y, n):
        self.p.append(f'<circle cx="{x}" cy="{y}" r="9" fill="{AZUL}"/><text x="{x}" y="{y + 3.6}" font-size="10.5" fill="#fff" text-anchor="middle" font-weight="bold">{n}</text>')

    def svg(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {self.w} {self.h}" font-family="Liberation Sans, Arial, sans-serif">'
                f'<defs><marker id="a" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
                f'<path d="M0,0 L10,5 L0,10 z" fill="{CINZA}"/></marker></defs>' + ''.join(self.p) + '</svg>')


def geral():
    f = Fig(760, 330)
    f.caixa(10, 20, 120, 54, 'Celular A\naplicativo', 'azul')
    f.caixa(190, 20, 100, 54, 'Nó A\nHeltec V3', 'verde')
    f.caixa(470, 20, 100, 54, 'Nó B\nHeltec V3', 'verde')
    f.caixa(630, 20, 120, 54, 'Celular B\naplicativo', 'azul')
    f.seta(130, 47, 190, 47, 'BLE', ambos=True)
    f.seta(290, 47, 470, 47, 'rádio LoRa (vários saltos)', onda=True, ambos=True, cor='laranja')
    f.seta(570, 47, 630, 47, 'BLE', ambos=True)
    f.caixa(330, 120, 120, 44, 'Nó de internet\n(Wi-Fi + MQTT)', 'verde')
    f.seta(290, 60, 345, 120, '', onda=True, ambos=True, cor='laranja')
    f.seta(470, 60, 435, 120, '', onda=True, ambos=True, cor='laranja')
    f.caixa(300, 210, 180, 44, 'Servidor MQTT (EMQX, TLS)\n+ anúncio do servidor de arquivos', 'cinza')
    f.seta(390, 164, 390, 210, 'Wi-Fi / MQTT-TLS', ambos=True, dx=58, dy=0)
    f.caixa(20, 150, 190, 50, 'Servidor de arquivos\nIPFS + API (Docker)', 'cinza')
    f.seta(70, 74, 70, 150, 'HTTPS (fotos, vídeos,\narquivos cifrados)', ambos=True, dx=70, dy=0)
    f.caixa(20, 250, 190, 40, 'Túnel Cloudflare', 'cinza')
    f.seta(115, 200, 115, 250, '', ambos=True)
    f.caixa(540, 150, 200, 44, 'Receptor (Dart, Docker)\ndestinatário das estações', 'cinza')
    f.seta(480, 232, 600, 194, 'MQTT', ambos=True, dx=26, dy=2)
    f.caixa(540, 250, 200, 44, 'Firestore + site\n(rede-lora.web.app)', 'cinza')
    f.seta(640, 194, 640, 250, 'grava / lê', dx=36, dy=0)
    f.texto(380, 316, 'Linhas tracejadas = rádio; linhas cheias = BLE ou internet', 9.5, cor=CINZA)
    return f.svg()


def saltos():
    f = Fig(760, 250)
    nomes = [('Ana\ncelular', 10, 'azul'), ('Nó 1', 160, 'verde'), ('Nó 2', 310, 'verde'), ('Nó 3', 460, 'verde'), ('Bruno\ncelular', 625, 'azul')]
    for t, x, c in nomes:
        f.caixa(x, 30, 100 if 'celular' not in t else 120, 50, t, c)
    f.seta(130, 55, 160, 55, '', ambos=True)
    f.seta(260, 55, 310, 55, 'TTL 7', onda=True, cor='laranja', dy=-8)
    f.seta(410, 55, 460, 55, 'TTL 6', onda=True, cor='laranja', dy=-8)
    f.seta(560, 55, 625, 55, 'entrega', dy=-8)
    for x, n in [(145, 1), (285, 2), (435, 3), (595, 4)]:
        f.passo(x, 100, n)
    f.texto(380, 135, '1 o app envia ao nó  ·  2 e 3 cada nó guarda e retransmite com TTL − 1 (ignora duplicatas)', 10)
    f.texto(380, 150, '4 o app do Bruno confirma ao nó dele; o nó guarda só o registro de entregue', 10)
    f.seta(560, 190, 160, 190, 'ACK volta pelos nós (TTL 7) até o nó da Ana → evento ENTREGUE', onda=True, cor='verde', dy=-8)
    f.texto(380, 225, 'Se o Bruno estiver fora do alcance: a mensagem fica pendente nos nós e é reenviada em 2 min, 10 min, 30 min, depois a cada 2 h (72 h no máximo).', 9.5, cor=CINZA)
    return f.svg()


def internet():
    f = Fig(760, 250)
    f.caixa(10, 20, 100, 44, 'Celular\nregião 1', 'azul')
    f.caixa(140, 20, 90, 44, 'Nó', 'verde')
    f.caixa(260, 20, 120, 44, 'Nó de internet\nregião 1', 'verde')
    f.seta(110, 42, 140, 42, '', ambos=True)
    f.seta(230, 42, 260, 42, 'LoRa', onda=True, cor='laranja', ambos=True, dy=-8)
    f.caixa(300, 130, 160, 44, 'Servidor MQTT\nredelora/campus/p', 'cinza')
    f.seta(320, 64, 350, 130, 'publica', dx=-18, dy=0)
    f.seta(410, 130, 440, 64, 'entrega', dx=20, dy=0)
    f.caixa(400, 20, 120, 44, 'Nó de internet\nregião 2', 'verde')
    f.caixa(550, 20, 90, 44, 'Nó', 'verde')
    f.caixa(670, 20, 80, 44, 'Celular\nregião 2', 'azul')
    f.seta(520, 42, 550, 42, 'LoRa', onda=True, cor='laranja', ambos=True, dy=-8)
    f.seta(640, 42, 670, 42, '', ambos=True)
    f.texto(380, 205, 'O nó de internet publica tudo o que transmite no rádio e injeta no rádio local o que vem do servidor (TTL − 1).', 10)
    f.texto(380, 221, 'Presença, NACK e respostas a NACK não vão à internet. A conexão usa TLS, certificado conferido, usuário e senha.', 10, cor=CINZA)
    return f.svg()


def arquivo():
    f = Fig(760, 260)
    f.caixa(10, 100, 120, 50, 'Remetente\n(aplicativo)', 'azul')
    f.caixa(320, 20, 140, 54, 'Servidor de arquivos\nIPFS + API', 'cinza')
    f.caixa(630, 100, 120, 50, 'Destinatário\n(aplicativo)', 'azul')
    f.seta(100, 100, 320, 55, '1  cifra e envia os bytes (POST, token)', dy=-6, dx=-20)
    f.seta(320, 65, 110, 108, '2  devolve o multihash', dy=18, dx=40, tracejada=True)
    f.seta(130, 135, 630, 135, '3  aviso de ~60 bytes (IDI 3) pelo rádio, passando pelos nós', onda=True, cor='laranja', dy=-8)
    f.seta(650, 100, 460, 60, '4  baixa os bytes cifrados (GET)', dy=-6, dx=26)
    f.texto(380, 200, '5  o destinatário confere o código de autenticação e decifra com a chave derivada da semente (que veio no aviso).', 10)
    f.texto(380, 216, 'O servidor e a internet só veem bytes cifrados; o aviso vai cifrado no nível 1 se houver a chave do destinatário.', 10, cor=CINZA)
    return f.svg()


def estacao():
    f = Fig(760, 270)
    f.caixa(10, 20, 110, 50, 'Sensores', 'cinza')
    f.caixa(150, 20, 110, 50, 'ESP32 estação\nestacao_sensor', 'azul')
    f.caixa(290, 20, 80, 50, 'Nó', 'verde')
    f.caixa(400, 20, 110, 50, 'Nó de internet', 'verde')
    f.caixa(540, 20, 90, 50, 'MQTT\n(EMQX)', 'cinza')
    f.caixa(660, 20, 90, 50, 'Receptor\n(Docker)', 'cinza')
    f.seta(120, 45, 150, 45, '')
    f.seta(260, 45, 290, 45, 'BLE', ambos=True, dy=-8)
    f.seta(370, 45, 400, 45, 'LoRa', onda=True, cor='laranja', ambos=True, dy=-8)
    f.seta(510, 45, 540, 45, 'TLS', ambos=True, dy=-8)
    f.seta(630, 45, 660, 45, '', ambos=True)
    f.caixa(640, 130, 110, 50, 'Firestore\n(banco)', 'cinza')
    f.seta(705, 70, 705, 130, '2 grava; só depois\n3 publica o ACK', dx=-75, dy=0)
    f.caixa(420, 200, 150, 44, 'Site (Firebase Hosting)\nlogin + gráficos', 'azul')
    f.seta(640, 170, 570, 215, 'lê em tempo real', dy=-4, dx=0)
    f.texto(300, 130, 'leitura:  T=23.5;U=61.0;bat=87', 11, negrito=True)
    f.texto(300, 148, '1 o receptor remonta, decifra e descomprime o pacote', 10)
    f.texto(300, 163, 'Comandos ("led on", "intervalo 30") fazem o caminho inverso.', 10, cor=CINZA)
    return f.svg()


def app():
    f = Fig(760, 330)
    f.caixa(10, 10, 740, 40, 'Telas: Conversas  ·  Feed  ·  Perfil  ·  Moderação (só no app admin)', 'azul')
    f.caixa(10, 70, 360, 50, 'Serviço das conversas (ChangeNotifier)\nmensagens, contatos, grupos, fila de envio', 'azul')
    f.caixa(390, 70, 360, 50, 'Serviço do feed (ChangeNotifier)\nposts, comentários, curtidas, mídia, moderação', 'azul')
    f.caixa(10, 140, 740, 44, 'Identidade única (par de chaves)  ·  Armazenamento em JSON (identidade, conversas, feed)', 'verde')
    f.caixa(10, 204, 740, 44, 'Rede: uma só conexão BLE com trava (RedeBle)  →  biblioteca rede_lora (protocolo, blocos, deflate, criptografia, cliente BLE)', 'verde')
    f.caixa(10, 268, 350, 44, 'Bluetooth LE → nó (Heltec V3)', 'laranja')
    f.caixa(400, 268, 350, 44, 'Internet → MQTT (descoberta) · HTTPS (arquivos)', 'cinza')
    for x in (190, 570):
        f.seta(x, 50, x, 70, '')
        f.seta(x, 120, x, 140, '')
    f.seta(380, 184, 380, 204, '')
    f.seta(185, 248, 185, 268, '')
    f.seta(575, 184, 575, 268, '', tracejada=True)
    return f.svg()


FIGURAS = {'geral': geral, 'saltos': saltos, 'internet': internet, 'arquivo': arquivo, 'estacao': estacao, 'app': app}
