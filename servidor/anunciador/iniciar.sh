#!/bin/sh
# Compila o anunciador e (re)inicia o contêiner. Precisa do Dart (ou do Flutter) e do Docker.
set -e
cd "$(dirname "$0")"
[ -f .env ] || { echo "crie o .env antes (cp exemplo.env .env)"; exit 1; }
mkdir -p build
dart pub get
dart compile exe bin/anunciador.dart -o build/anunciador
docker compose up -d --build
echo "no ar. Acompanhe com: docker compose logs -f"
