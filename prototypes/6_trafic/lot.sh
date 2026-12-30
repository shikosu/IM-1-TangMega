#!/bin/bash
# lot.sh <SDRAM|IDEAL|PROTO> <etiquette> "<dossiers>" [plusargs...] : plusieurs scenes, P en parallele (defaut 4) ; resultats w/res/<etiquette>/<nom>.txt
. "$(dirname "$0")/env.sh"; m=$1; e=$2; ds=$3; shift 3; mkdir -p $T/w/res/$e
"$T/run.sh" $m $T/w/micro/line_vert +maxc=10 > /dev/null 2>&1      # compile une fois
for d in $ds; do while [ $(jobs -rp | wc -l) -ge ${P:-4} ]; do sleep 1; done; ("$T/run.sh" $m $d "$@" 2>&1 | grep -v WARNING > $T/w/res/$e/$(basename $d).txt) & done; wait
