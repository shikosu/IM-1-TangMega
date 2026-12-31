#!/bin/bash
# coeur.sh [bancs...] [+plusargs] : bancs du coeur unique (mega_coeur), en parallele. Icarus 12 ou plus, python3. Sorties dans w/.
#   mega_glink : programme de liaison d'origine (memes valeurs attendues) ; mega_cout : cout de chaque acces ; mega_mon : moniteur, clavier USB, UART, SDRAM, ecran, bouton de reset
#   son : format du PT8211 ; mega_top : le sommet de la carte, avec PLL et IP simulees
S=$(cd "$(dirname "$0")" && pwd); M=$S/../..; R=$M/..; C=$R/coeurs; W=$S/w; mkdir -p "$W"; cd "$W" || exit 1
B=(); A=(); for x in "$@"; do case "$x" in +*) A+=("$x");; *) B+=("$x");; esac; done; [ ${#B[@]} = 0 ] && B=(mega_glink mega_cout mega_mon mega_top son)
cp "$C"/*.hex . ; bash "$M/outils/sources.sh" src || exit 1
python3 "$C/outils/im1asm.py" "$C/exemples/gfx_link_sim.asm" gfx_link_prog.hex > asm.log && python3 "$C/outils/im1asm.py" "$R/prototypes/4_liaison_es/cout.asm" cout.hex >> asm.log || { cat asm.log; exit 1; }
awk '/^module fake_keyboard/{p=1} p; p && /^endmodule/{exit}' "$C/tb_system_ref.v" > clavier.v
SRC="src/*.v clavier.v $M/mem/sim/ip_modele.v $S/mega_sys.v $S/tb_mega.v $S/tb_mega_mon.v $S/tb_son.v"
TOP="$M/coeur/mega_top.v $M/essai_gpu/essai_pll.v $M/essai_gpu/sim/bouchons.v $S/tb_mega_top.v"
for b in "${B[@]}"; do ( P=; [ "$b" = mega_top ] && P=$TOP; iverilog -g2012 -DIM1_SIM -DIM1_DDR -s "tb_$b" -o "$b.vvp" $SRC $P > "$b.log" 2>&1 || { echo "$b : COMPILATION"; grep -m5 -E "error|rror:" "$b.log"; exit; }
    vvp -n "$b.vvp" "${A[@]}" >> "$b.log" 2>&1; echo "$(grep -E '^(OK|ECHEC)' "$b.log" | tail -1) $(grep -c ERREUR "$b.log" | sed 's/^/| ERREUR : /')" ) & done; wait
