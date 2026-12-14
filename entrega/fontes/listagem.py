#!/usr/bin/env python3
"""Gera a "Listagem dos Programas" (HTML para imprimir em PDF) com o código-fonte do projeto.

    python3 listagem.py <saida.html>

Inclui só o código escrito pelo grupo: ficam de fora bibliotecas de terceiros (lz4, RadioLib,
NimBLE...), arquivos gerados, testes de dados, .env e chaves.
"""
import html
import re
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]          # rede_lora/
GRUPO = Path.home() / 'projeto-iot2-mesh'            # repositório oficial (biblioteca BLE do Charles)

PARTES = [
    ('Firmware do nó LoRa – Heltec WiFi LoRa 32 V3 (C++)', RAIZ, ['firmware_no/platformio.ini', 'firmware_no/include', 'firmware_no/src', 'firmware_no/lib/nucleo']),
    ('Firmware do nó LoRa – ESP32 + SX1276 (C++)', RAIZ, ['firmware_no_esp32/platformio.ini', 'firmware_no_esp32/src']),
    ('Biblioteca RedeLoRa para ESP32 (C++)', RAIZ, ['arduino/RedeLoRa/src']),
    ('Estação de monitoramento – botão, LDR e display (C++)', RAIZ, ['estacao_display/platformio.ini', 'arduino/RedeLoRa/examples/estacao_botao_display']),
    ('Biblioteca de transferência BLE em blocos (C++) – Charles Meira', GRUPO, ['Libraries']),
    ('Back end – receptor MQTT ↔ Firestore (Dart, Docker)', RAIZ, ['servidor/receptor/bin', 'servidor/receptor/lib', 'servidor/receptor/Dockerfile', 'servidor/receptor/docker-compose.yml']),
    ('Servidor de arquivos – API do IPFS (Python) e anunciador (Dart)', RAIZ, ['servidor/ipfs/api', 'servidor/ipfs/docker-compose.yml', 'servidor/anunciador/bin', 'servidor/anunciador/lib']),
    ('Implantação na AWS', RAIZ, ['servidor/aws']),
    ('Front end – site (HTML, CSS, JavaScript) e regras do banco', RAIZ, ['site/public', 'site/firestore.rules']),
    ('Aplicativo mobile da estação (Flutter/Dart)', RAIZ, ['flutter/estacao_app/lib']),
    ('Biblioteca Dart da rede LoRa (protocolo e criptografia)', RAIZ, ['flutter/rede_lora/lib']),
    ('Aplicativo de mensagens da rede (Flutter/Dart)', RAIZ, ['flutter/rede_lora_v2/lib']),
]
EXT = {'.cpp', '.h', '.c', '.ino', '.dart', '.py', '.js', '.html', '.css', '.ini', '.yml', '.yaml', '.rules', '.sh', ''}
FORA = re.compile(r'(^|/)(lz4\.[ch]|monocypher\.[ch]|\.env.*|.*\.pem|.*\.json|build|\.dart_tool|\.pio|node_modules|lib/rede|.*\.g\.dart|__pycache__|Caddyfile\.local)(/|$)')
SEGREDO = re.compile(r"""(BEGIN (RSA |EC )?PRIVATE KEY|private_key|"password"\s*:|(senha|password)\s*=\s*['"][^'"]{6,}['"])""", re.I)


def arquivos(base, itens):
    for it in itens:
        p = base / it
        if p.is_file():
            yield p
        elif p.is_dir():
            for f in sorted(p.rglob('*')):
                rel = f.relative_to(base).as_posix()
                if f.is_file() and (f.suffix in EXT or f.name == 'Dockerfile') and not FORA.search(rel):
                    if f.suffix == '' and f.name != 'Dockerfile':
                        continue
                    yield f


def main(saida):
    corpo, indice, total, n = [], [], 0, 0
    for k, (titulo, base, itens) in enumerate(PARTES, 1):
        fs = list(arquivos(base, itens))
        if not fs:
            continue
        indice.append(f'<li><a href="#p{k}">{k}. {html.escape(titulo)}</a> <small>({len(fs)} arquivos)</small></li>')
        corpo.append(f'<h1 id="p{k}">{k}. {html.escape(titulo)}</h1>')
        for f in fs:
            texto = f.read_text(encoding='utf-8', errors='replace')
            if SEGREDO.search(texto):
                print('PULADO (parece ter segredo):', f, file=sys.stderr)
                continue
            linhas = texto.rstrip('\n').split('\n')
            total += len(linhas)
            n += 1
            rel = f.relative_to(base).as_posix()
            larg = len(str(len(linhas)))
            numeradas = '\n'.join(f'<span class="n">{i:>{larg}}</span> {html.escape(l)}' for i, l in enumerate(linhas, 1))
            corpo.append(f'<h2>{html.escape(rel)} <small>({len(linhas)} linhas)</small></h2><pre>{numeradas}</pre>')
    pagina = f'''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Listagem dos Programas – Rede LoRa</title>
<style>
@page {{ size: A4; margin: 14mm 12mm 14mm 12mm; }}
body {{ font-family: Helvetica, Arial, sans-serif; font-size: 10pt; color: #111; }}
.capa {{ text-align: center; padding-top: 70mm; page-break-after: always; }}
.capa h1 {{ font-size: 24pt; color: #1F3864; border: 0; }}
h1 {{ font-size: 15pt; color: #1F3864; page-break-before: always; border-bottom: 2px solid #2e5da8; padding-bottom: 4px; }}
h2 {{ font-size: 10.5pt; color: #2e5da8; margin: 14px 0 4px; page-break-after: avoid; }}
h2 small {{ color: #777; font-weight: normal; }}
pre {{ font-family: "DejaVu Sans Mono", Consolas, monospace; font-size: 7.2pt; line-height: 1.32; white-space: pre-wrap; word-break: break-all;
       background: #f7f8fa; border: 1px solid #e1e5ea; padding: 6px 8px; margin: 0 0 8px; }}
.n {{ color: #9aa3ad; user-select: none; }}
ul {{ line-height: 1.7; }} a {{ color: #1F3864; text-decoration: none; }}
</style></head><body>
<div class="capa"><h1>Listagem dos Programas</h1><p style="font-size:14pt">Rede LoRa de Mensagens Assíncronas com Estação de Monitoramento IoT</p>
<p>Internet das Coisas II – Dezembro de 2026</p><p>{n} arquivos · {str(total) if total < 1000 else f'{total // 1000}.{total % 1000:03d}'} linhas de código escritas pelo grupo</p>
<p style="color:#666;font-size:9pt">Não inclui bibliotecas de terceiros (LZ4, Monocypher, RadioLib, NimBLE, PubSubClient, Firebase SDK), arquivos gerados nem chaves e senhas.</p></div>
<h1 style="page-break-before:avoid">Sumário</h1><ul>{''.join(indice)}</ul>
{''.join(corpo)}
</body></html>'''
    Path(saida).write_text(pagina, encoding='utf-8')
    print(f'{n} arquivos, {total} linhas -> {saida}')


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else 'listagem.html')
