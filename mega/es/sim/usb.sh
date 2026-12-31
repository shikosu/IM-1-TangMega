#!/bin/bash
# usb.sh <dossier neuf> [-j N] [filtre] : bancs officiels USB, clavier, souris et cle de coeurs/run_tests.sh, sur le controleur USB du portage (mega/es/usb_host_es.patch).
# filtre : expression reguliere sur le nom du test (defaut : tous les bancs tb_usb*, tb_kbd_*, tb_souris_*). mk_es_usb est exclu : il verifie que le fichier est genere, sans correctif.
I=$(cd "$(dirname "$0")" && pwd); D=$1; shift; J=4; [ "$1" = -j ] && { J=$2; shift 2; }
bash "$I/../../outils/arbre.sh" "$D" && patch -s -p1 -d "$D" < "$I/../usb_host_es.patch" || exit 1
cd "$D" && python3 - "$J" "${1:-^tb_(usb[5-8]|kbd_|souris_)}" <<'P'
import re, sys
sys.path.insert(0, 'outils'); import run_tests_par as r
o, f = r.decoupe, sys.argv[2]; r.decoupe = lambda c: [e for e in o(c) if e[0] == 'prep' or re.search(f, e[1])]
sys.argv = ['run_tests_par.py', '-j', sys.argv[1]]; sys.exit(r.main())
P
