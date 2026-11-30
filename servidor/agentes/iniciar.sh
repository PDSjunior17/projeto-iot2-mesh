#!/bin/sh
# Liga os agentes em segundo plano (continuam até rodar ./parar.sh).
# Precisa do Dart, do `claude` (já logado) e do .env preenchido.
set -e
cd "$(dirname "$0")"
[ -f .env ] || { echo "crie o .env antes (cp exemplo.env .env)"; exit 1; }
if [ -f estado/agentes.pid ] && kill -0 "$(cat estado/agentes.pid)" 2>/dev/null; then
  echo "já estão rodando (pid $(cat estado/agentes.pid))"; exit 0
fi
mkdir -p estado build
[ -f midias/catalogo.json ] || python3 ferramentas/gerar_midias.py
dart pub get >/dev/null
dart compile exe bin/agentes.dart -o build/agentes >/dev/null
set -a; . ./.env; set +a
nohup ./build/agentes >> estado/agentes.log 2>&1 &
echo $! > estado/agentes.pid
echo "agentes no ar (pid $!). Acompanhe com: tail -f estado/agentes.log"
