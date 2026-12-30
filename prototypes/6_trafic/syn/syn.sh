#!/bin/bash
# syn.sh <etiquette> : synthese, placement et routage du cache + file d'ecriture SEULS (GW5AST-138 C), horloge demandee 74,25 MHz. Resultat : w/syn/<etiquette>/impl/pnr/haut.tr et haut.rpt.txt
. "$(dirname "$0")/env.sh"; D=$T/w/syn/$1; mkdir -p $D; cd $D; cp $T/proto/memc_gfx.v memc.v; cp $T/proto/ecr_diff.v $T/syn/haut.v .
echo 'create_clock -name clk -period 13.468 -waveform {0 6.734} [get_ports {clk}]' > h.sdc
cat > h.tcl <<X
set_device -device_version C GW5AST-LV138PG484AC1/I0
set_option -verilog_std sysv2017
add_file -type verilog $D/memc.v
add_file -type verilog $D/ecr_diff.v
add_file -type verilog $D/haut.v
add_file -type sdc $D/h.sdc
set_option -top_module haut
set_option -output_base_name haut
set_option -timing_driven 1
set_option -gen_text_timing_rpt 1
run all
X
L=/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA/IDE/lib; DYLD_FRAMEWORK_PATH=$L DYLD_LIBRARY_PATH=$L ${L%lib}bin/gw_sh h.tcl > log.txt 2>&1; tail -3 log.txt
