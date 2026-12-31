#!/bin/bash
# construire.sh [essais...] : bitstream de l'essai GPU + DDR3 (Mac avec l'IDE Gowin). Un essai = un numero de placement (0 a 4), suivi de r pour dupliquer les
# bascules a forte sortance (-replicate_resources). Sans argument : 3 1 2 4 3r 1r 2r 4r, et arret au premier qui tient tous les delais. TOUT=1 : ne pas s'arreter. Un bitstream aux delais non tenus est renomme *_REFUSE.fs. Resultat : build/essai.fs, a charger EN SRAM avec charger.sh.
# Le code de l'IP DDR3 et de PLL_INIT appartient a Gowin : il est lu dans l'IDE installe, jamais recopie dans le depot.
I=$(cd "$(dirname "$0")" && pwd); R=$I/../..; T=$I/../test_ddr3; B=$I/build; P=${*:-3 1 2 4 3r 1r 2r 4r}
G=${GOWIN:-/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA/IDE}; IP=$G/ipcore/DDR3/data/ddr3_1_4code_hs
[ -f "$IP/ddr3_1_4code_hs.v" ] || { echo "IP DDR3 introuvable dans $IP"; exit 2; }
mkdir -p "$B/src" "$B/ip"; rm -f "$B/essai.fs"
python3 "$I/gen_image.py" "$B/src" || { echo "gen_image.py : numpy est necessaire (python3 -m pip install numpy)"; exit 2; }
# tout dans un seul dossier : Gowin cherche les fichiers de $readmemh a cote du source
cp "$I"/essai_*.v "$R"/mega/gfx/*.v "$R"/mega/mem/*.v "$R"/coeurs/gfx/{geo_gfx,video_gfx}.v "$R/coeurs/font_ref.hex" "$B/src/"
{ echo '`define IM1_DDR'; cat "$R/mega/gfx/gfx_ref.v"; } > "$B/src/gfx_ref.v"             # le GPU avec son port memoire
awk '/^module im1gfx_sdtest/{p=1} p' "$R/coeurs/gfx/sdram_gfx.v" > "$B/src/sdtest.v"
awk '/^module im1r_gbridge/{p=1} p; p && /^endmodule/{exit}' "$R/coeurs/im1_ref.v" > "$B/src/gbridge.v"
cp "$IP/DDR3_TOP.v" "$IP/gwmc_local_param.v" "$IP/ddr3_1_4code_hs.v" "$G/ipcore/PLL_ADV/data/PLL/pll_init.v" "$T"/ip/*.v "$B/ip/"
cat "$T/ddt.cst" "$I/essai.cst" > "$B/essai.cst"
for n in $P; do
    W=$B/p$n; rm -rf "$W/impl"; mkdir -p "$W"; cp "$B"/src/*.hex "$W/"
    { echo "set_device -device_version C GW5AST-LV138PG484AC1/I0"; echo "set_option -verilog_std sysv2017"; echo "set_option -include_path {$B/ip;$B/src}"
      for f in "$B"/ip/ddr3_1_4code_hs.v "$B"/ip/DDR3_TOP.v "$B"/ip/pll_init.v "$B"/src/*.v; do echo "add_file -type verilog {$f}"; done
      echo "add_file -type cst {$B/essai.cst}
add_file -type sdc {$I/essai.sdc}
set_option -top_module essai_top
set_option -output_base_name essai
set_option -timing_driven 1
set_option -place_option ${n%r}
set_option -route_option 1
$([ "$n" != "${n%r}" ] && echo 'set_option -replicate_resources 1')
set_option -gen_text_timing_rpt 1
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
run all"; } > "$W/e.tcl"
    (cd "$W" && DYLD_FRAMEWORK_PATH=$G/lib DYLD_LIBRARY_PATH=$G/lib "$G/bin/gw_sh" e.tcl > journal.txt 2>&1)
    echo "== placement $n"; grep -E "^ERROR|readmem|Cannot open|EX3988" "$W/journal.txt" | sort -u | head -12
    tr=$W/impl/pnr/essai.tr; [ -f "$tr" ] || { echo "ECHEC, voir $W/journal.txt"; tail -5 "$W/journal.txt"; continue; }
    grep -E "Violated Endpoints" "$tr" | head -2; grep -A12 "Max Frequency Summary" "$tr" | grep "MHz"
    grep -A32 "^3.1.1 Setup Paths Table" "$tr" | grep -E "^ +[0-9]+ +-?[0-9.]+ " | head -${CHEMINS:-12}
    grep -E "^ *(Logic|--LUT|Register|BSRAM|DSP|--SSRAM|PLL)" "$W/impl/pnr/essai.rpt.txt" | head -8
    fs=$W/impl/pnr/essai.fs; [ -f "$fs" ] || { echo "PAS de bitstream, voir $W/journal.txt"; continue; }
    if [ "$(grep -E 'Violated Endpoints' "$tr" | grep -vc ':0$')" = 0 ]; then cp "$fs" "$B/essai.fs"; echo "TOUS LES DELAIS TENUS. Bitstream : $B/essai.fs"; [ -n "$TOUT" ] || exit 0; continue; fi
    mv "$fs" "$W/impl/pnr/essai_REFUSE.fs"; echo "delais non tenus : bitstream refuse"
done
[ -f "$B/essai.fs" ] && exit 0; echo "Aucun essai ne tient les delais."; exit 1
