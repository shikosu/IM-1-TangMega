# env.sh : chemins communs, lu par tous les scripts. A changer par variables d'environnement si le dossier est ailleurs.
# Place prevue : prototypes/6_trafic/ du depot IM-1-TangMega. Tout ce qui est produit va dans w/ (a ne pas versionner).
T=$(cd "$(dirname "$0")" && pwd); case $T in */syn) T=${T%/syn};; esac
COEURS=${COEURS:-$T/../../coeurs}          # Verilog du GPU d'origine (gfx/) et bancs officiels (tb_g*.v)
BILAN=${BILAN:-$T/../3_memoire/bilan.v}    # compteurs de l'agent memoire
# GPU : dossier des moteurs et du cache a essayer (proto = version de l'agent ; ../../mega/gfx = version de portage)
GPU=${GPU:-$T/proto}
mkdir -p $T/w
