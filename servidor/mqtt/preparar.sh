#!/bin/sh
# Cria a autoridade certificadora e o certificado do servidor.
# Uso: ./preparar.sh <endereço do servidor, como os nós vão escrever em internet.servidor>
set -e
[ -n "$1" ] || { echo "uso: $0 <dominio ou IP do servidor>"; exit 1; }
cd "$(dirname "$0")"
mkdir -p dados/certs
touch dados/senhas dados/acl
cd dados/certs
case "$1" in
  *[!0-9.]*) SAN="DNS:$1" ;;
  *) SAN="IP:$1" ;;
esac
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -keyout ca.key -out ca.pem -subj "/CN=Rede LoRa CA" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -keyout servidor.key -out servidor.csr -subj "/CN=$1" 2>/dev/null
printf "subjectAltName=%s\n" "$SAN" > san.cnf
openssl x509 -req -in servidor.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 3650 -out servidor.pem -extfile san.cnf 2>/dev/null
rm -f servidor.csr san.cnf
chmod 644 servidor.key   # o contêiner roda como outro usuário
echo "Pronto. Copie dados/certs/ca.pem para o cartao SD de cada no de internet"
echo "e ponha no config.ini:  [internet]  certificado = ca.pem"
