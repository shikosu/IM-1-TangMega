# GPU de portage (Tang Mega 138K)

Version de `coeurs/gfx/` faite pour travailler devant la DDR3, avec un cache. Registres, commandes, format des images et logiciels : inchangés. `coeurs/` reste la référence et n'est pas modifié.

| Fichier | Rôle | Différence avec `coeurs/gfx/` |
|---|---|---|
| `tri_gfx.v` | Triangles | Écriture couleur + Z en même temps ; annonce au cache de la zone à charger |
| `moteur_gfx.v` | Commandes 2D | CLEAR et FILL en écriture constante ; annonce du rectangle d'un BLIT |
| `gfx_ref.v` | Carte graphique | Câblage des nouveaux ports, rien d'autre |
| `memc_gfx.v` | Cache commun de 16 Kio | Nouveau |
| `ecr_diff.v` | File d'écritures différées | Nouveau |
| `memd_gfx.v` | Cache et file d'écriture réunis, derrière le port `mem_*` du GPU (macro `IM1_DDR`) | Nouveau, câblage seulement |
| `tmds_gfx.v` | Codeur HDMI | Même fonction, moins de portes à la suite |
| `geo_gfx.v`, `video_gfx.v` | – | Pris tels quels dans `coeurs/gfx/` |
| `../mem/` | Ponts vers l'horloge de l'IP, arbitre CPU / GPU, file entre horloges | Nouveau ; arbitre, file et pont du GPU essayés sur la carte le 31/12/2026, pont du CPU simulé seulement |

Principe et gains : `rapports/6_trafic.md`.

## Simulation : `sim/`

```
bash mega/gfx/sim/bancs.sh -j 8                    # les 35 bancs officiels, inchangés
bash mega/gfx/sim/bancs.sh -j 4 tb_gtri_z tb_ggeo  # quelques-uns
```

Besoin : Icarus Verilog 12 ou plus, Python 3 avec numpy. Les bancs 720p et 54 MHz prennent 10 à 25 minutes chacun.

`ddr_modele.v` est un modèle simplifié de la DDR3, réglé par défaut sur les mesures faites sur la carte. Ce n'est pas le modèle de l'IP Gowin.

`bancs.sh -a` remplace `ddr_modele.v` par le vrai pont et le vrai arbitre (`mega/mem/`) devant un modèle de l'IP (`ddr_arb.v`), avec un CPU de banc qui vérifie ses propres données.

`tb_g2dfifo` est le seul banc adapté (`tb_g2dfifo.patch`, choix du 30/12/2026) : F3 retient le moteur par un BLIT de la surface sur elle-même, car un CLEAR est devenu trop court ; F4 accepte que les écritures déjà prises par le cache se terminent après un reset (68 paquets au plus, dans le rectangle demandé, puis plus rien).

Autres essais :
- `prototypes/6_trafic/py/chevauche.py` : 34 listes de triangles, image finale comparée à la SDRAM d'origine ;
- `sim/attaque/` : trafic aléatoire sur les quatre clients, écrit par un agent indépendant. Voir son `LISEZMOI.md`.

### Résultats sur le 3e tour (Verilog de `87f5a18`)

| Essai (31/12/2026) | Résultat |
|---|---|
| Bancs officiels, `tb_g2dfifo` adapté | **35 sur 35 OK**, 0 ligne en retard en 720p |
| Les mêmes, rejoués sur un autre PC avec Icarus 13 (`c6b8626`) | **35 sur 35 OK** |
| Attente maximale du CPU par la fenêtre (limite 767 cycles du bus) | 292 (`tb_g2d54`) |
| `chevauche.py` | 34 images identiques sur 34 |
| `sim/attaque/`, 48 graines et essais dirigés | 0 faute ; **22 mutants tués sur 22** (E2 compris) |
| 4 bancs 720p avec `+cpup=1 +gpa=3`, moteur en marche | 4 sur 4 OK ; CPU : 286 cycles du bus au pire ; balayage : 366 cycles au pire |
| `bancs.sh -a` (vrai pont, vrai arbitre) avec `+cpup=1 +gpa=3` | 10 bancs sur 10 OK ; 832 005 lectures du CPU de banc vérifiées, 0 fausse |
| Codeur TMDS réécrit (`sim/tb_tmds.v`) | égal à l'original sur les 256 octets et les 9 disparités possibles |

`retard 1` s'affiche dans 11 bancs courts, à toutes les versions, jamais en 720p. Ces bancs balayent un écran réduit, beaucoup plus vite que le vrai. Le GPU d'origine avec sa SDRAM signale lui aussi des lignes en retard dans les deux que j'ai rejoués (`tb_gtri_z`, `tb_gtransp_ale`) : ce n'est pas un défaut du cache.

### Résultats sur le 2e tour (Verilog de `a39a0bc`)

