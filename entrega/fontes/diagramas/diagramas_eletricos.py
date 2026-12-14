#!/usr/bin/env python3
"""Gera os diagramas elétricos (SVG) das três montagens do projeto.

    python3 diagramas_eletricos.py      # cria estacao.svg, no_internet_heltec.svg, no_esp32_sx1276.svg

Cada diagrama: a placa à esquerda com os pinos usados, os componentes à direita e um fio
colorido por ligação (vermelho = 3V3/VBAT, preto = GND, demais = sinais). Os pinos vêm do
código: arduino/RedeLoRa/examples/estacao_botao_display, firmware_no/include/pinos.h e
firmware_no_esp32/src/pinos.h.
"""
from html import escape
from pathlib import Path

AQUI = Path(__file__).resolve().parent
COR = {'3V3': '#d62728', 'VBAT': '#d62728', 'GND': '#222222'}
PALETA = ['#1f77b4', '#ff7f0e', '#2ca02c', '#9467bd', '#8c564b', '#e377c2', '#17becf', '#bcbd22', '#7f7f7f']


class Svg:
    def __init__(self, w, h, titulo, subtitulo):
        self.w, self.h, self.el = w, h, []
        self.texto(w / 2, 34, titulo, 20, 'middle', peso='bold')
        self.texto(w / 2, 58, subtitulo, 12, 'middle', cor='#555')

    def texto(self, x, y, t, tam=12, anc='start', cor='#111', peso='normal', fonte='Helvetica, Arial, sans-serif'):
        self.el.append(f'<text x="{x:.1f}" y="{y:.1f}" font-family="{fonte}" font-size="{tam}" '
                       f'text-anchor="{anc}" fill="{cor}" font-weight="{peso}">{escape(t)}</text>')

    def caixa(self, x, y, w, h, preench='#eef4ff', borda='#2e5da8', raio=8, larg=2):
        self.el.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{raio}" fill="{preench}" stroke="{borda}" stroke-width="{larg}"/>')

    def linha(self, pts, cor, larg=2.4, tracejado=False):
        d = ' '.join(f'{x:.1f},{y:.1f}' for x, y in pts)
        tr = ' stroke-dasharray="7 5"' if tracejado else ''
        self.el.append(f'<polyline points="{d}" fill="none" stroke="{cor}" stroke-width="{larg}" stroke-linejoin="round"{tr}/>')

    def ponto(self, x, y, cor):
        self.el.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="4" fill="{cor}"/>')

    def bruto(self, s):
        self.el.append(s)

    def salvar(self, nome):
        corpo = '\n'.join(self.el)
        (AQUI / nome).write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" height="{self.h}" viewBox="0 0 {self.w} {self.h}">\n'
            f'<rect width="100%" height="100%" fill="white"/>\n{corpo}\n</svg>\n', encoding='utf-8')
        print('gerado', nome)


def placa(svg, x, y, w, nome, detalhe, pinos, passo=34):
    """Desenha a placa com os pinos na borda direita. Devolve {pino: (x, y)}."""
    h = 70 + passo * len(pinos)
    svg.caixa(x, y, w, h, '#f4f6f8', '#37474f', 10, 2.5)
    svg.texto(x + w / 2, y + 26, nome, 15, 'middle', peso='bold')
    svg.texto(x + w / 2, y + 44, detalhe, 11, 'middle', cor='#555')
    pos = {}
    for i, p in enumerate(pinos):
        py = y + 70 + passo * i
        svg.bruto(f'<rect x="{x + w - 10}" y="{py - 7}" width="14" height="14" fill="#c9a227" stroke="#7a5f00"/>')
        svg.texto(x + w - 18, py + 4, p, 12, 'end', fonte='Menlo, Consolas, monospace')
        pos[p] = (x + w + 4, py)
    return pos


def componente(svg, x, y, w, h, nome, detalhe, terminais, cor='#fff8e6', borda='#b7791f'):
    """Componente com terminais na borda esquerda. terminais: lista de (rótulo, dy). Devolve {rótulo: (x, y)}."""
    svg.caixa(x, y, w, h, cor, borda, 8, 2)
    svg.texto(x + w / 2 + 10, y + 22, nome, 13, 'middle', peso='bold')
    for i, linha in enumerate(detalhe.split('\n')):
        svg.texto(x + w / 2 + 10, y + 40 + 14 * i, linha, 10.5, 'middle', cor='#555')
    pos = {}
    for rot, dy in terminais:
        svg.bruto(f'<rect x="{x - 4}" y="{y + dy - 5}" width="8" height="10" fill="#888"/>')
        svg.texto(x + 8, y + dy + 4, rot, 10.5, 'start', cor='#333', fonte='Menlo, Consolas, monospace')
        pos[rot] = (x - 4, y + dy)
    return pos


