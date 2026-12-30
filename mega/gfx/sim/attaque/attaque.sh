#!/bin/sh
# usage : [GPU=dossier] ./attaque.sh [premiere_graine] [nombre] [options du banc : +cycles=40000 +reel=1 +ordre_d2=1 ...]
# GPU : dossier du Verilog attaque (memc_gfx.v, ecr_diff.v, sim/ddr_modele.v) ; defaut mega/gfx. LSV : -DLSV (defaut 8).
ICI=$(cd "$(dirname "$0")" && pwd)
GPU=${GPU:-$ICI/../..}
MOD="$GPU/sim/ddr_modele.v"; [ -f "$MOD" ] || MOD="$ICI/../ddr_modele.v"
g0=${1:-1}; nb=${2:-4}; [ $# -ge 2 ] && shift 2 || shift $#
mkdir -p "$ICI/w"; [ -f "$ICI/w/.gitignore" ] || echo '*' > "$ICI/w/.gitignore"
# profondeurs des files wq / vq, lues dans la source (sinon 4)
P_WQ=${P_WQ:-$(sed -n 's/.*wq_l *\[0:\([0-9]*\)\].*/\1/p' "$GPU/memc_gfx.v" | head -1)}; P_WQ=$(( ${P_WQ:-3} + 1 ))
P_VQ=${P_VQ:-$(sed -n 's/.*vq_l *\[0:\([0-9]*\)\].*/\1/p' "$GPU/memc_gfx.v" | head -1)}; P_VQ=$(( ${P_VQ:-3} + 1 ))
iverilog -g2012 -DIM1_SIM -DP_WQ=$P_WQ -DP_VQ=$P_VQ -DLSV=${LSV:-8} -o "$ICI/w/tb.vvp" "$ICI/tb_attaque.v" "$GPU/memc_gfx.v" "$GPU/ecr_diff.v" "$MOD" || exit 2
ko=0; i=0
while [ $i -lt $nb ]; do
    g=$((g0 + i)); i=$((i + 1))
    # latences de la memoire : un jeu par graine, dont des extremes
    case $((g % 6)) in
        0) M="" ;;
        1) M="+latl=1 +lign=1 +lige=1 +tref=1" ;;
        2) M="+latl=400 +lign=12 +tref=35" ;;
        3) M="+latl=30 +lign=60 +lige=90 +tref=250" ;;
        4) M="+latl=60 +cpup=20 +gpa=3 +hach=1" ;;
        5) M="+latl=150 +lign=40 +cpup=1 +gpa=1" ;;
    esac
    vvp -n "$ICI/w/tb.vvp" +graine=$g $M "$@" > "$ICI/w/g$g.log" 2>&1
    grep -E '^(FAUTE|AVERT|RESULTAT|T )' "$ICI/w/g$g.log" | head -${LIG:-4}
    grep -q '^RESULTAT OK' "$ICI/w/g$g.log" || ko=$((ko + 1))
done
echo "graines en faute : $ko / $nb (journaux : $ICI/w/g*.log)"
[ $ko -eq 0 ]
