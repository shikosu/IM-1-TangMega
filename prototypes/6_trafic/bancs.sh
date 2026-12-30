#!/bin/bash
# bancs.sh <proto|orig> "<plusargs>" <bancs...> : bancs officiels INCHANGES (coeurs/tb_g*.v), avec le prototype ou avec la SDRAM d'origine
# VERIF = dossier build/ rempli par les generateurs coeurs/gfx/verif/gen_*.py (lances par coeurs/gfx/run_gfx_tests.sh ; numpy requis).
# ATTENTION : sans ces fichiers les bancs impriment quand meme « OK » sans rien tester ; ce script les marque INVALIDE.
. "$(dirname "$0")/env.sh"; q=$1; pa=$2; shift 2; R=$COEURS/gfx; P=$T/proto; W=$T/w/bancs; mkdir -p $W/out $W/gfx; cd $W
ln -sfn ${VERIF:-$COEURS/build} build
cp $COEURS/*.hex .; cp -R $R/verif gfx/; awk '/^module im1gfx_sdtest/{p=1} p' $R/sdram_gfx.v > sdtest.v      # l'auto-test est la 2e moitie de sdram_gfx.v
if [ $q = proto ]; then D=-DBANC; G="$P/banc/gfx_ref.v $P/moteur_gfx.v $P/tri_gfx.v sdtest.v $P/memc_gfx.v $P/ecr_diff.v $P/ddr_modele.v $P/banc/memc_banc.v"
else D=; G="$R/gfx_ref.v $R/moteur_gfx.v $R/tri_gfx.v $R/sdram_gfx.v"; fi
for b in "$@"; do case $b in tb_gimg*|tb_gdbuf) f=tb_gimg.v;; tb_g2d*) f=tb_g2d.v;; tb_gtri*) f=tb_gtri.v;; tb_ggeo*) f=tb_ggeo.v;; tb_gtex*) f=tb_gtex.v;; tb_glignev*) f=tb_glignev.v;; *) f=tb_gtransp.v;; esac
 iverilog -g2012 -DIM1_SIM $D -s $b -o out/$q.$b $COEURS/$f $COEURS/tb_gvid.v gfx/verif/sdram_rafale_model.v $COEURS/im1_ref.v $R/video_gfx.v $R/tmds_gfx.v $R/geo_gfx.v $G $BILAN > out/$q.$b.cmp 2>&1 || { echo "$q $b COMPILATION"; tail -5 out/$q.$b.cmp; continue; }
 vvp -n out/$q.$b $pa > out/$q.$b.log 2>&1; grep -q "Unable to open" out/$q.$b.log && { echo "$q $b INVALIDE : fichiers de build/ manquants"; continue; }; echo "$q $b : $(grep -E '^(OK|ECHEC)' out/$q.$b.log | tail -1 | cut -c1-60) tard $(if [ $q = proto ]; then grep -c "LIGNE EN RETARD" out/$q.$b.log; else echo "non mesure (compteur absent en mode orig)"; fi) $(grep 'BILAN cyc' out/$q.$b.log)"; done
