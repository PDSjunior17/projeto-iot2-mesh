#!/usr/bin/env python3
"""Monta a documentação em PDF a partir dos .md do repositório.

  python3 docs/pdf/montar_pdfs.py            # gera todos os PDFs em docs/pdf/
  python3 docs/pdf/montar_pdfs.py 03         # só o que começa com 03

Gera 00_Documentacao_Geral.pdf (visão do sistema inteiro) e um PDF detalhado por
componente (01 a 09). Cada PDF junta, como capítulos, os documentos listados em
DOCUMENTOS abaixo: para mudar o conteúdo, edite os .md de origem e rode de novo.

Precisa de: node (com o pacote docx em entrega/fontes/ferramentas: npm install docx@9)
e LibreOffice (soffice) para converter o .docx em PDF.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
SAIDA = RAIZ / "docs" / "pdf"
CONVERSOR = RAIZ / "entrega" / "fontes" / "ferramentas" / "md_para_docx.js"

# (arquivo de saída, título, subtítulo, [documentos de origem, na ordem dos capítulos])
DOCUMENTOS = [
    ("00_Documentacao_Geral", "Documentação Geral",
     "Visão do sistema inteiro: arquitetura, componentes, fluxos, segurança, reprodução e custos",
     ["docs/visao_geral.md", "docs/proximos_passos.md"]),
    ("01_Protocolo_e_Criptografia", "Protocolo e Criptografia",
     "Formato dos pacotes, entrega na malha, criptografia ponta a ponta e regras do rádio no Brasil",
     ["docs/especificacao_protocolo.md", "docs/criptografia.md", "docs/regulamentacao.md"]),
    ("02_Hardware", "Hardware",
     "Placas, pinagem, bateria, energia e custo, caixa 3D e datasheets",
     ["docs/hardware.md", "docs/pinagem.md", "docs/bateria_heltec.md", "docs/energia.md",
      "docs/caixa_3d.md", "docs/datasheets/LEIA-ME.md"]),
    ("03_No_Heltec", "Nó Heltec WiFi LoRa 32 V3",
     "Firmware do nó, display, cartão SD, configuração e nó de internet",
     ["docs/firmware_no.md", "docs/configuracao.md", "docs/no_internet.md"]),
    ("04_No_ESP32_SX1276", "Nó ESP32 + SX1276",
     "O mesmo nó da rede numa placa ESP32 comum com rádio SX1276",
     ["docs/no_esp32_sx1276.md"]),
    ("05_Estacao_de_Monitoramento", "Estação de Monitoramento",
     "Estação com botão, sensor de luz e display; biblioteca Arduino; caminho até o site",
     ["docs/estacao_monitoramento.md", "docs/bibliotecas.md"]),
    ("06_App_de_Mensagens", "Aplicativo de Mensagens",
     "Conversas, grupos, feed público com fotos e vídeos, moderação e biblioteca Dart",
     ["docs/aplicativo.md", "flutter/rede_lora_v2/README.md", "docs/feed_publico.md",
      "flutter/rede_lora/README.md"]),
    ("07_App_da_Estacao", "Aplicativo da Estação",
     "Leituras, análise do período e comandos no celular",
     ["flutter/estacao_app/README.md"]),
    ("08_Servidores_e_Nuvem", "Servidores e Nuvem",
     "Broker MQTT, receptor, servidor de arquivos (IPFS), anunciador, site e Firebase",
     ["docs/servidores.md", "servidor/receptor/README.md", "docs/arquivos_ipfs.md", "site/README.md"]),
    ("09_Implantacao_e_Testes", "Implantação e Testes",
     "Preparar o ambiente, gravar as placas, Firebase, AWS, testes e reprodução",
     ["docs/guia_implantacao.md", "docs/roteiro_firebase.md", "docs/roteiro_aws.md",
      "docs/testes_reproducao.md", "docs/testes.md"]),
]

CAPA = """---
topo:
- PUC Minas – Pontifícia Universidade Católica de Minas Gerais – Unidade Lourdes
- Curso de Engenharia de Computação – Internet das Coisas II
titulo: Rede LoRa – {titulo}
subtitulo: {subtitulo}
autores:
- Paulo Dimas (líder do grupo)
- Charles Santos de Souza Meira
- Rafael Vilaça
rodape:
- Belo Horizonte
- Dezembro de 2026
cabecalho: Rede LoRa – {titulo}
---

[[SUMARIO]]

