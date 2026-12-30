#!/bin/sh
# lance.sh étiquette (orig | var) LMAX TROU banc=fichier…
cd "$(dirname "$0")"; e=$1 q=$2 l=$3 t=$4; shift 4
G="gfx/gfx_ref.v gfx/video_gfx.v gfx/tmds_gfx.v gfx/moteur_gfx.v gfx/tri_gfx.v gfx/geo_gfx.v"
[ $q = orig ] && G="$G gfx/sdram_gfx.v" || G="$G gfx/sdram_gfx_o.v gfx/sdram_var.v"
for x in "$@"; do b=${x%%=*}; f=${x#*=}
 ( iverilog -g2005 -DIM1_SIM -DLMAX=$l -DTROU=$t -s $b -o build/${e}_$b $f tb_gvid.v gfx/verif/sdram_rafale_model.v im1_ref.v $G > build/${e}_$b.log 2>&1 || { echo "$e $b COMPILATION : $(grep -m1 error build/${e}_$b.log)"; exit; }
   s=$(date +%s); perl -e 'alarm shift; exec @ARGV' 1500 vvp -n build/${e}_$b >> build/${e}_$b.log 2>&1
   echo "$e $b : $(grep -E '^(OK|ECHEC)' build/${e}_$b.log | tail -1) ($(($(date +%s)-s)) s)" ) &
done; wait
