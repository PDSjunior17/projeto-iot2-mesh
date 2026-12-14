#!/bin/sh
# Copia os servidores do notebook para a EC2 e (re)sobe tudo lá.
#   servidor/aws/implantar.sh <IP> <arquivo .pem>
# Antes: receptor e anunciador compilados (dart compile exe, ver os iniciar.sh)
# e os .env preenchidos no notebook. Os .env e a chave do Firebase vão por scp,
# com permissão 600; nada disso entra no git.
set -e
IP="$1"; CHAVE="$2"
[ -n "$IP" ] && [ -f "$CHAVE" ] || { echo "uso: $0 <IP> <chave.pem>"; exit 1; }
cd "$(dirname "$0")/.."
DOMINIO="$(echo "$IP" | tr . -).sslip.io"
SSH="ssh -i $CHAVE ubuntu@$IP"
DESTINO=/home/ubuntu/rede-lora

$SSH "mkdir -p $DESTINO/segredos && chmod 700 $DESTINO/segredos"
tar -c --exclude=./ipfs/dados --exclude=./ipfs/indice --exclude=.dart_tool --exclude=./receptor/estado \
  --exclude=.env ./ipfs ./receptor ./anunciador | $SSH "tar -x -C $DESTINO"
tar -c -C aws Caddyfile docker-compose.override.yml | $SSH "tar -x -C $DESTINO/ipfs"

# Segredos. O caminho da chave do Firebase muda para o da EC2.
CHAVE_FB="$(sed -n 's/^FIREBASE_CHAVE=//p' receptor/.env)"
scp -q -i "$CHAVE" "$CHAVE_FB" "ubuntu@$IP:$DESTINO/segredos/firebase.json"
{ grep -v '^DOMINIO=' ipfs/.env; echo "DOMINIO=$DOMINIO"; } | $SSH "cat > $DESTINO/ipfs/.env"
{ grep -v '^FIREBASE_CHAVE=' receptor/.env; echo "FIREBASE_CHAVE=$DESTINO/segredos/firebase.json"; } |
  $SSH "cat > $DESTINO/receptor/.env"
{ grep -v '^URL_FIXA=' anunciador/.env; echo "URL_FIXA=https://$DOMINIO"; } | $SSH "cat > $DESTINO/anunciador/.env"
[ -d receptor/estado ] && tar -c receptor/estado | $SSH "tar -x -C $DESTINO"
$SSH "chmod 600 $DESTINO/*/.env $DESTINO/segredos/*"

$SSH "set -e
cd $DESTINO/ipfs && mkdir -p dados indice && chmod 777 dados indice && docker compose up -d --build
cd $DESTINO/receptor && mkdir -p estado && env UID=\$(id -u) GID=\$(id -g) docker compose up -d --build
cd $DESTINO/anunciador && docker compose up -d --build
docker ps --format '{{.Names}}\t{{.Status}}'"
echo "servidor de arquivos: https://$DOMINIO/saude"
