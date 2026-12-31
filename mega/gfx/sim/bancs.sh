#!/bin/bash
# bancs.sh [-j N] [-a] [-o "<plusargs>"] [bancs...] : joue les bancs officiels de coeurs/ (inchanges, sauf tb_g2dfifo) sur le GPU de portage (mega/gfx) et un modele de DDR3.
#   sans nom de banc : tous ceux de la liste TOUS (compter 20 a 40 min sur 10 coeurs ; les bancs 720p et 54 sont les plus longs)
#   -a : passe par le vrai pont et le vrai arbitre (mega/mem) devant un modele de l'IP (ddr_arb.v), au lieu de ddr_modele.v ; +cpup=1 : CPU toujours en attente
#   -o : reglages du modele de DDR3 ; par defaut les valeurs mesurees sur la carte (mega/test_ddr3/mesures)
# Besoin : iverilog 12 ou plus, python3 avec numpy. Travail dans sim/w/ (ignore par git), sur une copie de coeurs/ : l'original n'est jamais touche.
# Une ligne par banc : OK, ECHEC, COMPILATION ou INVALIDE (fichiers attendus absents : le banc dirait « OK » sans rien verifier).
S=$(cd "$(dirname "$0")" && pwd); M=$S/..; RACINE=$S/../../..; W=$S/w; C=$W/coeurs
J=4; O="+latl=26 +lign=7 +lige=10 +tref=28"
TOUS="tb_g2d tb_g2dfifo tb_g2dswap tb_g2d720 tb_g2d54 tb_gimg tb_gdbuf tb_gimg480 tb_gimg720 tb_gtri_rej tb_gtri_z tb_gtri_maille tb_gtri tb_gtri720 tb_gtri54
 tb_ggeo tb_ggeo_ale tb_ggeo_rst tb_ggeo54 tb_gtex_bayer tb_gtex_ale tb_gtex tb_gtex720 tb_gtransp_ale tb_gtransp_blit tb_gtransp_tri tb_gtransp720
 tb_gv2 tb_gv2_ale tb_gv2_54 tb_glignev tb_glignev_ale tb_glignev_rst tb_glignev54 tb_glignev_stat"
A=; while getopts aj:o: x; do case $x in j) J=$OPTARG;; a) A="-DARB";; o) O=$OPTARG;; *) exit 2;; esac; done; shift $((OPTIND-1))
B=${*:-$TOUS}; export PYTHONDONTWRITEBYTECODE=1
if [ ! -f "$W/pret" ]; then          # copie de travail et fichiers attendus, une seule fois (effacer sim/w pour recommencer)
    rm -rf "$W"; mkdir -p "$W/out"; cp -R "$RACINE/coeurs" "$C"; mkdir -p "$C/build/verif"; cd "$C" || exit 1
    for g in gen_2d gen_tri gen_geo gen_tex gen_transp gen_v2 gen_glignev; do
        python3 gfx/verif/$g.py > build/$g.log 2>&1 || { echo "$g ECHEC (voir $C/build/$g.log)"; exit 1; }; done
    awk '/^module im1gfx_sdtest/{p=1} p' gfx/sdram_gfx.v > "$W/sdtest.v"          # l'auto-test est la 2e moitie de sdram_gfx.v
    touch "$W/pret"
fi
un() {
    b=$1; cd "$C" || return
    case $b in tb_gimg*|tb_gdbuf) f=tb_gimg.v;; tb_g2d*) f=tb_g2d.v;; tb_gtri*) f=tb_gtri.v;; tb_ggeo*) f=tb_ggeo.v;; tb_gtex*) f=tb_gtex.v;;
        tb_glignev*) f=tb_glignev.v;; tb_gv2*|tb_gtransp*) f=tb_gtransp.v;; *) echo "$b INCONNU"; return;; esac
    s=$(date +%s); L=$W/out/$b.log
    # tb_g2dfifo seul est adapte (tb_g2dfifo.patch) : il supposait un CLEAR lent, et 0 ecriture apres un reset. Voir REPRISE.md § 7.
    if [ $b = tb_g2dfifo ]; then f=$W/tb_g2dfifo.v; patch -s -o "$f" tb_g2d.v "$S/tb_g2dfifo.patch" || { echo "$b PATCH"; return; }; fi
    iverilog -g2012 -DIM1_SIM -DBANC $A -s $b -o "$W/out/$b" $f tb_gvid.v gfx/verif/sdram_rafale_model.v im1_ref.v gfx/video_gfx.v gfx/geo_gfx.v \
        "$M/gfx_ref.v" "$M/moteur_gfx.v" "$M/tri_gfx.v" "$M/memc_gfx.v" "$M/ecr_diff.v" "$M/tmds_gfx.v" "$W/sdtest.v" "$S/ddr_modele.v" ${A:+"$S/ddr_arb.v" "$M"/../mem/*.v} "$S/memc_banc.v" \
        "$S/bilan.v" > "$L" 2>&1 || { echo "$b COMPILATION (voir $L)"; return; }
    vvp -n "$W/out/$b" $O > "$L" 2>&1
    r=$(grep -E '^(OK|ECHEC)' "$L" | tail -1 | cut -c1-70); [ -n "$r" ] || r="ECHEC : pas de ligne OK/ECHEC"
    grep -q "Unable to open" "$L" && r="INVALIDE : fichiers attendus absents"
    grep -q -E "ERREUR (memc|ddr_arb|pont_gpu|file de retour)" "$L" && r="ECHEC memoire : $(grep -m1 -E "ERREUR (memc|ddr_arb|pont_gpu|file de retour)" "$L")"
    printf '%-16s %5ds  retard %s  %s\n' $b $(($(date +%s)-s)) "$(grep -c 'LIGNE EN RETARD' "$L")" "$r"
}
export -f un; export M S W C O A RACINE
echo "$B" | tr -s ' \n' '\n' | grep . | xargs -P "$J" -I{} bash -c 'un {}'
