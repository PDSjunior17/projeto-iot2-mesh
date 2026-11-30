#!/usr/bin/env python3
"""Gera um PDF a partir de uma pasta com `ordem.txt` e arquivos .md.

  construir.py <pasta> <saida.pdf>

`ordem.txt`: primeira linha `titulo: ...`, segunda `subtitulo: ...`, terceira `etiqueta: ...`; depois um .md por linha.
No texto: {{fig:nome|Legenda}} (diagrama de figuras.py) sozinho numa linha.
"""
import html
import re
import sys
from datetime import date
from pathlib import Path

import markdown
from pygments.formatters import HtmlFormatter
from weasyprint import CSS, HTML

sys.path.insert(0, str(Path(__file__).resolve().parent))
import figuras

AQUI = Path(__file__).resolve().parent
EXT = ['tables', 'pymdownx.superfences', 'pymdownx.highlight', 'admonition', 'attr_list', 'sane_lists']
CFG = {'pymdownx.highlight': {'guess_lang': False, 'css_class': 'codehilite', 'use_pygments': True}}


def slug(s):
    s = html.unescape(re.sub(r'<[^>]+>', '', s)).lower()
    for a, b in zip('áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'):
        s = s.replace(a, b)
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')[:60]


def main(pasta, saida):
    pasta = Path(pasta).resolve()
    meta, arquivos = {}, []
    for l in (pasta / 'ordem.txt').read_text(encoding='utf-8').splitlines():
        l = l.strip()
        if not l or l.startswith('#'):
            continue
        k, _, v = l.partition(':')
        if k in ('titulo', 'subtitulo', 'etiqueta', 'rodape'):
            meta[k] = v.strip()
        else:
            arquivos.append(l)
    corpo, toc, cap = [], [], 0
    for arq in arquivos:
        md = (pasta / arq).read_text(encoding='utf-8')
        md = re.sub(r'\[([^\]]+)\]\((?!https?://|#)[^)]*\)', r'\1', md)
        cap += 1
        n = [0]

        def fig(m):
            nome, _, leg = m.group(1).partition('|')
            n[0] += 1
            return f'\n<figure class="fig">{figuras.FIGURAS[nome.strip()]()}<figcaption>Figura {cap}.{n[0]} — {html.escape(leg.strip())}</figcaption></figure>\n'

        md = re.sub(r'^\{\{fig:([^}]+)\}\}\s*$', fig, md, flags=re.M)
        # linha em branco antes de lista que segue parágrafo
        ls, ant, dentro = [], '', False
        for l in md.split('\n'):
            if l.startswith('```'):
                dentro = not dentro
            if not dentro and re.match(r'^(\d+\.|[-*]) ', l) and ant.strip() and not re.match(r'^\s*(\d+\.|[-*]) ', ant) and not ant.startswith('|'):
                ls.append('')
            ls.append(l)
            ant = l
        h = markdown.markdown('\n'.join(ls), extensions=EXT, extension_configs=CFG)
        sec = [0]

        def tit(m):
            nivel, attrs, texto = m.group(1), m.group(2), m.group(3)
            i = f'{cap}-{slug(texto)}'
            plano = re.sub('<[^>]+>', '', texto)
            if nivel == '1':
                toc.append(('n1', f'{cap}. {plano}', i))
                return f'<h1 id="{i}"><span class="num">{cap}</span> {texto}</h1>'
            if nivel == '2':
                sec[0] += 1
                toc.append(('n2', f'{cap}.{sec[0]} {plano}', i))
                return f'<h2 id="{i}">{cap}.{sec[0]} {texto}</h2>'
            return f'<h{nivel} id="{i}">{texto}</h{nivel}>'

        corpo.append(re.sub(r'<h([1-3])([^>]*)>(.*?)</h\1>', tit, h, flags=re.S))
    sumario = ['<div class="sumario"><h1 style="string-set:capitulo \'Sumário\'">Sumário</h1><ul>']
    for t, texto, i in toc:
        sumario.append(f'<li class="{t}"><a href="#{i}">{html.escape(texto)}</a></li>')
    sumario.append('</ul></div>')
    capa = (f'<div class="capa"><div class="etiqueta">{html.escape(meta.get("etiqueta", "Documento"))}</div><h1>{html.escape(meta["titulo"])}</h1>'
            f'<div class="sub">{html.escape(meta.get("subtitulo", ""))}</div>'
            f'<div class="rodape">{html.escape(meta.get("rodape", "Projeto de Internet das Coisas · Rede LoRa"))}<br>Versão de {date.today():%d/%m/%Y}</div></div>')
    pyg = HtmlFormatter(style='default').get_style_defs('.codehilite')
    doc = f'<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>{html.escape(meta["titulo"])}</title></head><body>{capa}{"".join(sumario)}{"".join(corpo)}</body></html>'
    HTML(string=doc, base_url=str(pasta)).write_pdf(saida, stylesheets=[CSS(filename=str(AQUI / 'estilo.css')), CSS(string=pyg)])
    print('gerado:', saida, Path(saida).stat().st_size // 1024, 'kB')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
