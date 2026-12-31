#!/bin/bash
# essai.sh [plusargs] : simule essai_top en entier (Icarus 12, numpy). Somme sur 3 banques au lieu de 225, auto-test reduit. +panne=N : perd une ecriture, l'essai doit echouer.
S=$(cd "$(dirname "$0")" && pwd); I=$S/..; R=$I/../..; W=$S/../build/sim; mkdir -p "$W"; cd "$W" || exit 1
python3 "$I/gen_image.py" . --sim && cp "$R/coeurs/font_ref.hex" . || exit 1
awk '/^module im1gfx_sdtest/{p=1} p' "$R/coeurs/gfx/sdram_gfx.v" > sdtest.v; awk '/^module im1r_gbridge/{p=1} p; p && /^endmodule/{exit}' "$R/coeurs/im1_ref.v" > gbridge.v
iverilog -g2012 -DIM1_SIM -DIM1_DDR -s tb_essai -o essai.$$ "$S"/*.v "$R"/mega/mem/sim/ip_modele.v "$I"/essai_*.v "$R"/mega/gfx/*.v "$R"/mega/mem/*.v "$R"/coeurs/gfx/{geo_gfx,video_gfx}.v sdtest.v gbridge.v || exit 1
vvp -n essai.$$ "$@"; rm -f essai.$$