| Essai (30/12/2026) | Résultat |
|---|---|
| Bancs officiels, `tb_g2dfifo` adapté | **35 sur 35 OK** |
| Attente maximale du CPU par la fenêtre (limite 767 cycles du bus) | 239 (`tb_g2d54`) |
| `chevauche.py` | 34 images identiques sur 34 |
| `sim/attaque/`, 24 graines avec toutes les options | 0 faute |
| 4 bancs 720p avec `+cpup=1 +gpa=3`, moteur en marche | 4 sur 4 OK, 0 ligne en retard ; CPU : 284 cycles du bus au pire ; balayage : 386 cycles au pire |

Depuis, `gfx_ref.v` a reçu un port mémoire derrière la macro `IM1_DDR` (`tb_ggeo` rejoué, OK) : sans la macro, rien ne change.

### Résultats sur le 1er tour (Verilog du commit `da7abdb`)

| Essai (30/12/2026) | Résultat |
|---|---|
| Bancs officiels, `tb_g2dfifo` adapté | **35 sur 35 OK**, 0 ligne en retard dans les bancs 720p, 480p et 54 MHz |
| `chevauche.py` | 34 images identiques sur 34 |
| `sim/attaque/`, 60 graines avec `+ordre_d2=1 +h_tot=1 +coll=1` | 0 faute ; 21 mutants tués sur 22 (E2 survit) |
| Attente maximale du CPU par la fenêtre, bancs officiels (limite 767 cycles du bus) | 241 (`tb_gtex720`) |
| 4 bancs 720p avec `+cpup=1 +gpa=3`, moteur en marche | 4 sur 4 OK, images exactes, 0 ligne en retard ; CPU : 274 cycles du bus au pire ; balayage : 385 cycles au pire |
| `bancs.sh -a` avec `+cpup=1` | 10 bancs sur 10 OK ; 1 912 893 lectures du CPU de banc vérifiées, 0 fausse |

### Écran 720p pendant que le CPU charge la mémoire (version d'avant, `9586a74`)

`tb_gimg720` avec `+cpup=1 +gpa=3` : une demande du CPU est toujours en attente, et l'arbitre laisse passer 3 paquets GPU au plus après chaque paquet CPU. Journal : `sim/resultats/2026-12-30_720p_charge_cpu.txt`.

| | Sans charge | CPU chargé |
|---|---|---|
| Image 1280 × 720, puis 640 × 360 × 2 + texte | exacte | **exacte** |
| Lignes en retard | 0 | **0** |
| Attente la plus longue du balayage (cycles à 74,25 MHz) | 60 | 68 |
| Accès le plus long par la fenêtre du CPU (cycles du bus, limite 767) | 92 | 115 |

Limites : le moteur graphique était **au repos** (`moteur occupe 0`) ; le CPU et l'arbitre sont ceux du modèle `ddr_modele.v`, pas le vrai `mem_arb`.

## Synthèse : `syn/` (Mac seulement)

`bash mega/gfx/syn/synthese.sh 1` : GPU complet, cache compris, avec un bouchon à la place de l'arbitre et de l'IP. Ne produit rien à charger sur la carte.

**74,25 MHz tenus sur les trois horloges au placement 3** (2e tour, Verilog de `a39a0bc`, 30/12/2026, Gowin V1.9.11.03 Education) :

| `place_option` | `clk_core` | Marge | `clk_pix` | Points en retard |
|---|---|---|---|---|
| 1 | 74,27 MHz | + 0,004 ns | 100,1 MHz | 0 |
| 2 | 71,78 MHz | – 0,464 ns | 85,9 MHz | 3 |
| **3** | **75,01 MHz** | **+ 0,137 ns** | 84,6 MHz | **0** |

La marge est mince et dépend du placement. Cette synthèse contient le GPU et le cache, **pas** le CPU, les entrées/sorties, le pont, l'arbitre ni l'IP DDR3 : tout est à recontrôler quand le cœur unique sera assemblé. Taille : 17 % de la logique, 72 BSRAM sur 340, 18,5 DSP sur 298.

**Recontrôle avec l'IP DDR3 et l'arbitre** (`mega/essai_gpu/`, `0541005`, même Verilog du cache) : **aucun placement ne tient**. Un même code bouge donc beaucoup d'un placement et d'un entourage à l'autre.

