#!/bin/sh
# Copia o addon para o WoW. Outro destino: ./instalar.sh "/caminho/Interface/AddOns"
set -e
origem="$(cd "$(dirname "$0")" && pwd)/Payday"
destino="${1:-/Applications/World of Warcraft/_forever_/Interface/AddOns}"
[ -d "$destino" ] || { echo "Pasta não encontrada: $destino"; exit 1; }
mkdir -p "$destino/Payday"
cp "$origem"/* "$destino/Payday/"
diff -r "$origem" "$destino/Payday" && echo "Instalado em $destino/Payday"
