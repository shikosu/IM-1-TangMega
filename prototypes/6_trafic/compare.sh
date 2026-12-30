#!/bin/bash
# compare.sh "<prefixes>" <etiquettes...> : compare la memoire finale a celle de la SDRAM (etiquette sd). Un resultat absent compte comme mauvais.
. "$(dirname "$0")/env.sh"; pf=$1; shift; nb=0; bad=0; R=$T/w/res
for p in $pf; do for f in $R/sd/$p*.txt; do [ -f "$f" ] || { echo "aucun resultat SDRAM pour $p"; bad=$((bad+1)); continue; }
    n=$(basename "$f" .txt); a=$(grep -h '^HASH' "$f")
    for q in "$@"; do b=$(grep -h '^HASH' "$R/$q/$n.txt" 2>/dev/null); nb=$((nb+1)); r=identique
        { [ -n "$a" ] && [ "$a" = "$b" ]; } || { r="DIFFERENT [$a] [$b]"; bad=$((bad+1)); }
        echo "$n $q cycles $(grep -h '^CYC' "$f" | cut -d' ' -f2) -> $(grep -h '^CYC' "$R/$q/$n.txt" 2>/dev/null | cut -d' ' -f2) $r"; done; done; done
echo "BILAN : $nb comparaisons, $bad mauvaises"; [ $bad = 0 ]