def fio(svg, a, b, cor, faixa_x, rotulo=None):
    """Fio em L: sai do pino a, vai até a coluna faixa_x, sobe/desce e entra no terminal b."""
    pts = [a, (faixa_x, a[1]), (faixa_x, b[1]), b]
    svg.linha(pts, cor)
    svg.ponto(*a, cor)
    svg.ponto(*b, cor)
    if rotulo:
        svg.texto((faixa_x + b[0]) / 2, b[1] - 5, rotulo, 10, 'middle', cor=cor)


def resistor(svg, x, y, rotulo, vertical=False):
    """Resistor em zigue-zague centrado em (x, y)."""
    if vertical:
        pts = [(x, y - 22), (x, y - 14)] + [(x + (7 if i % 2 else -7), y - 14 + 4 * i) for i in range(1, 7)] + [(x, y + 14), (x, y + 22)]
        svg.texto(x + 12, y + 4, rotulo, 10.5, 'start', cor='#333')
    else:
        pts = [(x - 22, y), (x - 14, y)] + [(x - 14 + 4 * i, y + (7 if i % 2 else -7)) for i in range(1, 7)] + [(x + 14, y), (x + 22, y)]
        svg.texto(x, y - 11, rotulo, 10.5, 'middle', cor='#333')
    svg.linha(pts, '#333', 1.8)


def legenda(svg, x, y, itens):
    for i, (cor, txt) in enumerate(itens):
        svg.linha([(x, y + 18 * i), (x + 28, y + 18 * i)], cor, 3)
        svg.texto(x + 36, y + 18 * i + 4, txt, 11)


def notas(svg, x, y, linhas):
    for i, t in enumerate(linhas):
        svg.texto(x, y + 16 * i, t, 11, cor='#333')


# ----------------------------------------------------------------------------- estação

def estacao():
    s = Svg(1100, 700, 'Diagrama elétrico 1 – Estação de monitoramento (ESP32 DevKit)',
            'Botão, sensor de luz (LDR) e display de 7 segmentos catodo comum · firmware: estacao_botao_display.ino')
    pinos = ['3V3', 'GPIO34', 'GPIO23', 'GPIO13', 'GPIO14', 'GPIO27', 'GPIO26', 'GPIO25', 'GPIO33', 'GPIO32', 'GND']
    p = placa(s, 60, 90, 230, 'ESP32 DevKit V1', 'ESP32-D0WD · BLE · USB 5 V', pinos, 40)

    # LDR + resistor de 10 k (divisor de tensão)
    s.caixa(470, 100, 260, 150, '#fff8e6', '#b7791f')
    s.texto(600, 122, 'Sensor de luz (divisor de tensão)', 13, 'middle', peso='bold')
    s.texto(600, 138, 'mais luz → menor resistência do LDR → tensão maior', 10.5, 'middle', cor='#555')
    # nós do divisor
    topo, meio, base = (520, 160), (520, 200), (520, 240)
    s.bruto('<circle cx="600" cy="180" r="13" fill="none" stroke="#333" stroke-width="1.8"/>')
    s.texto(622, 184, 'LDR', 11, 'start', peso='bold')
    s.linha([(600, 160), (600, 167)], '#333', 1.8)
    s.linha([(600, 193), (600, 200)], '#333', 1.8)
    s.bruto('<path d="M584,168 l-8,-8 M588,164 l-8,-8" stroke="#e0a000" stroke-width="2"/>')
    resistor(s, 680, 220, '10 kΩ', vertical=True)
    s.linha([(520, 160), (600, 160)], COR['3V3'])
    s.linha([(520, 200), (680, 200), (680, 198)], PALETA[0])
    s.linha([(600, 200), (600, 200)], PALETA[0])
    s.linha([(520, 242), (680, 242)], COR['GND'])
    s.ponto(600, 200, PALETA[0])
    fio(s, p['3V3'], (520, 160), COR['3V3'], 400)
    fio(s, p['GPIO34'], (520, 200), PALETA[0], 380, 'ADC1')
    fio(s, p['GND'], (520, 242), COR['GND'], 360)

    # botão
    s.caixa(470, 270, 260, 70, '#fff8e6', '#b7791f')
    s.texto(600, 292, 'Botão (push button)', 13, 'middle', peso='bold')
    s.texto(600, 308, 'entre GPIO23 e GND · pull-up interno', 10.5, 'middle', cor='#555')
    s.linha([(560, 325), (585, 325)], '#333', 1.8)
    s.linha([(615, 325), (640, 325)], '#333', 1.8)
    s.linha([(585, 318), (615, 318)], '#333', 2.2)
    s.linha([(600, 318), (600, 312)], '#333', 2.2)
    fio(s, p['GPIO23'], (560, 325), PALETA[1], 420)
    s.linha([(640, 325), (760, 325), (760, 242), (680, 242)], COR['GND'])

    # display
    segs = ['a', 'b', 'c', 'd', 'e', 'f', 'g']
    term = [(f'{sg}', 40 + 30 * i) for i, sg in enumerate(segs)] + [('COM', 40 + 30 * 7)]
    d = componente(s, 520, 360, 210, 290, 'Display 7 segmentos', '1 dígito · catodo comum', term, '#f3eefe', '#6a4fb3')
    # desenho do dígito
    s.bruto('<g transform="translate(640,430)" stroke="#c62828" stroke-width="7" stroke-linecap="round">'
            '<line x1="8" y1="0" x2="48" y2="0"/><line x1="54" y1="6" x2="54" y2="56"/><line x1="54" y1="72" x2="54" y2="122"/>'
            '<line x1="8" y1="128" x2="48" y2="128"/><line x1="2" y1="72" x2="2" y2="122"/><line x1="2" y1="6" x2="2" y2="56"/>'
            '<line x1="8" y1="64" x2="48" y2="64"/></g>')
    for i, (gp, sg) in enumerate(zip(['GPIO13', 'GPIO14', 'GPIO27', 'GPIO26', 'GPIO25', 'GPIO33', 'GPIO32'], segs)):
        fio(s, p[gp], d[sg], PALETA[(i + 2) % len(PALETA)], 440 + 8 * i)
    # COM -> 150 Ω -> GND
    resistor(s, 470, d['COM'][1], '150 Ω')
    s.linha([(492, d['COM'][1]), d['COM']], '#333', 1.8)
    s.linha([(448, d['COM'][1]), (345, d['COM'][1]), (345, p['GND'][1]), p['GND']], COR['GND'])


    legenda(s, 800, 120, [(COR['3V3'], '3,3 V'), (COR['GND'], 'GND'), (PALETA[0], 'sinal analógico (LDR)'),
                          (PALETA[1], 'botão'), (PALETA[2], 'segmentos a…g')])
    notas(s, 790, 260, [
        'Observações',
        '• GPIO34 é só entrada e fica no ADC1,',
        '  que funciona com o rádio BLE ligado.',
        '• Leitura: média de 16 amostras',
        '  (analogReadMilliVolts, 11 dB) → 0–100 %.',
        '• Um resistor no COM limita a corrente',
        '  de todos os segmentos (brilho varia',
        '  um pouco com o número de segmentos).',
        '• Alimentação: USB 5 V do computador',
        '  ou carregador (regulador da placa).',
        '• A estação fala com o nó de internet',
        '  por BLE (sem fios até o nó).',
        '• LED azul da própria placa (GPIO2):',
        '  comando "led on/off".',
    ])
    s.salvar('estacao.svg')


