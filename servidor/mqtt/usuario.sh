#!/bin/sh
# Cria (ou troca a senha de) um usuário e dá acesso só ao tópico da rede dele.
# Uso: ./usuario.sh <usuario> <rede> [senha]     (sem a senha, ela é pedida)
set -e
[ -n "$2" ] || { echo "uso: $0 <usuario> <rede> [senha]"; exit 1; }
cd "$(dirname "$0")"
mkdir -p dados
touch dados/senhas dados/acl
if [ -n "$3" ]; then
  docker run --rm -v "$PWD/dados:/d" eclipse-mosquitto:2 mosquitto_passwd -b /d/senhas "$1" "$3"
else
  docker run --rm -it -v "$PWD/dados:/d" eclipse-mosquitto:2 mosquitto_passwd /d/senhas "$1"
fi
# Regra de acesso: tira a antiga deste usuário e põe a nova.
awk -v u="$1" '$0=="user " u {pular=2} pular>0 {pular--; next} {print}' dados/acl > dados/acl.tmp
printf "user %s\ntopic readwrite redelora/%s/#\n" "$1" "$2" >> dados/acl.tmp
mv dados/acl.tmp dados/acl
chmod 644 dados/senhas dados/acl
echo "Usuario $1 com acesso a rede '$2'. Reinicie o servidor: docker compose restart"
