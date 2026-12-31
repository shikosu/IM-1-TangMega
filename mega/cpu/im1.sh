#!/bin/bash
# im1.sh <fichier.v> : coeur du CPU pour la Mega = coeurs/im1_ref.v (jamais modifie) + im1_ddr.patch. Tout est derriere la macro IM1_DDR, mise en tete ici :
# pont vers la DDR3 a la place de im1r_sdram, et WS du son au format du PT8211.
I=$(cd "$(dirname "$0")" && pwd); [ -n "$1" ] || { echo "usage : im1.sh <fichier.v>"; exit 2; }
{ echo '`define IM1_DDR'; cat "$I/../../coeurs/im1_ref.v"; } > "$1.tmp" && patch -s -p1 "$1.tmp" < "$I/im1_ddr.patch" && mv "$1.tmp" "$1" && rm -f "$1.tmp.orig" || { echo "ECHEC : im1_ddr.patch ne s'applique pas"; exit 1; }
