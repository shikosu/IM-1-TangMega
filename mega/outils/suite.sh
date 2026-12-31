#!/bin/bash
# suite.sh <dossier neuf> [-j N] [-p k/n] [-l] [tests...] : suite de reference de coeurs/ dans la version de portage des outils (arbre.sh).
#   -p k/n : la k-ieme part sur n (k de 1 a n), pour plusieurs machines ; tests... : seulement ceux-la ; -l : montre la liste sans rien lancer.
# Besoin : Icarus 12, numpy, rsync, dosfstools, mtools. Sous Linux, test_fenetre_emu (swiftc) et test_im1convert (fcntl.F_NOCACHE) ne peuvent pas passer : macOS seulement ;
# test_usb_emu projette une image de 16 Go en memoire (refuse sur une petite machine : vm.overcommit_memory).
I=$(cd "$(dirname "$0")" && pwd); D=$1; shift; J=4; P=1/1; L=0
while [ $# -gt 0 ]; do case "$1" in -j) J=$2; shift 2;; -p) P=$2; shift 2;; -l) L=1; shift;; *) break;; esac; done
bash "$I/arbre.sh" "$D" > /dev/null && cd "$D" || exit 1
command -v mkfs.fat rsync mcopy > /dev/null || echo "ATTENTION : mkfs.fat, mcopy ou rsync absent, des tests echoueront"
python3 - "$J" "$P" "$L" "$@" <<'P'
import sys
sys.path.insert(0, 'outils'); import run_tests_par as r
j, (k, n), l, noms = sys.argv[1], map(int, sys.argv[2].split('/')), sys.argv[3] == '1', set(sys.argv[4:])
tout = r.decoupe('run_tests.sh')                     # une seule fois : decoupe s'appelle elle-meme pour les bancs du GPU
t = [i for i, e in enumerate(tout) if e[0] == 'test' and (not noms or e[1] in noms)]; g = set(t[k - 1::n])
part = [e for i, e in enumerate(tout) if e[0] == 'prep' or i in g]
if l: print('\n'.join(tout[i][1] for i in sorted(g))); sys.exit(0)
r.decoupe = lambda c: part; sys.argv = ['run_tests_par.py', '-j', j]; sys.exit(r.main())
P
