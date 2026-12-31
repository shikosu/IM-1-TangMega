#!/bin/bash
# construire.sh [essais...] : bitstream de l'IM-1 entier (Mac avec l'IDE Gowin). Essais, TOUT=1, CHEMINS=N : voir mega/outils/gowin.sh.
# Resultat : build/mega.fs, a charger EN SRAM avec charger.sh.
I=$(cd "$(dirname "$0")" && pwd); R=$I/../..; T=$I/../test_ddr3; B=$I/build; TOP=mega_top; NOM=mega; CST=$B/mega.cst; SDC=$I/mega.sdc
. "$R/mega/outils/gowin.sh"
rm -rf "$B/src" "$B/ip"; mkdir -p "$B/src"; ip_ddr3 "$T"
bash "$R/mega/outils/sources.sh" "$B/src" && cp "$I/mega_top.v" "$R/mega/essai_gpu/essai_pll.v" "$B/src/" || exit 1
# broches : DDR3, quartz, UART (sortie) et LED de test_ddr3, HDMI et PMOD de essai_gpu, le reste ici. btn_n du test devient btn_n[0].
{ sed 's/"btn_n"/"btn_n[0]"/' "$T/ddt.cst"; cat "$I/../essai_gpu/essai.cst" "$I/mega.cst"; } > "$CST"
placements "$@"
