#!/bin/bash
# charger.sh [secondes] : charge build/essai.fs EN SRAM (jamais en flash : rien ne reste apres extinction), puis lit l'UART (30 s par defaut). Besoin : openFPGALoader.
I=$(cd "$(dirname "$0")" && pwd); F=$I/build/essai.fs
[ -f "$F" ] || { echo "pas de $F : lancer construire.sh d'abord"; exit 1; }
openFPGALoader -b tangmega138k "$F" || exit 1
python3 "$I/../test_ddr3/charger.py" "${1:-30}" --lire
