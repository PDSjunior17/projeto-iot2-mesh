#!/bin/sh
# Para os agentes.
cd "$(dirname "$0")"
if [ -f estado/agentes.pid ] && kill -0 "$(cat estado/agentes.pid)" 2>/dev/null; then
  kill "$(cat estado/agentes.pid)"
  rm -f estado/agentes.pid
  echo "parados"
else
  echo "não estavam rodando"; rm -f estado/agentes.pid
fi