# ----------------------------------------------------------------------------- nó Heltec

def no_heltec():
    s = Svg(1100, 620, 'Diagrama elétrico 2 – Nó de internet (Heltec WiFi LoRa 32 V3)',
            'Rádio SX1262, OLED e carregador de bateria já vêm na placa · firmware: firmware_no/')
    pinos = ['3V3', 'GND', 'GPIO4', 'GPIO5', 'GPIO6', 'GPIO7', 'VBAT (SH1.25)', 'IPEX (antena)']
    p = placa(s, 60, 90, 270, 'Heltec WiFi LoRa 32 V3', 'ESP32-S3 + SX1262 + OLED 0,96"', pinos, 48)
    sd = componente(s, 560, 100, 230, 240, 'Módulo micro SD', 'Eletrogate H8-003\n(sem regulador: só 3,3 V)',
                    [('3V3', 70), ('GND', 100), ('CS', 130), ('SCK', 160), ('MOSI', 190), ('MISO', 220)])
    for i, (a, b, c) in enumerate([('3V3', '3V3', COR['3V3']), ('GND', 'GND', COR['GND']), ('GPIO4', 'CS', PALETA[0]),
                                   ('GPIO5', 'SCK', PALETA[1]), ('GPIO6', 'MOSI', PALETA[2]), ('GPIO7', 'MISO', PALETA[3])]):
        fio(s, p[a], sd[b], c, 400 + 14 * i)
    by = p['VBAT (SH1.25)'][1] - 30   # '+' na mesma altura do pino VBAT: fio reto, sem cruzar o MISO
    bat = componente(s, 560, by, 230, 78, 'Bateria Li-Po 3,7 V', '1000 mAh, com proteção (PCM)\nconector SH1.25 de 2 vias',
                     [('+', 30), ('−', 58)], '#fde9e9', '#c0504d')
    fio(s, p['VBAT (SH1.25)'], bat['+'], COR['VBAT'], 470)
    s.texto(450, p['VBAT (SH1.25)'][1] - 6, 'confira a polaridade!', 10, 'middle', cor=COR['VBAT'])
    s.linha([bat['−'], (500, bat['−'][1]), (500, p['VBAT (SH1.25)'][1] + 10), (p['VBAT (SH1.25)'][0], p['VBAT (SH1.25)'][1] + 10)], COR['GND'])
    ant = componente(s, 560, by + 100, 230, 60, 'Antena 915 MHz', 'U.FL/IPEX · nunca transmita sem ela', [('RF', 30)], '#e9f5e9', '#4f8a3c')
    fio(s, p['IPEX (antena)'], ant['RF'], '#555', 520)
    notas(s, 830, 120, [
        'Observações',
        '• Rádio no barramento HSPI (interno);',
        '  cartão SD no FSPI (GPIO 4–7, J3).',
        '• Fios do SD curtos (até ~10 cm);',
        '  barra de pinos soldada.',
        '• Bateria: Li-Po 1 célula no conector',
        '  SH1.25 da placa; a Heltec carrega',
        '  pelo USB-C. Nunca ligar a bateria',
        '  nos pinos 3V3 ou 5V do header.',
        '• Polaridade conferida com multímetro',
        '  (ver docs/bateria_heltec.md).',
        '• Wi-Fi do próprio ESP32-S3 leva o',
        '  MQTT/TLS até o EMQX Cloud.',
    ])
    s.salvar('no_internet_heltec.svg')