| `place_option` | 1 | 2 | 3 | 4 | Demandé |
|---|---|---|---|---|---|
| `clk_core` | 63,5 | 68,0 | 60,4 | 62,4 | 74,25 MHz |
| `util` (horloge de l'IP) | 76,5 | 98,9 | 81,3 | 120,7 | 100 MHz |

D'où le **3e tour** (`87f5a18`). Synthétisé le 31/12/2026 avec l'IP DDR3 et l'arbitre, il **tient au placement 4 avec duplication des bascules** (75,94 MHz, marge + 0,300 ns), et à aucun placement sans elle. **Essayé sur la carte le même jour : 32 images justes sur 32, 0 ligne en retard.** Tableaux dans `mega/essai_gpu/LISEZMOI.md`. Contenu : décisions des étages S, T et X du cache calculées un cycle plus tôt dans des bascules, deux places de sortie dans l'arbitre (« IP prête » n'entre plus dans le choix), arêtes des triangles, fin de BLIT et codeur TMDS raccourcis. Fonction identique, 0 à 0,1 % de cycles en plus sur 9 opérations élémentaires. La profondeur logique, comparée avec un outil libre, baisse d'environ un quart dans le cache ; cela ne dit pas la fréquence.

Chemins les plus lents du 2e tour :
- cache : `or_`, `ordy` → `b_veut` → étage X (placements 1 et 2) ;
- code d'origine : `u_tri/fm` → `ec0` et `u_tri/a_neg` → `ucur3`, `u_moteur/rem` → `sh` (placement 3).

La correction en réserve (`68668cd`, tête de la file d'ordre enregistrée) n'est **pas retenue** : 71,9 / 77,0 / 69,0 MHz aux placements 1 / 2 / 3, avec `clk_pix` en retard au placement 2 (66,4 MHz, `dbg_rgb` → codeur TMDS). Les échecs restants y viennent surtout du code d'origine, et elle coûte 1 à 3 % de cycles.

Version de départ (`9586a74`), pour mémoire :

| `place_option` | `clk_core` | Marge | Points en retard |
|---|---|---|---|
| 1 | **70,7 MHz** | – 0,67 ns | 76 |
| 2 | 57,0 MHz | – 4,08 ns | 197 |
| 3 | 61,2 MHz | – 2,88 ns | 455 |

`clk_pix` et `bus_clk` passent partout. Aucune erreur de maintien (hold). Taille : 17 % de la logique, 72 BSRAM sur 340, 18,5 DSP sur 298.

### Synthèse du 1er tour (Verilog de `da7abdb`, 30/12/2026)

| `place_option` | `clk_core` (déduit de la marge) | Marge | Points en retard | `clk_pix` |
|---|---|---|---|---|
| 1 | 68,7 MHz | – 1,079 ns | 224 | 82,8 MHz |
| 2 | 68,4 MHz | – 1,151 ns | 21 | **70,0 MHz**, en retard (`dbg_rgb` → codeur TMDS, code d'origine) |
| 3 | **72,55 MHz** | – 0,315 ns | 5 | 82,9 MHz |

Chemins restants : étage X (`op`, `e1` → autorisations), étage T (`txl` → étiquettes → `h0`, `h1`, `sal1`), écriture de la file `vq`.

2e tour (résultat en tête de cette partie) : X attend dès que Y ou le port B est pris, sans attendre « ligne complète » ni la voie à évincer (0 à 0,9 % de cycles) ; copies du numéro d'ensemble par voie (`ts0`, `ts1`, `tsl`, avec `syn_preserve`) ; `wq` et `vq` écrites à chaque mot.

### Registres ajoutés

| Chemin | Avant | Maintenant |
|---|---|---|
| A | `tri_busy` → client n° 2 → assemblage de la ligne → file `vq` | La donnée, le masque et le 2e plan passent dans `w3_d`, `w3_m`, `w3_d2`. Files `wq` et `vq` de 8 lignes au lieu de 4, pour le mot de plus en route |
| B | `tri_busy` → `c_req` → choix du client → départ de la rafale | `busy` sort d'une bascule (descend un cycle plus tard) ; le choix du client est enregistré (`p_v`, `p_a`, ...) ; `GFX_PIX` est compté un cycle plus tard |
| C | `h_go` → étage X → autorisations | L'opération de X (`op`) sort d'une bascule ; les préchargements périmés sont jetés à l'entrée des étages. Aucun cycle de retard |
| D | Tête de la file → 16 comparaisons → compteur | Comparaison faite quand la tête change, résultat dans `mm` |
| X | Voie choisie → ligne complète ? → avancer | « Ligne complète » calculé pour les deux voies en parallèle. Même fonction |

Coût : 2,7 % de cycles en plus sur les 34 listes de triangles, dû au choix du client enregistré.

Profondeur logique mesurée avec Yosys (coût relatif, **ni ns ni fréquence**) : A et B 13,4 → 8,7 ; `GFX_PIX` 12,0 → 3,2 ; C 15,8 → 6,7 ; D 17,4 → 10,4 ; X 16,5 → 17 à 18,6 selon le découpage. **X est le chemin à surveiller en premier.**

### Fautes corrigées en même temps

Les trois premières existaient déjà dans `9586a74`.

| Faute | Correction |
|---|---|
| Lecture et écriture du même mot de BSRAM dans le même cycle (interdit, UG300) : un préchargement complétait une ligne pendant sa lecture. Invisible en simulation | La ligne n'est plus lisible pendant son écriture. `bancs.sh` signale « ERREUR memc » si le cas revient |
| F1 : une écriture pouvait passer devant le 2e plan d'une écriture double plus ancienne | L'écriture attend que `vq` soit vide |
| F2 : un préchargement pendant l'effacement des étiquettes (3,4 µs après le reset) donnait des lectures fausses | Pas de préchargement avant la fin de l'effacement |
| Attente du CPU par la fenêtre : 749 cycles du bus au départ pour 767 permis (`tb_g2d54`), 820 avec le choix du client enregistré | Écritures de la fenêtre groupées par 4 : 225 cycles |

Après chaque changement : tous les bancs, l'essai de chevauchement, `sim/attaque/`, puis `synthese.sh` 1, 2 et 3 sur le Mac.
