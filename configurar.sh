#!/bin/sh
# Configura o ambiente do projeto depois do git clone (Linux e macOS).
# Uso: ./configurar.sh [--verificar] [--testar] [--compilar] [--sem-flutter] [--mqtt-servidor ENDERECO]
cd "$(dirname "$0")" || exit 1

for py in python3 python; do
  if command -v "$py" >/dev/null 2>&1 && "$py" -c 'import sys; sys.exit(sys.version_info < (3, 8))' 2>/dev/null; then
    exec "$py" configurar.py "$@"
  fi
done

echo "Python 3.8 ou mais novo não encontrado."
echo "Instale (Debian/Ubuntu: sudo apt install python3 python3-venv git; macOS: brew install python git;"
echo "Arch: sudo pacman -S python git) e rode ./configurar.sh de novo."
exit 1
