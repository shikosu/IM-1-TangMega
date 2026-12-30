# GPU de portage (Tang Mega 138K)

Version de `coeurs/gfx/` faite pour travailler devant la DDR3, avec un cache. Registres, commandes, format des images et logiciels : inchangés. `coeurs/` reste la référence et n'est pas modifié.

| Fichier | Rôle | Différence avec `coeurs/gfx/` |
|---|---|---|
| `tri_gfx.v` | Triangles | Écriture couleur + Z en même temps ; annonce au cache de la zone à charger |
| `moteur_gfx.v` | Commandes 2D | CLEAR et FILL en écriture constante ; annonce du rectangle d'un BLIT |
| `gfx_ref.v` | Carte graphique | Câblage des nouveaux ports, rien d'autre |
| `memc_gfx.v` | Cache commun de 16 Kio | Nouveau |
| `ecr_diff.v` | File d'écritures différées | Nouveau |
| `geo_gfx.v`, `video_gfx.v`, `tmds_gfx.v` | – | Pris tels quels dans `coeurs/gfx/` |

Principe et gains : `rapports/6_trafic.md`.

## Simulation : `sim/`

```
bash mega/gfx/sim/bancs.sh -j 8                    # les 35 bancs officiels, inchangés
bash mega/gfx/sim/bancs.sh -j 4 tb_gtri_z tb_ggeo  # quelques-uns
```

Besoin : Icarus Verilog 12 ou plus, Python 3 avec numpy. Les bancs 720p et 54 MHz prennent 10 à 25 minutes chacun.

`ddr_modele.v` est un modèle simplifié de la DDR3, réglé par défaut sur les mesures faites sur la carte. Ce n'est pas le modèle de l'IP Gowin.

Résultat du 30/12/2026 : **34 bancs sur 35 OK**. Échec : `tb_g2dfifo`, connu, voir `REPRISE.md` § 6.

Essai ajouté : plans couleur et Z qui se chevauchent (`prototypes/6_trafic/py/chevauche.py`). 46 comparaisons avec la SDRAM d'origine, 0 différence. Il a révélé que `lru`, dans le cache, n'avait pas de valeur de départ : la simulation se bloquait. Corrigé.

Le passage complet (34 sur 35) date d'avant cette correction, qui ne change que la valeur de départ de `lru`. Après elle, 30 bancs ont été rejoués, 29 OK, avec le même échec. Restent à rejouer sans charge du CPU : `tb_gtransp720`, `tb_g2d54`, `tb_gtri54`, `tb_gimg480`, `tb_gimg720`.

### Écran 720p pendant que le CPU charge la mémoire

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

**74,25 MHz ne sont pas encore tenus** (30/12/2026) :

| `place_option` | `clk_core` | Marge | Points en retard |
|---|---|---|---|
| 1 | **70,7 MHz** | – 0,67 ns | 76 |
| 2 | 57,0 MHz | – 4,08 ns | 197 |
| 3 | 61,2 MHz | – 2,88 ns | 455 |

`clk_pix` et `bus_clk` passent partout. Aucune erreur de maintien (hold). Taille : 17 % de la logique, 72 BSRAM sur 340, 18,5 DSP sur 298.

Chemins en cause, avec une piste pour chacun (rien n'est encore écrit) :

| # | Chemin | Piste |
|---|---|---|
| A | `tri_busy` (calculé dans `tri_gfx.v`, états `fs` et `n_att`) → choix du client n° 2 dans `gfx_ref.v` → assemblage de la ligne dans le cache → écriture de la file `vq` | Un registre sur `c_wdata`, `c_wmask` et `d2_d` à l'entrée du cache. `pret_w` et la place dans les files doivent compter ce cycle de plus |
| B | `tri_busy` → `c_req` → choix du client → `rdo`, `w1a`, `fa` ; et `tri_busy` → compteur `pix_hi` du moteur | Sortir `tri_busy` d'un registre, ou enregistrer le choix du client. À vérifier au début et à la fin de chaque triangle |
| C | `h_go` des moteurs → étage X du cache → autorisations de bascules | Un registre sur tout le groupe `h_*`, `h_pas` compris : un cycle de retard sur le préchargement, sans effet sur l'image |
| D | `ecr_diff.v` : tête de la file d'entrée → 16 comparaisons d'adresse → compteur `n` | Faire la comparaison un cycle plus tôt, sur l'adresse qui entre, et garder le résultat dans un registre |

Après chaque changement : tous les bancs, l'essai de chevauchement, puis `synthese.sh` 1, 2 et 3 sur le Mac.
