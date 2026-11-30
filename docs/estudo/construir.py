#!/usr/bin/env python3
"""Monta o livro de estudo e o gabarito em PDF.

  python3 construir.py            # gera os dois PDFs em docs/
Dependências: weasyprint markdown pygments pymdown-extensions.
Marcadores nos .md:  {{ref:id|detalhe}}  expande para título, URL e status da fonte.
"""
import html, json, re, sys
from datetime import date
from pathlib import Path

import markdown
from pygments.formatters import HtmlFormatter
from weasyprint import CSS, HTML

import fontes

AQUI = Path(__file__).resolve().parent
DOCS = AQUI.parent
STATUS = json.loads((AQUI / 'fontes_status.json').read_text())
EXT = ['tables', 'pymdownx.superfences', 'pymdownx.highlight', 'admonition', 'attr_list', 'sane_lists']
CFG = {'pymdownx.highlight': {'guess_lang': False, 'css_class': 'codehilite', 'use_pygments': True}}


def ref(m):
    k, _, det = m.group(1).partition('|')
    if k not in fontes.F:
        raise SystemExit(f'referência desconhecida: {k}')
    t, url, _ = fontes.F[k]
    st = STATUS.get(k, {}).get('status', 'NÃO_VERIFICADO')
    cls = 'v' if st == 'VERIFICADO' else 'nv'
    d = f' ({html.escape(det.strip())})' if det.strip() else ''
    return f'<span class="ref">{html.escape(t)}{d}. <a href="{url}">{html.escape(url)}</a> <span class="badge {cls}">{st}</span></span>'


def modos(h):
    for rot, cls in (('GUIADO', 'g'), ('EXPLORADOR', 'e'), ('SEM CONSULTA', 's')):
        h = h.replace(f'[{rot}]', f'<span class="modo {cls}">{rot}</span>')
    return h


def slug(s):
    s = html.unescape(re.sub(r'<[^>]+>', '', s)).lower()
    for a, b in zip('áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'):
        s = s.replace(a, b)
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')[:50]


def ler_ordem(nome):
    itens = []
    for l in (AQUI / nome).read_text(encoding='utf-8').splitlines():
        l = l.strip()
        if l and not l.startswith('#'):
            t, _, r = l.partition(':')
            itens.append((t.strip(), r.strip()))
    return itens


def montar(ordem_arq, saida, titulo, subtitulo, rodape, gab=False):
    corpo, toc = [], []
    n = 0
    ap = 0
    for tipo, valor in ler_ordem(ordem_arq):
        if tipo == 'parte':
            rot, _, desc = valor.partition('|')
            tt, _, tx = desc.partition('|')
            corpo.append(f'<div class="parte"><div class="p">{html.escape(rot)}</div><div class="t">{html.escape(tt)}</div><div class="d">{html.escape(tx)}</div></div>')
            toc.append(('parte', f'{rot} — {tt}', ''))
            continue
        md = (AQUI / valor.strip()).read_text(encoding='utf-8')
        md = re.sub(r'\[([^\]]+)\]\((?!https?://|#)[^)]*\)', r'\1', md)
        md = re.sub(r'\{\{ref:([^}]+)\}\}', ref, md)
        ls, ant, dentro = [], '', False
        for l in md.split('\n'):
            if l.startswith('```'):
                dentro = not dentro
            if not dentro and re.match(r'^(\d+\.|[-*]) ', l) and ant.strip() and not re.match(r'^\s*(\d+\.|[-*]) ', ant) and not ant.startswith('    '):
                ls.append('')
            if not dentro and re.match(r'^\([a-g]\) ', l) and ant.strip():
                ls.append('')
            ls.append(l)
            ant = l
        md = '\n'.join(ls)
        if tipo == 'modulo':
            n += 1
            rot, pref = f'Módulo {n}', str(n)
        elif tipo == 'apendice':
            ap += 1
            rot, pref = f'Apêndice {chr(64 + ap)}', chr(64 + ap)
        else:
            rot, pref = '', 'x'
        h = modos(markdown.markdown(md, extensions=EXT, extension_configs=CFG))
        sec = [0]

        def tit(m):
            nv, at, tx = m.group(1), m.group(2), m.group(3)
            i = f'{pref}-{slug(tx)}'
            if nv == '1':
                lab = f'{rot} — ' if rot else ''
                toc.append(('n1', lab + re.sub('<[^>]+>', '', tx), i))
                num = f'<span class="num">{rot}</span> — ' if rot else ''
                return f'<h1 id="{i}">{num}{tx}</h1>'
            if nv == '2':
                sec[0] += 1
                if rot:
                    toc.append(('n2', f'{sec[0]}. {re.sub("<[^>]+>", "", tx)}', i))
                    return f'<h2 id="{i}">{sec[0]}. {tx}</h2>'
                toc.append(('n2', re.sub('<[^>]+>', '', tx), i))
            return f'<h{nv} id="{i}">{tx}</h{nv}>'

        h = re.sub(r'<h([1-3])([^>]*)>(.*?)</h\1>', tit, h, flags=re.S)
        corpo.append(h)
    sm = ['<div class="sumario"><h1 style="string-set:capitulo \'Sumário\'">Sumário</h1><ul>']
    for t, tx, i in toc:
        sm.append(f'<li class="parte-i"><a>{html.escape(tx)}</a></li>' if t == 'parte' else f'<li class="{t}"><a href="#{i}">{html.escape(tx)}</a></li>')
    sm.append('</ul></div>')
    hoje = date.today().strftime('%d/%m/%Y')
    capa = (f'<div class="capa{" gab" if gab else ""}"><div class="etiqueta">{html.escape(titulo)}</div><h1>{html.escape(subtitulo)}</h1>'
            f'<div class="sub">{html.escape(rodape)}</div><div class="rodape">Versão de {hoje}<br>Material de estudo gerado com o método do gerador de livros de estudo.<br>'
            'O conteúdo pode conter erros: confira as referências e os gabaritos (veja a Apresentação).</div></div>')
    pyg = HtmlFormatter(style='default').get_style_defs('.codehilite')
    doc = f'<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>{html.escape(subtitulo)}</title></head><body>{capa}{"".join(sm)}{"".join(corpo)}</body></html>'
    HTML(string=doc, base_url=str(AQUI)).write_pdf(saida, stylesheets=[CSS(filename=str(AQUI / 'estilo.css')), CSS(string=pyg)])
    print('gerado:', saida, f'({saida.stat().st_size // 1024} kB)')


if __name__ == '__main__':
    montar('ordem_livro.txt', DOCS / 'livro_de_estudo_rede_lora.pdf', 'Livro de estudo',
           'Tecnologias da Rede LoRa: do zero até refazer e expandir o projeto',
           'Teoria derivada dos primeiros princípios, exercícios, projetos e comparação com projetos semelhantes.')
    if (AQUI / 'ordem_gabarito.txt').exists():
        montar('ordem_gabarito.txt', DOCS / 'livro_de_estudo_gabarito.pdf', 'Gabarito',
               'Gabarito do livro de estudo: não leia antes de tentar',
               'Respostas, raciocínio e como conferir. Use só depois de tentar cada atividade sem consulta.', gab=True)
