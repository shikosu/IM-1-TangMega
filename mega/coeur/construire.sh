#!/bin/bash
# construire.sh [essais...] : bitstream de l'IM-1 entier (Mac avec l'IDE Gowin). Essais, TOUT=1, CHEMINS=N : voir mega/outils/gowin.sh.
# Resultat : build/mega.fs, a charger EN SRAM avec charger.sh.
I=$(cd "$(dirname "$0")" && pwd); R=$I/../..; T=$I/../test_ddr3; B=$I/build; TOP=mega_top; NOM=mega; CST=$B/mega.cst; SDC=$I/mega.sdc
. "$R/mega/outils/gowin.sh"
rm -rf "$B/src" "$B/ip"; mkdir -p "$B/src"; ip_ddr3 "$T"
C=$R/coeurs; cp "$I"/mega_*.v "$R"/mega/essai_gpu/essai_pll.v "$R"/mega/gfx/*.v "$R"/mega/mem/*.v "$C"/gfx/{geo_gfx,video_gfx}.v "$C"/es/{es_ref,usb_host_es,audio_es}.v "$C"/{font_ref,monitor_uart,monitor_ext}.hex "$B/src/"
bash "$R/mega/cpu/im1.sh" "$B/src/im1_mega.v" || exit 1                                    # le CPU avec son pont vers la DDR3
{ echo '`define IM1_DDR'; cat "$R/mega/gfx/gfx_ref.v"; } > "$B/src/gfx_ref.v"
awk '/^module im1gfx_sdtest/{p=1} p' "$C/gfx/sdram_gfx.v" > "$B/src/sdtest.v"
# broches : DDR3, quartz, UART (sortie) et LED de test_ddr3, HDMI et PMOD de essai_gpu, le reste ici. btn_n du test devient btn_n[0].
{ sed 's/"btn_n"/"btn_n[0]"/' "$T/ddt.cst"; cat "$I/../essai_gpu/essai.cst" "$I/mega.cst"; } > "$CST"
placements "$@"
