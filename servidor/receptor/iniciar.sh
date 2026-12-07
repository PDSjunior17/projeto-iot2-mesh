#!/bin/sh
# Compila o receptor e (re)inicia o contêiner. Precisa do Dart (ou do Flutter) e do Docker.
set -e
cd "$(dirname "$0")"
[ -f .env ] || { echo "crie o .env antes (cp exemplo.env .env)"; exit 1; }

# Atualiza a cópia do protocolo, se a pasta do aplicativo existir (veja lib/rede/LEIAME.md).
ORIGEM=../../flutter/rede_lora/lib/src
if [ -d "$ORIGEM" ]; then
  for f in protocolo fragmentacao compressao cripto; do cp "$ORIGEM/$f.dart" lib/rede/; done
fi

mkdir -p build estado
dart pub get
dart compile exe bin/receptor.dart -o build/receptor
RECEPTOR_UID=$(id -u) RECEPTOR_GID=$(id -g) docker compose up -d --build
echo "no ar. Acompanhe com: docker compose logs -f"
