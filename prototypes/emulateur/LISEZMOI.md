# Correction de l'émulateur rapide pour le GPU v2 + LINE_V

`im1rapide.patch` s'applique sur `coeurs/` : `patch -p1 -d coeurs < prototypes/emulateur/im1rapide.patch`.
Il ajoute le champ `ligne_v` au cœur en C et garde les réglages de la version 2 au reset du bus.
Contrôle : `python3 outils/test_rapide_emu.py` (environ 10 minutes). Résultat de l'essai : voir la fin de ce fichier.

## Essai du 30/12/2026 (copie de `coeurs/`, `test_rapide_emu.py` au complet)

| Version | Échecs |
|---|---|
| IM-1 d'origine | 0 |
| `coeurs/` actuel (GPU v2 + `LINE_V`) | 4 |
| `coeurs/` + ce correctif | **0** |

Le correctif n'est pas encore appliqué à `coeurs/`.
