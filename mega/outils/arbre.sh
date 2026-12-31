#!/bin/bash
# arbre.sh <dossier neuf> : version de portage des outils = copie de coeurs/ + correctifs de mega/outils/*.patch. coeurs/ n'est jamais modifie.
# Sert a lancer l'emulateur, ou la suite de reference : cd <dossier> && python3 outils/run_tests_par.py -j N
# Correctifs : im1rapide.patch (emulateur rapide : LINE_V et reglages de la version 2 gardes au reset du bus).
D=$1; I=$(cd "$(dirname "$0")" && pwd); C=$I/../../coeurs
[ -n "$D" ] || { echo "usage : arbre.sh <dossier neuf>" >&2; exit 2; }
[ ! -e "$D" ] || { echo "ECHEC : $D existe deja ; donner le nom d'un dossier qui n'existe pas encore" >&2; exit 2; }
cp -R "$C" "$D" || exit 1; mkdir -p "$D/build"
for p in "$I"/*.patch; do patch -s -p1 -d "$D" < "$p" >&2 || { echo "ECHEC : $p ne s'applique pas" >&2; exit 1; }; echo "applique : $(basename "$p")"; done
