#!/bin/bash
# lance.sh etiquette orig|ddr defines bancs
cd /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/cpusim; e=$1 m=$2 d=$3; shift 3; mkdir -p out; [ $m = orig ] && F="im1_orig_m.v mon.v" || F="im1_sans.v ../gfxsim/adapt_gfx.v adapt_cpu.v modele_cpu_m.v mon.v"
for b in "$@"; do iverilog -g2012 -DIM1_SIM $d -s tb_cpu_rapide_$b -o out/$e.$b tb_cpu_rapide.v $F sdram/sdram_model.v es/es_ref.v es/usb_host_es.v es/audio_es.v > out/$e.$b.cmp 2>&1 || { echo "$e $b COMPILATION"; grep error out/$e.$b.cmp | head -4; continue; }
 vvp -n out/$e.$b > out/$e.$b.log 2>&1; echo "$e $b : $(grep -E '^(OK|ECHEC)' out/$e.$b.log | tail -1 | cut -c1-120) | $(grep "^MON" out/$e.$b.log | cut -d, -f4,6) $(grep BILAN out/$e.$b.log)"; done
