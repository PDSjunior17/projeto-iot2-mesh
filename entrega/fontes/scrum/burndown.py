#!/usr/bin/env python3
"""Gráfico de burndown do projeto (SVG), a partir dos pontos do backlog em scrum.md.

    python3 burndown.py      # cria burndown.svg

Pontos concluídos por sprint (soma das histórias "Pronto" de cada sprint no backlog).
"""
from pathlib import Path

TOTAL = 160
SPRINTS = [  # (rótulo, data de fim, pontos concluídos na sprint)
    ('Início', '31/08', 0),
    ('Sprint 1', '28/09', 18),
    ('Sprint 2', '26/10', 37),
    ('Sprint 3', '30/11', 66),
    ('Sprint 4', '15/12', 36),
]

W, H = 760, 420
ML, MR, MT, MB = 70, 30, 60, 70
pw, ph = W - ML - MR, H - MT - MB
x = lambda i: ML + pw * i / (len(SPRINTS) - 1)
y = lambda v: MT + ph * (1 - v / TOTAL)

restante, real = TOTAL, []
for _, _, feito in SPRINTS:
    restante -= feito
    real.append(restante)

el = [f'<rect width="100%" height="100%" fill="white"/>',
      f'<text x="{W/2}" y="30" font-family="Helvetica, Arial" font-size="17" font-weight="bold" text-anchor="middle">Burndown do projeto (pontos de história restantes)</text>']
for v in range(0, TOTAL + 1, 40):
    el.append(f'<line x1="{ML}" x2="{W-MR}" y1="{y(v):.1f}" y2="{y(v):.1f}" stroke="#dde3ea"/>')
    el.append(f'<text x="{ML-10}" y="{y(v)+4:.1f}" font-family="Helvetica, Arial" font-size="11" text-anchor="end" fill="#555">{v}</text>')
for i, (rot, data, _) in enumerate(SPRINTS):
    el.append(f'<text x="{x(i):.1f}" y="{H-MB+20}" font-family="Helvetica, Arial" font-size="12" text-anchor="middle">{rot}</text>')
    el.append(f'<text x="{x(i):.1f}" y="{H-MB+36}" font-family="Helvetica, Arial" font-size="10.5" text-anchor="middle" fill="#666">{data}</text>')
ideal = ' '.join(f'{x(i):.1f},{y(TOTAL * (1 - i / (len(SPRINTS) - 1))):.1f}' for i in range(len(SPRINTS)))
el.append(f'<polyline points="{ideal}" fill="none" stroke="#9aa5b1" stroke-width="2" stroke-dasharray="6 5"/>')
pts = ' '.join(f'{x(i):.1f},{y(v):.1f}' for i, v in enumerate(real))
el.append(f'<polyline points="{pts}" fill="none" stroke="#2e5da8" stroke-width="3"/>')
for i, v in enumerate(real):
    el.append(f'<circle cx="{x(i):.1f}" cy="{y(v):.1f}" r="5" fill="#2e5da8"/>')
    el.append(f'<text x="{x(i)+8:.1f}" y="{y(v)-8:.1f}" font-family="Helvetica, Arial" font-size="12" fill="#2e5da8" font-weight="bold">{v}</text>')
el.append(f'<line x1="{W-250}" x2="{W-222}" y1="{MT-8}" y2="{MT-8}" stroke="#2e5da8" stroke-width="3"/>'
          f'<text x="{W-216}" y="{MT-4}" font-family="Helvetica, Arial" font-size="11">real</text>'
          f'<line x1="{W-170}" x2="{W-142}" y1="{MT-8}" y2="{MT-8}" stroke="#9aa5b1" stroke-width="2" stroke-dasharray="6 5"/>'
          f'<text x="{W-136}" y="{MT-4}" font-family="Helvetica, Arial" font-size="11">ideal (linear)</text>')
Path(__file__).with_name('burndown.svg').write_text(
    f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">' + ''.join(el) + '</svg>\n', encoding='utf-8')
print('gerado burndown.svg; restantes:', real)
