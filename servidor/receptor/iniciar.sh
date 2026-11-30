#!/bin/sh
# Compila o receptor e (re)inicia o contêiner. Precisa do Dart (ou do Flutter) e do Docker.
set -e
cd "$(dirname "$0")"
[ -f .env ] || { echo "crie o .env antes (cp exemplo.env .env)"; exit 1; }
mkdir -p build estado
dart pub get
dart compile exe bin/receptor.dart -o build/receptor
UID="$(id -u)" GID="$(id -g)" docker compose up -d --build
echo "no ar. Acompanhe com: docker compose logs -f"
