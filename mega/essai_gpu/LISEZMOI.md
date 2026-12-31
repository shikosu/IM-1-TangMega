# Essai du GPU de portage sur la vraie DDR3 (Tang Mega 138K Dock 31005)

Projet à part, à charger **en SRAM** : il ne touche pas à la flash et disparaît à l'extinction. Il n'y a pas encore de CPU : un petit séquenceur le remplace sur le bus.

```
essai_seq ─ im1r_gbridge ─ bus 8 bits ─ GPU complet (cache compris) ─ pont ┐
  25,2 MHz                                74,25 MHz                        ├─ arbitre ─ IP DDR3 Gowin ─ 2 puces, 32 bits
                                          └─ HDMI 720p      essai_cpu ─────┘   100 MHz
```

## Ce que l'essai vérifie

1. **Auto-test du GPU** : écrit puis relit ses 8 Mo de DDR3, à travers le cache, le pont et l'arbitre.
2. **Dessin** : une image 1280 × 720 (3D avec Z, transparence, texte, traits, copies), dans deux tampons à tour de rôle.
3. **Relecture** : l'image entière est relue par la fenêtre `0xE000`, et sa somme comparée à celle du modèle `coeurs/outils/gfx_model.py`.
4. **Charge du CPU** : `essai_cpu` écrit et relit sans arrêt l'autre moitié de la mémoire, et vérifie ses données.
5. **Écran** : l'image doit être celle de `build/src/essai_image.png`, sans ligne en retard.

## Utilisation (Mac)

```sh
bash construire.sh       # placements 3 1 2 4, puis les memes avec duplication des bascules (3r 1r 2r 4r), jusqu'au premier qui tient les délais
bash charger.sh 30       # charge en SRAM et lit le port série pendant 30 s
```

Une ligne par seconde (nombres en hexadécimal) :

`GPU+DDR3 autotest=1 images justes=0003 fausses=0000 tard=00 bus=0000 cpu=0123ABCD faux=0000 bloque=0`

| Champ | Sens | Attendu |
|---|---|---|
| `autotest` | 0 en cours, 1 juste, 2 faux | 1 |
| `images justes` / `fausses` | images dont la somme est celle du modèle, ou non | monte / 0 |
| `tard` | images où le GPU signale une ligne en retard | 00 |
| `bus` | 2 chiffres : registres `GFX_CERR` ou `GFX_LOST` non nuls ; 2 chiffres : lectures sans réponse | 0000 |
| `cpu` / `faux` | paquets relus par la charge du CPU / faux | monte / 0 |
| `bloque` | 1 : plus aucun progrès depuis 2,7 s | 0 |

LED V13 : éteinte = démarrage, clignote = tout est juste, fixe = une erreur a été vue. PMOD0 : 6 LED du GPU, « horloges stables », « DDR3 prête » (sens d'allumage du module non vérifié). Bouton 0 (AA13) : recommencer.

`hdmi_dir` (K14) est à 1 : correct sur le Dock **31005** seulement. Sur 31002 et 31004, cette broche ne doit pas être pilotée.

## Simulation

`bash sim/essai.sh` : le même sommet en entier, avec des modèles simples des PLL et de l'IP. Réductions : somme sur 3 banques au lieu de 225, auto-test sur 16 Ko.
Pannes volontaires, l'essai doit échouer : `+panne_cpu=500` (une écriture du CPU perdue), `+perdu=23100` (un paquet de l'image jamais écrit).
Compter 10 à 20 minutes par passage. Le modèle de l'IP est simplifié : il ne remplace pas l'essai sur la carte.

Dernier passage complet (31/12/2026, 3e tour, Verilog du GPU et de l'arbitre de `87f5a18`) : auto-test juste, 2 images identiques au modèle avec l'écran actif, 0 ligne en retard, 386 465 paquets du CPU relus sans faute, 0 violation du protocole. Les deux pannes volontaires sont détectées, chacune du bon côté.
