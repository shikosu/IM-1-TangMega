#!/bin/bash
# sources.sh <dossier> : y met tout le Verilog de l'IM-1 de la Mega (sans le sommet ni les PLL) et ses fichiers .hex. coeurs/ n'est jamais modifie.
#   coeurs/ + correctifs de portage : im1_mega.v (mega/cpu/im1_ddr.patch), usb_host_es.v (mega/es/usb_host_es.patch) ; le reste est copie. Les sommets des Tang Nano,
#   pleins de primitives de l'autre puce, sont retires.
D=$1; M=$(cd "$(dirname "$0")/.." && pwd); C=$M/../coeurs; [ -n "$D" ] || { echo "usage : sources.sh <dossier>"; exit 2; }; mkdir -p "$D" || exit 1
sans() { awk -v m="$2" '$0 ~ "^module "m"[ (#]*"{s=1} !s; s && /^endmodule/{s=0}' "$1"; }
corrige() { cp "$1" "$D/$3" && patch -s -p1 "$D/$3" < "$2" && rm -f "$D/$3.orig" || { echo "ECHEC : $2 ne s'applique pas"; exit 1; }; }
corrige "$C/im1_ref.v" "$M/cpu/im1_ddr.patch" t.v; { echo '`define IM1_DDR'; sans "$D/t.v" im1r_top; } > "$D/im1_mega.v"; rm -f "$D/t.v"
corrige "$C/es/usb_host_es.v" "$M/es/usb_host_es.patch" usb_host_es.v
sans "$C/es/es_ref.v" im1es_top > "$D/es_ref.v"; cp "$C/es/audio_es.v" "$C"/gfx/{geo_gfx,video_gfx}.v "$M"/gfx/{moteur_gfx,tri_gfx,memc_gfx,memd_gfx,ecr_diff,tmds_gfx}.v "$M"/mem/*.v "$M/coeur/mega_coeur.v" "$C"/{font_ref,monitor_uart,monitor_ext}.hex "$D/"
{ echo '`define IM1_DDR'; sans "$M/gfx/gfx_ref.v" im1gfx_top; } > "$D/gfx_ref.v"
awk '/^module im1gfx_sdtest/{p=1} p' "$C/gfx/sdram_gfx.v" > "$D/sdtest.v"
