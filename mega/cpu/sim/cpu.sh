#!/bin/bash
# cpu.sh [-o] [-d "defines"] [-j N] [bancs...] : bancs officiels du CPU avec SDRAM (coeurs/tb_cpu_rapide.v) sur le pont DDR3 du portage. -o : sur le controleur d'origine (reference).
# Les bancs dcache_alea* comptent les commandes de l'ancienne puce : ici ses rafraichissements sont ceux du modele de la DDR3.
S=$(cd "$(dirname "$0")" && pwd); M=$S/../../mem; C=$S/../../../coeurs; W=$S/w; O=0; D=; J=3
while [ $# -gt 0 ]; do case "$1" in -o) O=1; shift;; -d) D=$2; shift 2;; -j) J=$2; shift 2;; *) break;; esac; done
B=${*:-sdram_hit sdram_conf sdram_noconf sdram_bank sdram_ecr sdram_alea1 sdram_alea2 sdram_alea3 sdram_refresh dcache_hit dcache_hit_x dcache_coh dcache_coh_x dcache_bank dcache_code dcache_code_x dcache_alea1 dcache_alea2 dcache_alea_x}
mkdir -p "$W"; T=$W/$$; mkdir "$T"; cd "$C" || exit 1
awk '/^module im1r_sdram/{s=1} !s; s && /^endmodule/{s=0}' im1_ref.v > "$T/im1_sans.v"
sed 's/^module im1r_sdram /module im1r_sdram_o /' im1_ref.v > "$T/im1_o.v"
[ $O = 1 ] && F="$T/im1_o.v $S/sonde.v" || F="$T/im1_sans.v $S/sdram_ddr.v $M/pont_cpu.v $M/afifo.v $M/mem_arb.v"
un() { b=$1; iverilog -g2012 -DIM1_SIM $D -s tb_cpu_rapide_$b -o "$T/$b" tb_cpu_rapide.v $F sdram/sdram_model.v es/es_ref.v es/usb_host_es.v es/audio_es.v > "$T/$b.cmp" 2>&1 || { echo "$b COMPILATION : $(grep -m1 error "$T/$b.cmp")"; return; }
    vvp -n "$T/$b" > "$T/$b.log" 2>&1; printf '%-14s %s | %s\n' "$b" "$(grep -E '^(OK|ECHEC)' "$T/$b.log" | tail -1 | cut -c1-70)" "$(grep BILAN "$T/$b.log")$(grep -m2 'ERREUR' "$T/$b.log" | tr '\n' ' ')"; rm -f "$T/$b"; }
export -f un; export T S D F; echo "$B" | tr ' ' '\n' | xargs -P "$J" -I{} bash -c 'un {}'
