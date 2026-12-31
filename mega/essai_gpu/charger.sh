#!/bin/bash
# charger.sh [secondes] : charge build/essai.fs EN SRAM (jamais en flash : rien ne reste apres extinction), puis lit l'UART (30 s par defaut). Besoin : openFPGALoader.
I=$(cd "$(dirname "$0")" && pwd); F=$I/build/essai.fs
[ -f "$F" ] || { echo "pas de $F : lancer construire.sh d'abord"; exit 1; }
# le debogueur garde environ 7,7 Ko quand personne ne lit le port, puis perd la suite (vu le 31/12/2026) : on le vide avant de charger, sinon l'ancien texte cache le nouveau
python3 "$I/../test_ddr3/charger.py" 3 --lire > /dev/null || { echo "Carte non vue : est-elle allumee (bouton PWR), cable sur USB-DEBUG ?"; exit 1; }
openFPGALoader -b tangmega138k "$F" || exit 1
python3 "$I/../test_ddr3/charger.py" "${1:-30}" --lire
