#!/bin/sh
# echantillon de la suite sur l'arbre fusionne (main + v2 + LINE_V)
GFX="gfx/gfx_ref.v gfx/video_gfx.v gfx/tmds_gfx.v gfx/sdram_gfx.v gfx/moteur_gfx.v gfx/tri_gfx.v gfx/geo_gfx.v"; ES="es/es_ref.v es/usb_host_es.v es/audio_es.v"; M=gfx/verif/sdram_rafale_model.v
python3 outils/im1asm.py exemples/gfx_link_sim.asm build/gfx_link_prog.hex > /dev/null
python3 outils/im1asm.py exemples/tassement_sim.asm build/tassement_prog.hex > /dev/null
python3 gfx/verif/gen_transp.py > build/gen_transp.log 2>&1 || echo "gen_transp ECHEC"
python3 gfx/verif/gen_glignev.py > build/gen_glignev.log 2>&1 || echo "gen_glignev ECHEC"
python3 gfx/verif/gen_geo.py > build/gen_geo.log 2>&1 || echo "gen_geo ECHEC"
python3 gfx/verif/gen_2d.py > build/gen_2d.log 2>&1 || echo "gen_2d ECHEC"
v() { tb=$1; shift; iverilog -g2005 -DIM1_SIM -s $tb -o build/$tb "$@" 2> build/$tb.log || { echo "$tb ECHEC compil"; return; }; echo "$tb : $(vvp -n build/$tb | tee -a build/$tb.log | grep -E '^(OK|ECHEC)' | tail -1 | cut -c1-150)"; }
p() { echo "$1 : $(python3 outils/$1.py 2>&1 | tail -1)"; }
( v tb_glink_sys '-DGLINK_PROG="build/gfx_link_prog.hex"' tb_glink.v im1_ref.v $ES $GFX $M gfx/verif/gowin_prims_sim.v
  v tb_glink tb_glink.v im1_ref.v $GFX
  v tb_glignev tb_glignev.v tb_gvid.v $M im1_ref.v $GFX
  v tb_glignev_ale tb_glignev.v tb_gvid.v $M im1_ref.v $GFX
  v tb_glignev_stat tb_glignev.v tb_gvid.v $M im1_ref.v $GFX ) &
( v tb_gv2 tb_gtransp.v tb_gvid.v $M im1_ref.v $GFX
  v tb_gv2_ale tb_gtransp.v tb_gvid.v $M im1_ref.v $GFX
  v tb_ggeo tb_ggeo.v tb_gvid.v $M im1_ref.v $GFX
  v tb_g2dfifo tb_g2d.v tb_gvid.v $M im1_ref.v $GFX ) &
( v tb_tassement tb_tassement.v sdram/sdram_model.v im1_ref.v
  v tb_cpu_rapide_dir tb_cpu_rapide.v im1_ref.v
  p test_gfx_ligne_v_emu; p test_gfx_transp_emu; p test_gfx_geo_emu; p test_gfx_2d_emu; p test_anim_emu; p test_souris_emu ) &
wait
