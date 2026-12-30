#!/bin/bash
# lance.sh <etiquette> <orig|ddr> <defines> <bancs...>
cd /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/gfxsim/w; tag=$1; mode=$2; defs=$3; shift 3; mkdir -p out
G="gfx/gfx_ref.v gfx/video_gfx.v gfx/tmds_gfx.v gfx/moteur_gfx.v gfx/tri_gfx.v gfx/geo_gfx.v"
[ $mode = orig ] && M="gfx/sdram_gfx_orig.v ../bilan.v" || M="gfx/sdram_gfx_ddr.v ../adapt_gfx.v ../modele_ip.v ../bilan.v"
for b in "$@"; do case $b in tb_gimg*|tb_gdbuf) f=tb_gimg.v;; tb_g2d*) f=tb_g2d.v;; tb_gtri*) f=tb_gtri.v;; tb_ggeo*) f=tb_ggeo.v;; tb_gtex*) f=tb_gtex.v;; tb_gsdram*) f=tb_gsdram.v;; tb_glignev*) f=tb_glignev.v;; *) f=tb_gtransp.v;; esac
 V=tb_gvid.v; [ $f = tb_gsdram.v ] && V=""
 iverilog -g2012 -DIM1_SIM $defs -s $b -o out/$tag.$b $f $V gfx/verif/sdram_rafale_model.v im1_ref.v $G $M > out/$tag.$b.cmp 2>&1 || { echo "$tag $b COMPILATION"; tail -3 out/$tag.$b.cmp; continue; }
 s=$(date +%s); vvp -n out/$tag.$b > out/$tag.$b.log 2>&1; echo "$tag $b $(( $(date +%s)-s ))s : $(grep -E '^(OK|ECHEC)' out/$tag.$b.log | tail -1 | cut -c1-90) $(grep -c "LIGNE EN RETARD" out/$tag.$b.log) $(grep BILAN\ cyc out/$tag.$b.log)"; done
