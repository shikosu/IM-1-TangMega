#!/bin/sh
# Construit le bitstream du test DDR3 en ligne de commande. Usage : sh construire.sh
# Le code de l'IP DDR3 et de PLL_INIT appartient à Gowin : il est lu dans l'IDE installé, jamais recopié dans le dépôt.
set -e
ICI=$(cd "$(dirname "$0")" && pwd); B=$ICI/build/syn; mkdir -p "$B"
G=${GOWIN:-/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA/IDE}
IP=$G/ipcore/DDR3/data/ddr3_1_4code_hs
[ -f "$IP/ddr3_1_4code_hs.v" ] || { echo "IP DDR3 introuvable dans $IP"; exit 2; }
python3 "$ICI/gen_textes.py"
# DDR3_TOP.v inclut gwmc_local_param.v (IDE) et gwmc_param.v (nos réglages) : tout est réuni dans build/syn/ip
mkdir -p "$B/ip"; cp "$IP/DDR3_TOP.v" "$IP/gwmc_local_param.v" "$IP/ddr3_1_4code_hs.v" "$G/ipcore/PLL_ADV/data/PLL/pll_init.v" "$B/ip/"
cp "$ICI"/ip/*.v "$B/ip/"
cat > "$B/ddt.tcl" <<FIN
set_device -device_version C GW5AST-LV138PG484AC1/I0
set_option -verilog_std sysv2017
set_option -include_path {$B/ip;$ICI}
add_file -type verilog $B/ip/ddr3_1_4code_hs.v
add_file -type verilog $B/ip/DDR3_TOP.v
add_file -type verilog $B/ip/pll_init.v
add_file -type verilog $ICI/ddt_test.v
add_file -type verilog $ICI/ddt_top.v
add_file -type cst $ICI/ddt.cst
add_file -type sdc $ICI/ddt.sdc
set_option -top_module ddt_top
set_option -output_base_name ddt
set_option -timing_driven 1
set_option -place_option 2
set_option -gen_text_timing_rpt 1
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
run all
FIN
cd "$B"; rm -f impl/pnr/ddt*.fs
DYLD_FRAMEWORK_PATH=$G/lib DYLD_LIBRARY_PATH=$G/lib "$G/bin/gw_sh" ddt.tcl > syn.log 2>&1 || true
grep -E "^(ERROR|WARN)" syn.log | sort | uniq -c | sort -rn | head -40
[ -f impl/pnr/ddt.fs ] || { echo "PAS de bitstream, voir $B/syn.log"; tail -5 syn.log; exit 1; }
V=$(sed -n 's/.*Setup Violated Endpoints>:\([0-9]*\).*/\1/p' impl/pnr/ddt.tr | head -1); H=$(sed -n 's/.*Hold Violated Endpoints>:\([0-9]*\).*/\1/p' impl/pnr/ddt.tr | head -1)
grep -A5 "^2.3 Max Frequency Summary" impl/pnr/ddt.tr | tail -3
if [ "$V" != 0 ] || [ "$H" != 0 ]; then mv impl/pnr/ddt.fs impl/pnr/ddt_REFUSE.fs; echo "DELAIS NON TENUS : $V setup, $H hold. Bitstream refuse."; exit 1; fi
echo "bitstream : $B/impl/pnr/ddt.fs"
