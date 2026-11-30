#!/bin/sh
# Testa o servidor de arquivos em execução (docker compose up -d).
cd "$(dirname "$0")"
. ./.env
U=http://localhost:8090
T=$(mktemp -d)
falhas=0
ok() { echo "PASSOU  $1"; }
ruim() { echo "FALHOU  $1"; falhas=$((falhas+1)); }
igual() { [ "$2" = "$3" ] && ok "$1" || ruim "$1 (esperado $3, veio $2)"; }

for i in $(seq 1 40); do curl -sf $U/saude >/dev/null && break; sleep 1; done
igual "servidor no ar" "$(curl -s $U/saude)" '{"ok": true}'

head -c 300000 /dev/urandom > $T/arq
igual "envio sem token: 401" "$(curl -s -o /dev/null -w '%{http_code}' --data-binary @$T/arq $U/arquivos)" 401
igual "envio com token errado: 401" "$(curl -s -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer errado' --data-binary @$T/arq $U/arquivos)" 401
R=$(curl -s -H "Authorization: Bearer $TOKEN" --data-binary @$T/arq $U/arquivos)
CID=$(echo "$R" | sed -n 's/.*"cid": "\([^"]*\)".*/\1/p')
MH=$(echo "$R" | sed -n 's/.*"mh": "\([^"]*\)".*/\1/p')
[ -n "$CID" ] && [ ${#MH} = 68 ] && ok "envio com token devolve cid ($CID) e multihash" || ruim "envio com token: $R"
curl -s -o $T/volta1 $U/arquivos/$MH
cmp -s $T/arq $T/volta1 && ok "download pelo multihash: bytes iguais" || ruim "download pelo multihash"
curl -s -o $T/volta2 $U/arquivos/$CID
cmp -s $T/arq $T/volta2 && ok "download pelo CID: bytes iguais" || ruim "download pelo CID"
igual "arquivo desconhecido: 404" "$(curl -s -o /dev/null -w '%{http_code}' $U/arquivos/1220$(printf '%064d' 0))" 404
igual "CID de fora (nao enviado aqui): 404" "$(curl -s -o /dev/null -w '%{http_code}' $U/arquivos/QmUNLLsPACCz1vLxQVkXqqLX5R1X345qqfHbsf67hvA3Nn)" 404
igual "identificador invalido: 404" "$(curl -s -o /dev/null -w '%{http_code}' $U/arquivos/abc)" 404
head -c $(( (${MAX_MB:-20} + 1) * 1024 * 1024 )) /dev/zero > $T/grande
igual "arquivo acima do limite: 413" "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" --data-binary @$T/grande $U/arquivos)" 413
igual "arquivo vazio: 400" "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" -X POST -H 'Content-Length: 0' $U/arquivos)" 400
PINS=$(docker compose exec -T ipfs ipfs pin ls --type=recursive 2>/dev/null | grep -c "$CID")
igual "arquivo fixado (pin) no IPFS" "$PINS" 1
rm -rf $T
[ $falhas = 0 ] && echo "Tudo certo." || echo "$falhas falha(s)."
exit $falhas
