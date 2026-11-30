#!/usr/bin/env python3
"""Gera as fotos e vídeos de teste dos agentes em ../midias (com catalogo.json).

As fotos são desenhos simples (nada de pessoas ou marcas), já no tamanho que o
aplicativo produz depois de comprimir: 1280 px, JPEG qualidade 70. Os vídeos
saem em 960x540, H.264, 6 s. Precisa de Pillow e ffmpeg.
"""
import json
import math
import random
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

DESTINO = Path(__file__).resolve().parent.parent / "midias"
L, A = 1280, 960


def fonte(tam):
    for c in ("/usr/share/fonts/TTF/DejaVuSans-Bold.ttf", "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
        if Path(c).exists():
            return ImageFont.truetype(c, tam)
    return ImageFont.load_default(tam)


def degrade(d, topo, base, y0=0, y1=A):
    for y in range(y0, y1):
        t = (y - y0) / max(1, y1 - y0)
        d.line([(0, y), (L, y)], fill=tuple(int(topo[i] + (base[i] - topo[i]) * t) for i in range(3)))


def por_do_sol():
    im = Image.new("RGB", (L, A)); d = ImageDraw.Draw(im)
    degrade(d, (40, 30, 90), (255, 150, 60), 0, 620)
    d.ellipse((520, 430, 760, 670), fill=(255, 230, 140))
    d.rectangle((0, 620, L, A), fill=(25, 20, 40))
    random.seed(3)
    x = 0
    while x < L:
        w, h = random.randint(70, 150), random.randint(120, 330)
        d.rectangle((x, 620 - h, x + w, 640), fill=(25, 20, 40))
        for jy in range(620 - h + 20, 610, 40):
            for jx in range(x + 12, x + w - 12, 28):
                if random.random() < 0.4:
                    d.rectangle((jx, jy, jx + 12, jy + 18), fill=(255, 215, 120))
        x += w + random.randint(4, 24)
    return im


def quadro():
    im = Image.new("RGB", (L, A), (30, 70, 55)); d = ImageDraw.Draw(im)
    d.rectangle((20, 20, L - 20, A - 20), outline=(150, 110, 70), width=22)
    f = fonte(70)
    linhas = ["F = m · a", "E = m · c^2", "V = R · I", "P = V · I", "T = 2 pi raiz(L/g)", "f = 1 / T"]
    for i, t in enumerate(linhas):
        d.text((120 + (i % 2) * 90, 100 + i * 120), t, font=f, fill=(240, 240, 235))
    d.line((100, 880, 600, 870), fill=(240, 240, 235), width=5)
    return im.filter(ImageFilter.GaussianBlur(0.6))


def cafe():
    im = Image.new("RGB", (L, A), (140, 100, 70)); d = ImageDraw.Draw(im)
    for y in range(0, A, 60):
        d.line([(0, y), (L, y + 20)], fill=(125, 88, 60), width=4)
    d.ellipse((330, 560, 950, 800), fill=(235, 235, 230))
    d.ellipse((400, 590, 880, 760), fill=(70, 40, 25))
    d.rectangle((420, 330, 860, 700), fill=(240, 240, 238))
    d.ellipse((420, 640, 860, 740), fill=(240, 240, 238))
    d.ellipse((420, 300, 860, 400), fill=(60, 35, 22))
    d.arc((820, 420, 1000, 620), -80, 90, fill=(240, 240, 238), width=34)
    for k in range(3):
        pts = [(560 + k * 90 + 30 * math.sin(i / 2 + k), 280 - i * 14) for i in range(14)]
        d.line(pts, fill=(235, 235, 235), width=10)
    return im


def bicicletario():
    im = Image.new("RGB", (L, A), (170, 185, 200)); d = ImageDraw.Draw(im)
    d.rectangle((0, 640, L, A), fill=(105, 105, 110))
    d.rectangle((0, 300, L, 380), fill=(90, 90, 95))
    cores = [(200, 50, 50), (50, 100, 200), (230, 170, 30), (40, 150, 90), (140, 60, 170)]
    for i in range(5):
        x = 80 + i * 240; c = cores[i]
        d.ellipse((x, 600, x + 150, 750), outline=(25, 25, 25), width=12)
        d.ellipse((x + 130, 600, x + 280, 750), outline=(25, 25, 25), width=12)
        d.line([(x + 75, 675), (x + 130, 560), (x + 205, 675), (x + 75, 675)], fill=c, width=12)
        d.line([(x + 130, 560), (x + 180, 560)], fill=(25, 25, 25), width=10)
        d.line([(x + 205, 675), (x + 215, 540), (x + 245, 535)], fill=(25, 25, 25), width=10)
    return im


def grafico():
    im = Image.new("RGB", (L, A), (250, 250, 247)); d = ImageDraw.Draw(im)
    d.line((140, 120, 140, 800), fill=(30, 30, 30), width=6); d.line((140, 800, 1200, 800), fill=(30, 30, 30), width=6)
    f = fonte(44)
    d.text((170, 40), "Temperatura (°C) ao longo do dia", font=f, fill=(30, 30, 30))
    valores = [17, 16, 18, 22, 26, 29, 31, 30, 27, 23, 20]
    for i, v in enumerate(valores):
        x = 190 + i * 90
        d.rectangle((x, 800 - v * 20, x + 60, 800), fill=(40 + v * 5, 110, 200 - v * 4))
        d.text((x + 5, 810), f"{6 + i * 2}h", font=fonte(28), fill=(30, 30, 30))
    return im


def gramado():
    im = Image.new("RGB", (L, A)); d = ImageDraw.Draw(im)
    degrade(d, (120, 180, 240), (210, 235, 255), 0, 520)
    d.rectangle((0, 520, L, A), fill=(70, 150, 70))
    for k in range(0, L, 48):
        d.line([(k, 520), (k - 200 + (k % 7) * 30, A)], fill=(60, 138, 62), width=3)
    for x, s in ((200, 1.0), (620, 1.3), (1030, 0.9)):
        d.rectangle((x - 22 * s, 430, x + 22 * s, 600), fill=(100, 70, 40))
        d.ellipse((x - 130 * s, 230, x + 130 * s, 470), fill=(40, 120, 50))
    d.ellipse((1040, 70, 1150, 180), fill=(255, 235, 140))
    return im


def circuito():
    im = Image.new("RGB", (L, A), (20, 95, 60)); d = ImageDraw.Draw(im)
    random.seed(5)
    for _ in range(26):
        x, y = random.randint(40, L - 200), random.randint(40, A - 40)
        pts = [(x, y), (x + random.randint(60, 200), y), (x + random.randint(60, 200), y + random.randint(-120, 120))]
        d.line(pts, fill=(210, 190, 90), width=8)
    d.rectangle((420, 330, 700, 560), fill=(25, 25, 28))
    for i in range(8):
        d.rectangle((400, 350 + i * 28, 420, 366 + i * 28), fill=(190, 190, 195))
        d.rectangle((700, 350 + i * 28, 720, 366 + i * 28), fill=(190, 190, 195))
    d.text((470, 420), "ESP32", font=fonte(60), fill=(220, 220, 220))
    d.ellipse((900, 300, 1000, 400), fill=(255, 60, 40))
    d.rectangle((935, 400, 965, 520), fill=(190, 190, 195))
    d.rectangle((140, 640, 340, 760), fill=(30, 60, 160))
    return im


def chuva():
    im = Image.new("RGB", (L, A)); d = ImageDraw.Draw(im)
    degrade(d, (70, 80, 95), (150, 160, 170))
    random.seed(9)
    for _ in range(420):
        x, y = random.randint(0, L), random.randint(0, A)
        d.line((x, y, x - 14, y + 52), fill=(210, 220, 235), width=3)
    d.rectangle((0, 780, L, A), fill=(95, 100, 110))
    for i, c in enumerate([(200, 40, 60), (40, 90, 190), (240, 190, 40)]):
        x = 220 + i * 360
        d.pieslice((x - 190, 380, x + 190, 760), 180, 360, fill=c)
        d.line((x, 570, x, 760), fill=(30, 30, 30), width=9)
    return im


FOTOS = [
    ("por_do_sol", por_do_sol, "pôr do sol alaranjado atrás dos prédios do campus"),
    ("quadro", quadro, "quadro-verde cheio de fórmulas de física escritas a giz"),
    ("cafe", cafe, "xícara de café fumegando sobre uma mesa de madeira"),
    ("bicicletario", bicicletario, "bicicletário com cinco bicicletas coloridas estacionadas"),
    ("grafico", grafico, "gráfico de barras com a temperatura ao longo do dia, máxima de 31 °C às 18h"),
    ("gramado", gramado, "gramado central do campus com três árvores num dia de sol"),
    ("circuito", circuito, "placa de circuito verde com um chip ESP32, um LED vermelho e uma bateria"),
    ("chuva", chuva, "chuva forte e três guarda-chuvas coloridos na entrada do prédio"),
]

VIDEOS = [
    ("video_teste", "testsrc2=size=960x540:rate=24:duration=6", "vídeo de 6 s com um padrão colorido de teste, relógio e contador"),
    ("video_fractal", "mandelbrot=size=960x540:rate=24", "vídeo de 6 s com um zoom animado num fractal colorido"),
]


# ---------------------------------------------------------------- fotos de perfil

def retrato(i, fundo, pele, cabelo, camisa, extra):
    """Desenho simples de uma pessoa, 256x256 (o que o aplicativo mandaria depois de reduzir)."""
    T = 256
    im = Image.new("RGB", (T, T), fundo); d = ImageDraw.Draw(im)
    d.ellipse((28, 178, 228, 360), fill=camisa)                      # ombros
    d.rectangle((108, 150, 148, 196), fill=pele)                      # pescoço
    extra("tras", d)
    d.ellipse((66, 52, 190, 188), fill=pele)                          # rosto
    extra("cabelo", d)
    for x in (104, 152):                                              # olhos
        d.ellipse((x - 7, 112, x + 7, 128), fill=(255, 255, 255)); d.ellipse((x - 3, 116, x + 4, 125), fill=(30, 30, 30))
    d.arc((100, 130, 156, 170), 20, 160, fill=(120, 50, 50), width=4)  # sorriso
    extra("frente", d)
    return im


def avatares():
    def marina(etapa, d):
        if etapa == "tras": d.ellipse((52, 36, 204, 220), fill=(90, 50, 30))
        if etapa == "cabelo": d.pieslice((60, 40, 196, 150), 180, 360, fill=(90, 50, 30))
        if etapa == "frente":
            for x in (104, 152): d.ellipse((x - 17, 106, x + 17, 134), outline=(40, 40, 60), width=4)
            d.line((121, 120, 135, 120), fill=(40, 40, 60), width=4)
    def jorge(etapa, d):
        if etapa == "cabelo":
            d.pieslice((64, 46, 192, 130), 180, 360, fill=(190, 190, 195))
            d.rectangle((66, 52, 190, 70), fill=(60, 80, 130))                 # boné
            d.rectangle((120, 62, 226, 76), fill=(60, 80, 130))
        if etapa == "frente": d.rectangle((98, 146, 158, 156), fill=(170, 170, 175))  # bigode
    def helena(etapa, d):
        if etapa == "tras": d.ellipse((96, 14, 160, 70), fill=(60, 40, 30))         # coque
        if etapa == "cabelo": d.pieslice((62, 40, 194, 150), 185, 355, fill=(60, 40, 30))
        if etapa == "frente":
            for x in (104, 152): d.rectangle((x - 18, 104, x + 18, 134), outline=(160, 40, 60), width=4)
            d.line((122, 118, 134, 118), fill=(160, 40, 60), width=4)
    def caio(etapa, d):
        if etapa == "cabelo":
            for (a, b, c, e) in ((66, 40, 118, 100), (108, 30, 168, 90), (140, 42, 196, 106)):
                d.ellipse((a, b, c, e), fill=(30, 25, 25))
        if etapa == "tras": d.ellipse((70, 170, 186, 250), fill=(70, 110, 70))      # capuz
    def dani(etapa, d):
        if etapa == "cabelo":
            d.pieslice((58, 34, 198, 150), 180, 360, fill=(250, 200, 30))            # capacete
            d.rectangle((58, 92, 198, 102), fill=(220, 160, 20))
            for x in (92, 128, 164): d.line((x, 50, x, 90), fill=(220, 160, 20), width=5)
    def rafa(etapa, d):
        if etapa == "cabelo": d.pieslice((64, 44, 192, 140), 180, 360, fill=(40, 40, 50))
        if etapa == "frente":
            d.arc((58, 40, 198, 170), 180, 360, fill=(30, 30, 30), width=9)           # fone
            d.rounded_rectangle((52, 100, 76, 146), 8, fill=(30, 30, 30)); d.rounded_rectangle((180, 100, 204, 146), 8, fill=(30, 30, 30))
            d.line((192, 100, 214, 40), fill=(30, 30, 30), width=4); d.ellipse((208, 32, 222, 46), fill=(255, 60, 40))  # antena
    dados = [
        ((250, 214, 190), (232, 190, 160), None, (200, 70, 110), marina),
        ((196, 220, 235), (205, 150, 115), None, (80, 120, 90), jorge),
        ((222, 205, 240), (240, 205, 175), None, (110, 70, 150), helena),
        ((255, 226, 190), (150, 100, 70), None, (60, 100, 60), caio),
        ((190, 232, 220), (225, 180, 145), None, (230, 90, 40), dani),
        ((215, 225, 245), (210, 165, 130), None, (60, 90, 170), rafa),
    ]
    for i, (fundo, pele, _, camisa, fn) in enumerate(dados, 1):
        retrato(i, fundo, pele, None, camisa, fn).save(DESTINO / f"avatar_{i}.jpg", "JPEG", quality=80)
    print(f"{len(dados)} fotos de perfil")


def main():
    DESTINO.mkdir(parents=True, exist_ok=True)
    avatares()
    catalogo = []
    for nome, fn, desc in FOTOS:
        arq = DESTINO / f"{nome}.jpg"
        fn().save(arq, "JPEG", quality=70)
        catalogo.append({"id": nome, "arquivo": arq.name, "tipo": "foto", "descricao": desc})
    for nome, filtro, desc in VIDEOS:
        arq = DESTINO / f"{nome}.mp4"
        cmd = ["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", filtro,
               "-f", "lavfi", "-i", "sine=frequency=440:duration=6", "-t", "6",
               "-c:v", "libx264", "-b:v", "700k", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "48k",
               "-ac", "1", "-movflags", "+faststart", str(arq)]
        subprocess.run(cmd, check=True)
        catalogo.append({"id": nome, "arquivo": arq.name, "tipo": "video", "descricao": desc})
    (DESTINO / "catalogo.json").write_text(json.dumps(catalogo, ensure_ascii=False, indent=2))
    for c in catalogo:
        print(f"{c['id']:14s} {(DESTINO / c['arquivo']).stat().st_size // 1024:5d} kB  {c['descricao']}")


if __name__ == "__main__":
    main()
