#!/bin/bash
# run.sh <SDRAM|IDEAL|PROTO> <dossier de scene> [plusargs...] : une scene, GPU reel, une ligne CYC et une empreinte de la memoire finale.
#   +scan=1 ecran 720p actif ; +win=1 fenetre martelee ; PROTO : +latl=26 +lign=7 +lige=10 +tref=28 = valeurs mesurees sur la carte
#   (defaut prudent : +latl=30 +lign=12 +tref=35) ; LS=9 dans l'environnement = cache de 32 Kio
. "$(dirname "$0")/env.sh"; m=$1; d=$2; shift 2; R=$COEURS/gfx; P=$T/proto; L=${LS:-8}
if [ $m = PROTO ]; then G=$(cd "$GPU" && pwd); X=$T/w/p_$L.$(echo "$G" | cksum | cut -d" " -f1); S="$P/h.v $G/moteur_gfx.v $G/tri_gfx.v $R/geo_gfx.v $R/video_gfx.v $G/memc_gfx.v $G/ecr_diff.v $P/ddr_modele.v"; D="-DMEM_DDR -DINDICES -DLSV=$L -I$T"
else X=$T/w/h_$m; S="$T/tb/h.v $R/moteur_gfx.v $R/tri_gfx.v $R/geo_gfx.v $R/video_gfx.v $R/sdram_gfx.v $T/tb/puce_legere.v $T/tb/mem_ideal.v"; D="-DMEM_$m"; fi
if [ ! -f $X ] || [ -n "$(find $T/proto $T/tb $R $GPU -maxdepth 1 -name '*.v' -newer $X)" ]; then (cd $T && iverilog -g2012 -DIM1_SIM $D -s h -o $X.$$ $S) 2> $X.log && mv $X.$$ $X || { cat $X.log; exit 1; }; fi
vvp -n $X +dir=$d "$@"