# ----------------------------------------------------------------------------- nó ESP32 + SX1276

def no_sx1276():
    s = Svg(1100, 640, 'Diagrama elétrico 3 – Nó LoRa (ESP32 + módulo SX1276)',
            'Placa ESP32 com rádio SX1276 · firmware: firmware_no_esp32/ · SD compartilha o SPI do rádio (CS próprio)')
    pinos = ['3V3', 'GND', 'GPIO5', 'GPIO19', 'GPIO27', 'GPIO18', 'GPIO14', 'GPIO26', 'GPIO13']
    p = placa(s, 60, 90, 250, 'ESP32 (D0WD)', 'BLE + Wi-Fi · USB 5 V', pinos, 46)
    r = componente(s, 600, 100, 230, 270, 'Rádio LoRa SX1276', '915 MHz · PA_BOOST até 20 dBm',
                   [('3V3', 70), ('GND', 95), ('SCK', 120), ('MISO', 145), ('MOSI', 170), ('NSS', 195), ('RST', 220), ('DIO0', 245)])
    ligs = [('3V3', '3V3', COR['3V3']), ('GND', 'GND', COR['GND']), ('GPIO5', 'SCK', PALETA[1]), ('GPIO19', 'MISO', PALETA[3]),
            ('GPIO27', 'MOSI', PALETA[2]), ('GPIO18', 'NSS', PALETA[0]), ('GPIO14', 'RST', PALETA[4]), ('GPIO26', 'DIO0', PALETA[5])]
    for i, (a, b, c) in enumerate(ligs):
        fio(s, p[a], r[b], c, 380 + 16 * i)
    sd = componente(s, 600, 400, 230, 190, 'Módulo micro SD (opcional)', 'mesmo barramento SPI do rádio\n(VSPI) · CS = GPIO13',
                    [('3V3', 70), ('GND', 92), ('SCK', 114), ('MISO', 136), ('MOSI', 158), ('CS', 180)], '#f4f4f4', '#999')
    for i, (rot, cor) in enumerate([('3V3', COR['3V3']), ('GND', COR['GND']), ('SCK', PALETA[1]), ('MISO', PALETA[3]), ('MOSI', PALETA[2])]):
        x = 560 - 10 * i
        s.linha([(x, r[rot][1]), (x, sd[rot][1]), sd[rot]], cor, 1.6, tracejado=True)
        s.ponto(x, r[rot][1], cor)
    fio(s, p['GPIO13'], sd['CS'], PALETA[6], 370)
    notas(s, 870, 120, [
        'Observações',
        '• Pinos do rádio conforme a pinagem',
        '  da placa usada (fornecida pelo',
        '  fabricante); só o SD é externo.',
        '• DIO0 avisa RxDone/TxDone/CadDone;',
        '  DIO1 não está ligado (o resultado',
        '  do CAD é lido do registrador).',
        '• GPIO 6–11 são da flash: não usar.',
        '• SD tracejado: previsto, ainda sem',
        '  funcionar (cartão não respondeu);',
        '  o nó funciona sem ele (LittleFS).',
        '• Antena de 915 MHz sempre ligada.',
    ])
    s.salvar('no_esp32_sx1276.svg')


if __name__ == '__main__':
    estacao()
    no_heltec()
    no_sx1276()
