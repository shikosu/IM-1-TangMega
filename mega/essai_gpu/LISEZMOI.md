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

## Sur la carte, le 31/12/2026 : 0 erreur en 30 s

Bitstream du placement 4r (synthèse ci-dessous), chargé en SRAM sur le Dock 31005, port série lu pendant 30 s :

| Contrôle | Résultat |
|---|---|
| Auto-test du GPU, 8 Mo de DDR3 | juste (`autotest=1`) dès la 1re ligne |
| Images 1280 × 720 dessinées, relues et comparées au modèle | **32 justes, 0 fausse**, environ une par seconde |
| Lignes en retard au balayage | 0 |
| Erreurs du GPU ou lectures sans réponse sur le bus | 0 |
| Charge du CPU, en même temps | 145 285 120 paquets de 32 octets relus (4,6 Go), **0 faux** ; 4,83 millions de paquets par seconde, soit 154 Mo/s en lecture et autant en écriture |

**Écran et LED, constatés à l'œil** : l'image s'affiche bien en HDMI 720p, et la LED V13 clignote (tout est juste). C'est la seule preuve pour le codeur TMDS et les sérialiseurs, que le port série ne contrôle pas.

**Essai long, même chargement, sans recharger la puce** : 12,6 min de marche, **808 images justes, 0 fausse, 0 ligne en retard**, 3,65 milliards de paquets du CPU relus (117 Go), 0 faux. Environ 46 s ne sont pas affichées dans le journal : le débogueur garde les 7,7 premiers Ko quand personne ne lit le port, puis perd la suite. Les compteurs d'erreurs sont cumulés dans la puce et valent encore 0 après, donc cette période est couverte aussi.

Le CPU, l'USB, la microSD et le son ne sont pas dans cet essai.

## Synthèse du 31/12/2026 : le placement 4r tient tous les délais

Verilog du 3e tour (`87f5a18`, dépôt à `c6b8626`), Gowin V1.9.11.03 Education. Fréquences en MHz ; marge = période permise − période nécessaire.

| Essai | `clk_core` (74,25) | Marge | `util` (100) | Marge | `clk_pix` (74,25) | `clk_bus` (25,2) | Points en retard | Tient |
|---|---|---|---|---|---|---|---|---|
| 3 | 63,41 | − 2,303 ns | 114,91 | + 1,298 ns | 112,62 | 88,10 | 24 | non |
| 1 | 63,74 | − 2,222 ns | 97,93 | − 0,212 ns | 98,11 | 77,39 | 61 | non |
| 2 | 59,26 | − 3,406 ns | 110,59 | + 0,958 ns | 99,45 | 90,04 | 32 | non |
| 4 | 73,09 | − 0,213 ns | 115,73 | + 1,359 ns | 84,99 | 91,21 | 10 | non |
| 3r | 69,35 | − 0,951 ns | 103,86 | + 0,372 ns | 111,04 | 83,01 | 2 | non |
| 1r | 71,52 | − 0,514 ns | 96,37 | − 0,376 ns | 98,66 | 88,96 | 26 | non |
| 2r | 81,48 | + 1,194 ns | 92,58 | − 0,801 ns | 96,93 | 87,43 | 1 | non |
| **4r** | **75,94** | **+ 0,300 ns** | **103,43** | **+ 0,331 ns** | 88,33 | 82,23 | **0** | **oui** |

`r` = bascules à forte sortance dupliquées (`replicate_resources`) : `clk_core` y gagne 3 à 22 MHz à chaque placement, `util` y perd 2 à 18 MHz. Aucun point en retard en maintien (hold). Occupation, la même partout : 23 % de la logique, 14 % des bascules (18 738, ou 19 266 avec `r`), 140 BSRAM sur 340, 18,5 DSP sur 298, 4 PLL sur 12.

Chemins qui limitent :

| Chemin | Où | Origine |
|---|---|---|
| `u_tri/ec*[32]`, `bm` → `ec0`, `ec1`, `ec2` | Parcours du triangle : le signe des 3 arêtes choisit le pas suivant des mêmes 3 arêtes, en un cycle | Boucle du code d'origine, déjà raccourcie au 3e tour |
| `u_tri/h_go` et `ec1[32]` → `hs0`, `hav0` | Annonce de la zone à charger, vers le cache | Portage |
| `u_ecrd/kv` → `sn` | File d'écriture → cache | Portage |
| `f_aller/vide` → `f_aller/vide`, `u_arb/rs` → `vide` | File entre horloges → choix de l'arbitre → même file | Portage |
| `gwmc_bank_ctrl` | Contrôleur DDR3 (1r seulement) | IP Gowin |

`construire.sh` ne lit que les totaux « setup » et « hold ». Les tables « recovery », « removal » et « minimum pulse width » de `essai.tr` sont à regarder à la main. Pour 4r, elles sont justes : au pire + 4,498 ns, + 0,296 ns et + 1,803 ns. `clk_ser` (371,25 MHz) et `memoire` (400 MHz) n'apparaissent pas dans la dernière : les sérialiseurs HDMI ne sont confirmés que par l'image vue à l'écran.

## Simulation

`bash sim/essai.sh` : le même sommet en entier, avec des modèles simples des PLL et de l'IP. Réductions : somme sur 3 banques au lieu de 225, auto-test sur 16 Ko.
Pannes volontaires, l'essai doit échouer : `+panne_cpu=500` (une écriture du CPU perdue), `+perdu=23100` (un paquet de l'image jamais écrit).
Compter 10 à 20 minutes par passage. Le modèle de l'IP est simplifié : il ne remplace pas l'essai sur la carte.

Dernier passage complet (31/12/2026, 3e tour, Verilog du GPU et de l'arbitre de `87f5a18`) : auto-test juste, 2 images identiques au modèle avec l'écran actif, 0 ligne en retard, 386 465 paquets du CPU relus sans faute, 0 violation du protocole. Les deux pannes volontaires sont détectées, chacune du bon côté.