"""

LINK = re.compile(r"(!?)\[([^\]]*)\]\(([^)\s]+)\)")


def adaptar(md, origem, n_cap):
    """Ajusta um .md ao conversor: capítulo numerado, links, imagens, níveis de título."""
    base = origem.parent
    linhas = md.replace("\r\n", "\n").split("\n")
    out = []
    titulo_feito = False
    em_codigo = False
    i = 0
    while i < len(linhas):
        l = linhas[i]
        if l.startswith("```"):
            em_codigo = not em_codigo
            out.append(l)
            i += 1
            continue
        if em_codigo:
            out.append(l)
            i += 1
            continue
        # comentários HTML e tags simples
        if l.strip().startswith("<!--"):
            while i < len(linhas) and "-->" not in linhas[i]:
                i += 1
            i += 1
            continue
        l = re.sub(r"<br\s*/?>", " ", l)
        l = re.sub(r"</?(details|summary|sub|sup|kbd)>", "", l)
        # títulos
        m = re.match(r"^(#{1,6})\s+(.*)$", l)
        if m:
            nivel, texto = len(m.group(1)), m.group(2).strip()
            if nivel == 1 and not titulo_feito:
                out.append(f"# {n_cap}. {texto}")
                titulo_feito = True
            elif nivel == 1:
                out.append(f"## {texto}")
            elif nivel <= 3:
                out.append(f"{'#' * nivel} {texto}")
            else:
                out.append(f"**{texto}**")
            i += 1
            continue
        # tabela cujas células são imagens: vira uma imagem por linha, com legenda
        if l.startswith("|") and "![" in "".join(linhas[i:i + 3]):
            bloco = []
            while i < len(linhas) and linhas[i].startswith("|"):
                bloco.append(linhas[i])
                i += 1
            cab = []
            for b in bloco:
                cel = [c.strip() for c in b.strip().strip("|").split("|")]
                if all(re.fullmatch(r":?-{2,}:?", c) for c in cel if c):
                    continue
                if not any("![" in c for c in cel):
                    cab = cel
                    continue
                for k, c in enumerate(cel):
                    mi = re.match(r"!\[([^\]]*)\]\(([^)]+)\)", c)
                    if mi:
                        leg = mi.group(1) or (cab[k] if k < len(cab) else "")
                        out.append(imagem(leg, mi.group(2), base) + "{w=6cm}")
                        out.append("")
            continue
        # citação de várias linhas: junta numa só
        if l.startswith(">"):
            partes = []
            while i < len(linhas) and linhas[i].startswith(">"):
                partes.append(linhas[i].lstrip(">").strip())
                i += 1
            out.append("> " + " ".join(p for p in partes if p))
            continue
        # imagem sozinha na linha
        mi = re.match(r"^\s*!\[([^\]]*)\]\(([^)]+)\)(\{w=[\d.]+cm\})?\s*$", l)
        if mi:
            out.append(imagem(mi.group(1), mi.group(2), base) + (mi.group(3) or ""))
            i += 1
            continue
        # barra vertical escapada dentro de tabela
        if l.startswith("|"):
            l = l.replace("\\|", "∣")
        # continuação de item de lista (linha indentada depois de "- ")
        if out and re.match(r"^\s{2,}\S", l) and not l.lstrip().startswith(("- ", "|")) \
                and re.match(r"^\s*(- |\d+\. )", out[-1]):
            out[-1] += " " + l.strip()
            i += 1
            continue
        out.append(links(l))
        i += 1
    return "\n".join(out)


def links(l):
    def troca(m):
        img, texto, alvo = m.groups()
        if img:
            return m.group(0)
        if alvo.startswith(("http://", "https://")):
            return texto if texto == alvo else f"{texto} ({alvo})"
        return texto
    return LINK.sub(troca, l)


def imagem(legenda, caminho, base):
    p = (base / caminho).resolve()
    if p.suffix.lower() == ".svg":
        png = p.with_suffix(".png")
        p = png if png.exists() else p
    if not p.exists() or p.suffix.lower() not in (".png", ".jpg", ".jpeg"):
        return f"*(imagem: {legenda or caminho})*"
    return f"![{legenda or p.stem.replace('_', ' ')}]({p})"


def montar(nome, titulo, subtitulo, fontes, tmp):
    partes = [CAPA.format(titulo=titulo, subtitulo=subtitulo)]
    for n, f in enumerate(fontes, 1):
        origem = RAIZ / f
        partes.append(adaptar(origem.read_text(encoding="utf-8"), origem, n))
        partes.append("\n\\pagebreak\n")
    md = tmp / f"{nome}.md"
    md.write_text("\n".join(partes).rstrip().rstrip("\\pagebreak").rstrip() + "\n", encoding="utf-8")
    docx = tmp / f"{nome}.docx"
    r = subprocess.run(["node", str(CONVERSOR), str(md), str(docx)], capture_output=True, text=True)
    if r.returncode:
        sys.exit(f"{nome}: erro no conversor\n{r.stderr}")
    subprocess.run(["soffice", "--headless", "--convert-to", "pdf", "--outdir", str(tmp), str(docx)],
                   capture_output=True, check=True)
    shutil.move(str(tmp / f"{nome}.pdf"), SAIDA / f"{nome}.pdf")
    print(f"  {nome}.pdf  ({len(fontes)} capítulo(s))")


def main():
    filtro = sys.argv[1] if len(sys.argv) > 1 else ""
    if not (CONVERSOR.parent / "node_modules" / "docx").exists():
        subprocess.run(["npm", "install", "--no-audit", "--no-fund", "docx@9"], cwd=CONVERSOR.parent, check=True)
    SAIDA.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        # o LibreOffice precisa de um perfil gravável
        os.environ.setdefault("HOME", t)
        for nome, titulo, sub, fontes in DOCUMENTOS:
            if nome.startswith(filtro):
                montar(nome, titulo, sub, fontes, tmp)


if __name__ == "__main__":
    main()
