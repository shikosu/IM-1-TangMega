#!/bin/sh
# lance.sh étiquette LMAX TROU ORDRE bancs…
cd "$(dirname "$0")"; e=$1 l=$2 t=$3 o=$4; shift 4
for b in "$@"; do
  iverilog -g2005 -DIM1_SIM -DLMAX=$l -DTROU=$t -DORDRE=$o $PLUS -s tb_cpu_rapide_$b -o build/${e}_$b tb_cpu_rapide.v im1_var.v sdram_var.v sdram/sdram_model.v es/es_ref.v es/usb_host_es.v es/audio_es.v > build/${e}_$b.log 2>&1 || { echo "$e $b : COMPILATION"; head -3 build/${e}_$b.log; continue; }
  (vvp -n build/${e}_$b >> build/${e}_$b.log 2>&1; printf '%s %-14s %s\n' $e $b "$(grep -E '^(OK|ECHEC)' build/${e}_$b.log | tail -1)") &
done; wait
