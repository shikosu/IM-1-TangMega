#!/bin/bash
# synthese.sh [placement 0 a 4] : synthese, placement et routage du GPU de portage COMPLET (cache et file compris), sans l'arbitre ni l'IP DDR3.
# But : savoir si 74,25 MHz sont tenus. Ne produit rien a charger sur la carte. Mac avec l'IDE Gowin seulement. Resultat dans syn/w/p<n>/.
S=$(cd "$(dirname "$0")" && pwd); M=$S/..; C=$S/../../../coeurs; N=${1:-2}; W=$S/w/p$N
G=${GOWIN:-/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA/IDE}
rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1; cp "$C/font_ref.hex" .
awk '/^module im1gfx_sdtest/{p=1} p' "$C/gfx/sdram_gfx.v" > sdtest.v
cat > gpu.sdc <<X
create_clock -name clk_core -period 13.468 [get_ports {clk_core}]
create_clock -name clk_pix -period 13.468 [get_ports {clk_pix}]
create_clock -name bus_clk -period 39.683 [get_ports {bus_clk}]
set_clock_groups -asynchronous -group [get_clocks {clk_core}] -group [get_clocks {clk_pix}] -group [get_clocks {bus_clk}]
X
{ echo "set_device -device_version C GW5AST-LV138PG484AC1/I0"; echo "set_option -verilog_std sysv2017"
  for f in "$M"/{gfx_ref,moteur_gfx,tri_gfx,memc_gfx,ecr_diff,tmds_gfx}.v "$C"/gfx/{geo_gfx,video_gfx}.v "$S/mem_serie.v" "$W/sdtest.v"; do echo "add_file -type verilog {$f}"; done
  echo "add_file -type sdc {$W/gpu.sdc}
set_option -top_module im1gfx_core
set_option -output_base_name e
set_option -timing_driven 1
set_option -place_option $N
set_option -route_option 1
set_option -gen_text_timing_rpt 1
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
run all"; } > e.tcl
DYLD_FRAMEWORK_PATH=$G/lib DYLD_LIBRARY_PATH=$G/lib "$G/bin/gw_sh" e.tcl > journal.txt 2>&1
rm -f impl/pnr/e.fs impl/pnr/e.bin impl/pnr/e.binx impl/pnr/e.pr
[ -f impl/pnr/e.tr ] || { echo "placement $N : ECHEC, voir $W/journal.txt"; grep -m5 ERROR journal.txt; exit 1; }
echo "placement $N"; grep -E "Violated Endpoints" impl/pnr/e.tr; grep -A8 "Max Frequency Summary" impl/pnr/e.tr | grep "MHz"
grep -A32 "^3.1.1 Setup Paths Table" impl/pnr/e.tr | grep -E "^ +[0-9]+ +-?[0-9.]+ " | head -${CHEMINS:-12}
grep -E "^ *(Logic|--LUT|Register|BSRAM|DSP|--SSRAM)" impl/pnr/e.rpt.txt | head -8
