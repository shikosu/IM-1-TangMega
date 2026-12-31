#!/bin/bash
# construire.sh [essais...] : bitstream de l'essai GPU + DDR3 (Mac avec l'IDE Gowin). Essais, TOUT=1, CHEMINS=N : voir mega/outils/gowin.sh.
# Resultat : build/essai.fs, a charger EN SRAM avec charger.sh.
I=$(cd "$(dirname "$0")" && pwd); R=$I/../..; T=$I/../test_ddr3; B=$I/build; TOP=essai_top; NOM=essai; CST=$B/essai.cst; SDC=$I/essai.sdc
. "$R/mega/outils/gowin.sh"
rm -rf "$B/src" "$B/ip"; mkdir -p "$B/src"; ip_ddr3 "$T"
python3 "$I/gen_image.py" "$B/src" || { echo "gen_image.py : numpy est necessaire (python3 -m pip install numpy)"; exit 2; }
# tout dans un seul dossier : Gowin cherche les fichiers de $readmemh a cote du source
cp "$I"/essai_*.v "$R"/mega/gfx/*.v "$R"/mega/mem/{afifo,pont_gpu,mem_arb}.v "$R"/coeurs/gfx/{geo_gfx,video_gfx}.v "$R/coeurs/font_ref.hex" "$B/src/"
{ echo '`define IM1_DDR'; cat "$R/mega/gfx/gfx_ref.v"; } > "$B/src/gfx_ref.v"             # le GPU avec son port memoire
awk '/^module im1gfx_sdtest/{p=1} p' "$R/coeurs/gfx/sdram_gfx.v" > "$B/src/sdtest.v"
awk '/^module im1r_gbridge/{p=1} p; p && /^endmodule/{exit}' "$R/coeurs/im1_ref.v" > "$B/src/gbridge.v"
cat "$T/ddt.cst" "$I/essai.cst" > "$CST"
placements "$@"
