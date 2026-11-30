#!/usr/bin/env python3
"""Monta o guia completo em PDF a partir dos capítulos em Markdown.

  python3 construir.py [saida.pdf]

Dependências (num ambiente virtual): weasyprint, markdown, pygments.
Ordem e títulos das partes: arquivo `ordem.txt`. Figuras: `figuras.py`
(marcador {{fig:nome|Legenda}} numa linha sozinha).
"""
import html
import re
import sys
from datetime import date
from pathlib import Path

import markdown
from pygments.formatters import HtmlFormatter
from weasyprint import CSS, HTML

import figuras

AQUI = Path(__file__).resolve().parent
SAIDA = Path(sys.argv[1]) if len(sys.argv) > 1 else AQUI.parent / 'guia_completo_rede_lora.pdf'

EXT = ['tables', 'pymdownx.superfences', 'pymdownx.highlight', 'admonition', 'attr_list', 'sane_lists']
EXT_CFG = {'pymdownx.highlight': {'guess_lang': False, 'css_class': 'codehilite', 'use_pygments': True}}


def ler_ordem():
    itens = []
    for linha in (AQUI / 'ordem.txt').read_text(encoding='utf-8').splitlines():
        linha = linha.strip()
        if not linha or linha.startswith('#'):
            continue
        tipo, _, resto = linha.partition(':')
        itens.append((tipo.strip(), resto.strip()))
    return itens


def slug(s):
    s = re.sub(r'<[^>]+>', '', s)
    s = html.unescape(s).lower()
    for a, b in zip('áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'):
        s = s.replace(a, b)
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')[:60]


def processar_figuras(md, cap):
    n = 0

    def troca(m):
        nonlocal n
        nome, _, legenda = m.group(1).partition('|')
        n += 1
        f = figuras.FIGURAS[nome.strip()]
        return f'\n<figure class="fig">{f()}<figcaption>Figura {cap}.{n} — {html.escape(legenda.strip())}</figcaption></figure>\n'

    return re.sub(r'^\{\{fig:([^}]+)\}\}\s*$', troca, md, flags=re.M)


def main():
    ordem = ler_ordem()
    corpo = []
    toc = []
    cap = 0
    apendice = 0
    for tipo, valor in ordem:
        if tipo == 'parte':
            rot, _, desc = valor.partition('|')
            titulo, _, texto = desc.partition('|')
            corpo.append(f'<div class="parte"><div class="p">{html.escape(rot.strip())}</div><div class="t">{html.escape(titulo.strip())}</div>'
                         f'<div class="d">{html.escape(texto.strip())}</div></div>')
            toc.append(('parte', f'{rot.strip()} — {titulo.strip()}', ''))
            continue
        arq, _, _ = valor.partition('|')
        caminho = (AQUI / arq.strip()).resolve()
        md = caminho.read_text(encoding='utf-8')
        # links para outros arquivos do repositório não funcionam no PDF: fica só o texto
        md = re.sub(r'\[([^\]]+)\]\((?!https?://|#)[^)]*\)', r'\1', md)
        # o conversor exige linha em branco antes de um item numerado que segue um parágrafo
        ls, ant, dentro = [], '', False
        for l in md.split('\n'):
            if l.startswith('```'):
                dentro = not dentro
            if (not dentro and re.match(r'^\d+\. ', l) and ant.strip() and not re.match(r'^\s*(\d+\.|[-*]) ', ant)):
                ls.append('')
            ls.append(l)
            ant = l
        md = '\n'.join(ls)
        eh_apendice = tipo == 'apendice'
        if eh_apendice:
            apendice += 1
            rotulo = 'Apêndice ' + chr(64 + apendice)
            prefixo = chr(64 + apendice)
        elif tipo == 'capitulo':
            cap += 1
            rotulo = f'{cap}'
            prefixo = str(cap)
        else:  # texto sem numeração (apresentação)
            rotulo = ''
            prefixo = 'x'
        md = processar_figuras(md, prefixo)
        h = markdown.markdown(md, extensions=EXT, extension_configs=EXT_CFG)
        # numeração dos títulos e âncoras
        sec = [0]

        def titulo(m):
            nivel, attrs, texto = m.group(1), m.group(2), m.group(3)
            if nivel in '23':  # os documentos incluídos já numeram as seções à mão: tira a numeração própria
                texto = re.sub(r'^\d+(\.\d+)*\.?\s+', '', texto)
            i = f'{prefixo}-{slug(texto)}'
            if nivel == '1':
                num = f'<span class="num">{rotulo}</span> ' if rotulo and not eh_apendice else (f'<span class="num">{rotulo}</span> — ' if eh_apendice else '')
                toc.append(('n1', f'{rotulo + ". " if rotulo and not eh_apendice else (rotulo + " — " if eh_apendice else "")}{re.sub("<[^>]+>", "", texto)}', i))
                return f'<h1 id="{i}">{num}{texto}</h1>'
            if nivel == '2':
                sec[0] += 1
                if rotulo:
                    toc.append(('n2', f'{prefixo}.{sec[0]} {re.sub("<[^>]+>", "", texto)}', i))
                    return f'<h2 id="{i}">{prefixo}.{sec[0]} {texto}</h2>'
                toc.append(('n2', re.sub("<[^>]+>", "", texto), i))
                return f'<h2 id="{i}">{texto}</h2>'
            return f'<h{nivel} id="{i}">{texto}</h{nivel}>'

        h = re.sub(r'<h([1-3])([^>]*)>(.*?)</h\1>', titulo, h, flags=re.S)
        corpo.append(h)

    sumario = ['<div class="sumario"><h1 style="string-set:capitulo \'Sumário\'">Sumário</h1><ul>']
    for t, texto, i in toc:
        if t == 'parte':
            sumario.append(f'<li class="parte-i"><a>{html.escape(texto)}</a></li>')
        else:
            sumario.append(f'<li class="{t}"><a href="#{i}">{html.escape(texto)}</a></li>')
    sumario.append('</ul></div>')

    hoje = date.today().strftime('%d/%m/%Y')
    capa = (f'<div class="capa"><div class="etiqueta">Guia completo</div><h1>Rede LoRa de mensagens assíncronas</h1>'
            '<div class="sub">As tecnologias, a montagem passo a passo, a configuração e como desenvolver mais: '
            'da modulação LoRa ao site de monitoramento.</div>'
            f'<div class="rodape">Versão de {hoje} · estado do projeto em 2026-11-18<br>Projeto de Internet das Coisas · branch tarefas-finais<br>'
            'Material de apoio escrito junto com o código; confira os números nos testes do repositório.</div></div>')

    pyg = HtmlFormatter(style='default').get_style_defs('.codehilite')
    doc = f'<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Guia completo — Rede LoRa</title></head><body>{capa}{"".join(sumario)}{"".join(corpo)}</body></html>'
    HTML(string=doc, base_url=str(AQUI)).write_pdf(SAIDA, stylesheets=[CSS(filename=str(AQUI / 'estilo.css')), CSS(string=pyg)])
    print('gerado:', SAIDA, f'({SAIDA.stat().st_size // 1024} kB)')


if __name__ == '__main__':
    main()
