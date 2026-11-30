#!/bin/sh
# Confere a segurança do servidor em execução (usuários criados por este script).
# Uso: ./testar.sh      (o servidor precisa estar no ar: docker compose up -d)
cd "$(dirname "$0")"
./usuario.sh teste-a teste senha-a >/dev/null 2>&1
./usuario.sh teste-b teste senha-b >/dev/null 2>&1
./usuario.sh teste-x outra senha-x >/dev/null 2>&1
docker compose restart >/dev/null 2>&1
sleep 2
C="docker compose exec -T mqtt"
TLS="-h localhost -p 8883 --cafile /mosquitto/dados/certs/ca.pem"
falhas=0
conferir() {  # conferir <esperado 0/1> <descrição> <comando...>
  esperado=$1; desc=$2; shift 2
  if "$@" >/dev/null 2>&1; then r=0; else r=1; fi
  if [ "$r" = "$esperado" ]; then echo "PASSOU  $desc"; else echo "FALHOU  $desc"; falhas=$((falhas+1)); fi
}
conferir 1 "sem usuario e senha: recusado" $C mosquitto_pub $TLS -t redelora/teste/p -m x
conferir 1 "senha errada: recusado" $C mosquitto_pub $TLS -u teste-a -P errada -t redelora/teste/p -m x
conferir 0 "usuario certo com TLS: aceito" $C mosquitto_pub $TLS -u teste-a -P senha-a -t redelora/teste/p -m x
conferir 1 "certificado de outra autoridade: recusado" $C mosquitto_pub -h localhost -p 8883 --cafile /etc/ssl/certs/ca-certificates.crt -u teste-a -P senha-a -t redelora/teste/p -m x

# Quem é da mesma rede recebe; quem é de outra rede não recebe nada.
$C sh -c "mosquitto_sub $TLS -u teste-b -P senha-b -t 'redelora/teste/#' -C 1 -W 6 > /tmp/b.txt 2>/dev/null &
          mosquitto_sub $TLS -u teste-x -P senha-x -t 'redelora/#' -C 1 -W 6 > /tmp/x.txt 2>/dev/null &
          sleep 2; mosquitto_pub $TLS -u teste-a -P senha-a -t redelora/teste/p -m pacote-secreto; sleep 5"
conferir 0 "no da mesma rede recebe o pacote" $C grep -q pacote-secreto /tmp/b.txt
conferir 1 "usuario de outra rede nao recebe" $C grep -q pacote-secreto /tmp/x.txt
conferir 1 "usuario de outra rede nao consegue publicar nesta" $C sh -c "mosquitto_sub $TLS -u teste-b -P senha-b -t 'redelora/teste/#' -C 1 -W 4 > /tmp/b2.txt & sleep 1; mosquitto_pub $TLS -u teste-x -P senha-x -t redelora/teste/p -m invasor; sleep 4; grep -q invasor /tmp/b2.txt"
[ $falhas = 0 ] && echo "Tudo certo." || echo "$falhas falha(s)."
exit $falhas
