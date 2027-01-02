#!/bin/sh
# Dois cliques no Mac: baixa os dados de venda que o Payday usa.
python3 "$(dirname "$0")/atualizar_guia.py"
echo
echo "Pode fechar esta janela."
