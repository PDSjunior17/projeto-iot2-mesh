#!/bin/sh
# Gera docs/guia_completo_rede_lora.pdf. Cria um ambiente virtual temporário com as dependências.
set -e
cd "$(dirname "$0")"
V="${TMPDIR:-/tmp}/venv-guia-rede-lora"
[ -x "$V/bin/python" ] || python3 -m venv "$V"
"$V/bin/python" -c 'import weasyprint, markdown, pygments, pymdownx' 2>/dev/null \
  || "$V/bin/pip" install -q weasyprint markdown pygments pymdown-extensions
"$V/bin/python" construir.py "$@"
