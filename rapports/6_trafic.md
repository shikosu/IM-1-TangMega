# Trafic mémoire du GPU et hiérarchie mémoire devant la DDR3

Dossier : `prototypes/6_trafic/`. GPU étudié : version 2 + LINE_V, copie de `~/Documents/IM-1-irchystem/build/v2_lignev/lignev/gfx/` (lecture seule).
Niveaux de preuve : **VÉRIFIÉ** (simulation Verilog, synthèse, mesure sur carte ou fichier:ligne), **DÉDUIT**, **NON VÉRIFIÉ**. « Cycle » sans précision = 1 cycle du GPU à 74,25 MHz.
Tous les rapports « × 0,53 » sont des **temps** (nouveau / ancien) : × 0,53 = 1,9 fois plus rapide.

## 1. Réponse courte

1. **Remplacer la SDRAM par la DDR3 sans rien d'autre ne suffit pas** : l'adaptateur sans cache de l'agent mémoire va de × 0,99 à × 1,17 (plus lent dans 3 bancs sur 4). Un cache **seul**, moteurs inchangés, gagne sur le bureau et la 3D réelle, mais **perd** sur les petits triangles avec Z (× 1,24 à × 1,36) et sur les petits BLIT (× 1,23).
2. Il faut quatre choses ensemble : un **cache commun de 16 Kio** (point unique de cohérence), l'**écriture constante** (CLEAR, FILL), l'**écriture double** couleur + Z, et le **préchargement annoncé** par le triangle et par le BLIT.
3. Le prototype Verilog qui les réunit donne, balayage 720p actif : **bureau × 0,53, terminal et glissement × 0,47 à 0,49, modeleur × 0,46 à 0,49, 3D avec Z × 0,51, démos 3D × 0,30 à 0,48**. Images identiques au bit près, aucune ligne vidéo en retard.
4. **Il est presque insensible à la latence** (bureau × 0,53 et 3D Z × 0,51 à 0,52 pour L = 15 et L = 60). La latence mesurée sur la carte (27 à 32 cycles de 10 ns) est au milieu de cette plage.
5. Aucun cas mesuré n'est plus lent que la SDRAM **quand l'écran 720p est actif**.
6. Le cache seul tient **77,98 MHz** en synthèse pour 74,25 demandés (VÉRIFIÉ) ; la fréquence du GPU complet reste NON VÉRIFIÉE.
7. **Pas fini** : un banc officiel échoue (tb_g2dfifo, § 4 ; l'un des deux défauts est réel : écritures qui continuent après un reset) et l'essai de l'écran 720p sous forte charge du CPU n'est pas terminé (§ 6).

## 2. Réglage de cache recommandé

```
 écran (2 lecteurs) ─ client 0 ┐
 fenêtre du CPU ───── client 1 ┤   im1gfx_memc          im1gfx_ecrd        afifo          mem_arb        IP Gowin
 moteur 2D / triangle client 2 ┼─► cache 16 Kio    ─►  file d'écriture ─► (agent    ─►  3 paquets  ─►  256 bits
 auto-test ────────── client 3 ┘   + écriture const.    différée           mémoire)     GPU / CPU       100 MHz
        ▲ écriture double, préchargement               74,25 MHz │ 100 MHz
```

**Blocs** (tous dans l'horloge du GPU, 74,25 MHz) :
- `im1gfx_memc` : 2 voies × 256 ensembles × 32 octets = 16 Kio. Écriture différée, **jamais de lecture sur un défaut d'écriture** (un bit par demi-mot dit ce qui est écrit). Pipeline de 3 étages, une opération par cycle. Lectures dans l'ordre, jusqu'à 60 paquets en vol. L'écran a sa propre file (32 paquets) et n'occupe pas le cache.
- `im1gfx_ecrd` : 16 lignes d'écriture en attente avec comparaison d'adresse ; les lectures doublent, les écritures sortent en groupe. C'est la réponse au point faible mesuré (écriture dispersée : 10,4 cycles par paquet).
- Interface vers la mémoire : commande `{écriture, adresse de paquet 18 bits, 256 bits, 16 masques de demi-mot}` avec validation et attente ; retour 256 bits dans l'ordre. C'est le contenu des FIFO `afifo` de `gpu_port` ; ses masques sont par octet (32 bits) : répéter chaque bit deux fois.

**Fichiers** :

| Fichier | Changement |
|---|---|
| `sdram_gfx.v`, module `im1gfx_sdram` | Remplacé par `memc_gfx.v` + `ecr_diff.v` ; `im1gfx_sdtest` gardé |
| `moteur_gfx.v` | ≈ 40 lignes de différence : écriture constante, GFX_PIX compté à l'acquittement, annonce du BLIT |
| `tri_gfx.v` | ≈ 50 lignes : écriture double couleur + Z, annonce de la boîte ou des travées |
| `gfx_ref.v` | ≈ 30 lignes de câblage, `c_rdata0` séparé pour l'écran |
| `geo_gfx.v`, `video_gfx.v`, `tmds_gfx.v` | **Intacts** |
| Logiciel, registres, format des images | **Intacts** |

**Gain attendu par opération** : colonne de droite du tableau du § 3. CLEAR × 0,09, FILL × 0,13 à 0,67 selon la forme, BLIT × 0,57 à 0,70, triangles Z × 0,46 à 0,60, triangles sans Z, traits et texte × 0,60 à 0,67 (ces derniers viennent du seul écran devenu gratuit : le moteur produit déjà moins vite que la mémoire).

**Étapes, chacune testable seule** :

| Étape | Contenu | Réussite | Gain à ce stade |
|---|---|---|---|
| 1 | Cache + file d'écriture, moteurs inchangés, `c_rdata0` séparé | tb_g2d, tb_ggeo, tb_gtri_z, tb_gimg, tb_gimg720, tb_gdbuf | Bureau, modeleur ; perte sur petits triangles Z |
| 2 | Écriture constante (`moteur_gfx.v`) | tb_g2d, tb_g2dswap, tb_g2dfifo (voir § 4) | Démos ÷ 2 |
| 3 | Écriture double (`tri_gfx.v`) | tb_gtri_z, tb_gtransp_ale, tb_gv2_ale | Triangles Z |
| 4 | Préchargement (`tri_gfx.v`, `moteur_gfx.v`) | Tous les bancs + empreinte mémoire des scènes | Latence cachée |
| 5 | Avec `mem_arb`, CPU chargé, IP simulée | tb_gimg720 sous charge du CPU | – |
| 6 | Synthèse du GPU **complet**, puis carte | 74,25 MHz tenus ; demi-heure sans ligne en retard (GFX_STAT[11]) | – |

Les étapes 1 à 4 sont écrites et simulées **ensemble** dans `proto/` (sauf tb_g2dfifo, § 4). Restent 5 et 6.

## 3. Référence SDRAM et gain opération par opération (L = 30)

VÉRIFIÉ en simulation du vrai Verilog (`tb/h.v`, contrôleur `sdram_gfx.v` à 74,25 MHz). « Calcul seul » : mémoire idéale, sans écran. Cycles **par opération**, moyenne sur le nombre d'objets de chaque essai. Prototype à L = 30, réglages prudents (§ 4).

| Opération | Calcul seul | SDRAM sans écran | **SDRAM + écran 720p** | Prototype + écran | Temps proto / SDRAM |
|---|---|---|---|---|---|
| CLEAR 1280x720 | 460836 | 499717 | **829119** | 72536 | × 0,09 |
| CLEAR couleur+Z 640x480 | 307242 | 333158 | **551877** | 48350 | × 0,09 |
| FILL 640x480 | 156040 | 169018 | **278378** | 34876 | × 0,13 |
| FILL 100x100 | 5598 | 5726 | **9379** | 1890 | × 0,20 |
| FILL 20x20 | 347,8 | 352,8 | **568,9** | 315,3 | × 0,55 |
| FILL 1x100 (trait vertical) | 638,0 | 641,4 | **1015** | 681,1 | × 0,67 |
| BLIT 640x480 aligne | 315426 | 341534 | **565193** | 331802 | × 0,59 |
| BLIT 640x480 decale | 315906 | 342044 | **565697** | – | – |
| BLIT 200x150 | 32708 | 35521 | **58567** | 35292 | × 0,60 |
| BLIT 16x16 | 600,5 | 699,3 | **1137** | 791,8 | × 0,70 |
| BLIT cle 12x17 (pointeur) | 565,5 | 670,2 | **1087** | 674,7 | × 0,62 |
| BLIT defilement 640x464 (meme surface) | 304914 | 327711 | **542165** | 309244 | × 0,57 |
| BLIT transparent 200x150 | 48639 | 53387 | **88195** | 56470 | × 0,64 |
| LINE oblique 300x40 | 1836 | 1847 | **2997** | 1865 | × 0,62 |
| LINE 45 degres 200 px | 1236 | 1243 | **1981** | 1256 | × 0,63 |
| LINE verticale 200 px | 1236 | 1243 | **1981** | 1330 | × 0,67 |
| LINE horizontale 300 px | 195,0 | 207,7 | **305,1** | 46,0 | × 0,15 |
| LINE courte (|dx|,|dy| <= 20) | 120,1 | 120,5 | **190,5** | 122,2 | × 0,64 |
| LINE_V (2 traits ~30 et ~20 px) | 421,0 | 422,9 | **687,8** | 426,9 | × 0,62 |
| GLYPH opaque (80 car. par SET_TEXT) | 173,2 | 173,3 | **280,2** | 174,0 | × 0,62 |
| GLYPH transparent | 173,2 | 173,3 | **280,2** | 173,4 | × 0,62 |
| triangle plat 10 px | 95,8 | 95,9 | **147,5** | 95,8 | × 0,65 |
| triangle gour 10 px | 113,8 | 113,8 | **176,9** | 113,8 | × 0,64 |
| triangle zgour 10 px | 136,7 | 153,8 | **243,3** | 143,8 | × 0,59 |
| triangle ztex 10 px | 133,9 | 150,5 | **237,9** | 140,3 | × 0,59 |
| triangle ztexm 10 px | 147,2 | 169,1 | **270,1** | 173,5 | × 0,64 |
| triangle gourm 10 px | 123,9 | 135,2 | **210,3** | 138,9 | × 0,66 |
| triangle plat 100 px | 288,0 | 288,5 | **461,9** | 288,8 | × 0,63 |
| triangle gour 100 px | 306,0 | 306,6 | **492,0** | 306,3 | × 0,62 |
| triangle zgour 100 px | 401,1 | 513,7 | **832,9** | 429,5 | × 0,52 |
| triangle ztex 100 px | 399,4 | 512,3 | **830,3** | 428,8 | × 0,52 |
| triangle ztexm 100 px | 472,0 | 641,5 | **1054** | 636,9 | × 0,60 |
| triangle gourm 100 px | 348,2 | 389,8 | **631,8** | 414,5 | × 0,66 |
| triangle plat 1000 px | 1480 | 1483 | **2385** | 1483 | × 0,62 |
| triangle gour 1000 px | 1498 | 1502 | **2410** | 1501 | × 0,62 |
| triangle zgour 1000 px | 2273 | 2758 | **4530** | 2116 | × 0,47 |
| triangle ztex 1000 px | 2265 | 2740 | **4500** | 2107 | × 0,47 |
| triangle ztexm 1000 px | 2872 | 3585 | **5909** | 3174 | × 0,54 |
| triangle gourm 1000 px | 1775 | 1935 | **3154** | 2070 | × 0,66 |
| triangle plat 30000 px | 36405 | 36453 | **54254** | – | – |
| triangle gour 30000 px | 36423 | 36472 | **54254** | – | – |
| triangle zgour 30000 px | 56018 | 61656 | **101416** | 46754 | × 0,46 |
| triangle ztex 30000 px | 56351 | 61931 | **101785** | – | – |
| triangle ztexm 30000 px | 73819 | 81688 | **134714** | – | – |
| triangle gourm 30000 px | 39228 | 41969 | **68442** | – | – |
| maillage 2 400 triangles voisins Z+Gouraud | 372,4 | 472,6 | **764,9** | 378,0 | × 0,49 |
| maillage 2 400 triangles voisins Z+texture | 370,4 | 470,6 | **760,7** | 376,3 | × 0,49 |
| maillage 3 000 triangles de 18 px Z+Gouraud | 184,2 | 217,0 | **354,0** | 184,4 | × 0,52 |
| LOAD_TEX 64x64 | 2062 | 2235 | **3225** | 2077 | × 0,64 |

Partage du temps dans la référence. Méthode : mémoire idéale ; puis SDRAM sans écran moins idéale ; puis SDRAM avec écran moins SDRAM sans écran.

| Scène | Cycles (SDRAM + écran) | Calcul + port 32 bits | Latence mémoire | Balayage écran |
|---|---|---|---|---|
| Bureau, 5 fenêtres | 2 841 115 (38,3 ms) | 60 % | 4 % | 36 % |
| Terminal | 5 003 535 | 60 % | 4 % | 36 % |
| Modeleur (pièce) | 2 113 684 | 58 % | 4 % | 38 % |
| 3D avec Z (`voir_perso`) | 3 537 101 (47,6 ms) | 58 % | 8 % | 34 % |
| Maillage Z + Gouraud | 1 835 655 | 49 % | 13 % | 38 % |
| Démo v2 | 602 547 (8,1 ms) | 84 % | 7 % | 9 % |

À retenir : **plus d'un tiers du temps est pris par l'écran**, que la DDR3 rend presque gratuit (il occupe ≈ 640 mots sur 1 650 cycles en SDRAM, ≈ 80 paquets de 32 o sur ≈ 2 220 cycles de 10 ns en DDR3 ; DÉDUIT). Le reste du gain vient de la largeur : 32 octets par paquet au lieu de 4 par cycle pour les surfaces unies, et 64 bits par cycle pour couleur + Z.

## 4. Résultats par scène et bancs officiels

VÉRIFIÉ en simulation : vrais moteurs (modifiés comme décrit au § 2), vrai balayage 720p, modèle DDR3 `proto/ddr_modele.v` à 100 MHz avec deux FIFO asynchrones. Réglage **prudent** (défaut) : donnée 31 cycles après une commande sur ligne ouverte, 42 sur ligne à ouvrir, chaque ligne changée occupe 12 cycles. La carte fait mieux (27 et 32 cycles ; 7 et 10). Réglage **mesuré** : `+latl=26 +lign=7 +lige=10 +tref=28`.

| Scène (temps / SDRAM avec écran) | L = 15 | **L = 30** | L = 60 | **Mesuré** |
|---|---|---|---|---|
| Bureau, 5 fenêtres | 0,53 | **0,53** | 0,53 | 0,53 |
| Vague + Lune | – | **0,53** | – | – |
| Terminal | – | **0,49** (a) | – | – |
| Glissement d'une fenêtre | – | **0,47** | – | – |
| Modeleur, pièce / sphère | – | **0,46 / 0,49** | – | 0,46 / – |
| 3D avec Z (`voir_perso`) | 0,51 | **0,51** | 0,52 | 0,51 |
| Démo v2 / texture / cube | 0,47 / – / – | **0,48 / 0,30 / 0,33** | 0,50 / – / – | 0,47 / 0,29 / 0,32 |
| Maillage Z + Gouraud | – | **0,49** | – | 0,49 |
| Triangles Z 10 px | 0,58 | **0,59** | 0,63 | 0,57 |
| Triangles Z 100 px | 0,51 | **0,52** | 0,52 | 0,50 |
| Triangles Z + texture + mélange 100 px | – | **0,60** | – | 0,53 |
| BLIT 16 × 16 | 0,68 | **0,70** | 0,73 | 0,68 |
| BLIT transparent 200 × 150 | – | **0,64** | – | 0,63 |

(a) mesuré avec la première version du cache (étiquettes lues en 1 cycle) ; sur les scènes communes les deux versions diffèrent de moins de 2 %. À L = 120 (hors plage réelle) : triangles Z 10 px 0,79, 100 px 0,56, BLIT 16 × 16 0,80.

**Marge d'erreur.** Entre réglage prudent et réglage mesuré, l'écart est de 0 à 12 % (le plus grand : triangles mélangés, 0,60 → 0,53). Je retiens ± 0,03 sur les scènes et ± 0,07 sur les petites opérations (DÉDUIT). Cette marge ne couvre pas une baisse de fréquence (§ 8) ni une forte charge du CPU.

**Comparaison des trois niveaux d'effort** (L = 30, écran actif, VÉRIFIÉ en Verilog) :

| | Cache seul, moteurs inchangés | Prototype complet |
|---|---|---|
| 3D avec Z | 0,77 | 0,51 |
| Modeleur | 0,61 | 0,46 |
| Démo v2 | 0,97 | 0,48 |
| Maillage Z | 0,98 | 0,49 |
| Triangles Z 10 / 100 px | **1,26 / 1,36** | 0,59 / 0,52 |
| Triangles mélangés 100 px | **1,24** | 0,60 |
| BLIT 16 × 16 | **1,23** | 0,70 |
| BLIT 200 × 150 | 0,69 | 0,60 |

**Bancs officiels, inchangés** (cycles où le moteur est occupé ; ces bancs ont peu ou pas d'écran actif, la comparaison est donc plus dure que les scènes) :

| Banc | SDRAM | Adaptateur sans cache (agent mémoire, L = 30) | Prototype L = 30 |
|---|---|---|---|
| tb_ggeo | 267 870 | × 1,17 | 154 816 (**× 0,58**) |
| tb_gtri_z | 468 649 | × 1,10 | 207 059 (**× 0,44**) |
| tb_g2d | 751 823 | × 1,05 | 688 410 (**× 0,92**) |
| tb_glignev | 323 138 | × 0,99 | 271 188 (**× 0,84**) |
| tb_gtri | 574 106 | – | 474 929 (× 0,83) |
| tb_gtransp_ale | 582 210 | – | 432 649 (× 0,74) |

À L = 15 et L = 60 les quatre premiers changent de moins de 0,1 %. Bancs « OK » (images identiques au modèle de référence), selon la version du cache :
- **version gardée (v7)** : tb_gtri_z, tb_ggeo, tb_g2d, tb_glignev, tb_gtransp_ale, tb_gv2_ale, tb_g2dswap, tb_gdbuf ;
- version v5 (mêmes cycles que v7 sur les opérations comparées) : en plus tb_gimg, tb_glignev_rst, tb_ggeo_rst ;
- version d'avant : en plus tb_gtri, tb_gtransp_tri, tb_gtransp_blit. À repasser sur v7.

**Échec : tb_g2dfifo, deux causes distinctes (VÉRIFIÉ).**
1. À vitesse normale : 72 erreurs en F3. Cette partie pose un CLEAR 512 × 512 pour tenir le moteur occupé pendant qu'elle remplit la FIFO. Ce CLEAR est maintenant environ 7 fois plus rapide : le moteur a fini avant, et GFX_FREE est revenu à 1 024 au lieu de 927. Preuve : avec une DDR3 simulée très ralentie (+lign=700), F2 et F3 passent sans erreur. C'est une hypothèse de vitesse du banc, pas une faute du cache.
2. Avec cette DDR3 ralentie, il reste **1 vraie différence, en F4** : après un reset du bus au milieu d'un CLEAR, **58 paquets de 32 octets (464 mots) sont encore écrits**, alors que la règle R9 et le banc en veulent 0. Ce sont les écritures déjà acceptées par le cache et en attente dans les files. Les autres contrôles de F4 passent (FIFO vidée, registres, KEY). **À corriger ou à accepter : question 2.**

Bancs jamais joués avec le prototype : tb_gtex (arrêté en cours), tb_ggeo_ale, tb_glignev_ale, tb_gtri_maille, bancs 720p de triangles.

**Fenêtre du CPU** (accès martelés pendant un BLIT 200 × 150, écran actif) : écriture 77 cycles en moyenne (524 au pire) avec la SDRAM, 49 (172) avec le prototype ; lecture 81 (530) contre 60 (164). Le CPU y gagne aussi.

## 5. Ce qui reste plus lent

- **Écran 720p actif : aucun cas mesuré** avec le prototype complet.
- Comparé à une SDRAM **sans écran** (cas de laboratoire), le prototype avec écran perd encore : BLIT 16 × 16 × 1,13 ; BLIT transparent × 1,06 ; trait vertical × 1,07 ; colonne de 1 pixel × 1,06 ; Gouraud mélangé × 1,03 à 1,07.
- Avec le cache seul : petits triangles Z (× 1,26 à 1,36), triangles mélangés (× 1,24), BLIT 16 × 16 (× 1,23).
- La latence d'un accès isolé reste plus grande (27 à 32 cycles de 10 ns, contre 5 à 6 cycles de 13,5 ns en SDRAM) : tout futur client qui lirait au hasard sans s'annoncer serait plus lent.

## 6. Ce qui n'est PAS vérifié ou pas fini

1. Modèle DDR3 **simplifié** (`ddr_modele.v`), recalé sur les mesures mais pas le vrai modèle de l'IP. La latence maximale mesurée (58 à 67 cycles, sans doute le rafraîchissement) est couverte par l'essai à L = 60.
2. **Écran 720p sous forte charge du CPU : NON VÉRIFIÉ avec le cache.** Un essai avec un CPU **prioritaire sans limite** qui sature la mémoire (+cpup=12) **échoue** : écran noir. L'agent mémoire a vu des lignes vidéo en retard au même banc avec une priorité CPU absolue (commentaire de `mem_arb`) : c'est pour cela que l'arbitre est borné. L'essai avec la règle « 3 paquets GPU après chaque paquet CPU » (+cpup=1 +gpa=3, banc tb_gimg720) a été arrêté avant la fin faute de temps : **à refaire en premier**.
3. Cache **pas encore branché** sur `gpu_port`/`mem_arb` de l'agent mémoire, ni synthétisé avec le GPU entier.
4. **Reset du bus pendant un CLEAR ou un FILL : non conforme à R9** (§ 4). 58 paquets de 32 octets écrits après le reset, avec une mémoire ralentie exprès. Borne probable ≈ 64 paquets : reste de la rafale (32), file d'écriture (16), FIFO (16) (DÉDUIT).
5. « LIGNE EN RETARD » apparaît une fois dans tb_gtri_z, tb_gtri et tb_gtransp_ale : c'est identique avec la SDRAM d'origine, donc ce n'est pas dû au cache. Elle apparaît aussi une fois dans tb_gv2_ale, tb_gtransp_tri et tb_gtransp_blit, que je n'ai **pas** comparés à l'origine (NON VÉRIFIÉ).
   *Relecture du coordinateur, même détecteur branché sur la SDRAM d'origine :* le message apparaît aussi avec la SDRAM dans tb_gtri_z, tb_gv2_ale, tb_gtransp_ale, tb_gtransp_tri et tb_gtransp_blit (VÉRIFIÉ). Le détecteur ne note que la première ligne en retard : leur nombre n'est pas comparé. tb_gtri n'a pas été refait.

## 7. Fichiers à garder et comment les relancer

**Un seul dossier à recopier : `prototypes/6_trafic/`** (sources seulement, ≈ 350 Ko, sans le sous-dossier `w/`), à placer en `prototypes/6_trafic/` du dépôt, avec ce rapport. Les scripts y sont sans chemin en dur et prennent le GPU et les bancs dans `coeurs/`. Essai fait depuis ce dossier contre le dépôt : mêmes cycles et mêmes empreintes que mes résultats sur 2 opérations (prototype et SDRAM) et sur tb_ggeo (VÉRIFIÉ).

| Fichier | Rôle |
|---|---|
| `proto/memc_gfx.v` | **Le cache** (`im1gfx_memc`), synthétisable, version v7 |
| `proto/ecr_diff.v` | **La file d'écriture différée** (`im1gfx_ecrd`), synthétisable |
| `proto/tri_gfx.v`, `proto/moteur_gfx.v` | Moteurs modifiés. Partis de la version v2 + LINE_V ; `coeurs/gfx/tri_gfx.v` n'en diffère que par 3 lignes de commentaire, `moteur_gfx.v` est identique |
| `proto/banc/gfx_ref.v` | Carte graphique câblée sur les nouveaux ports |
| `proto/ddr_modele.v` | Modèle DDR3 + FIFO, **simulation seulement** |
| `proto/h.v`, `proto/banc/memc_banc.v` | Bancs : scènes ; enveloppe `im1gfx_sdram` pour les bancs officiels |
| `tb/*.v` | Banc de référence (SDRAM ou mémoire idéale) |
| `env.sh`, `run.sh`, `lot.sh`, `bancs.sh`, `syn/syn.sh`, `syn/haut.v` | Lancement et synthèse |
| `py/micro.py` | Fabrique les 49 opérations élémentaires |
| `py/cap.py`, `py/coupe.py` | Capture des scènes de l'OS dans l'émulateur ; **contiennent encore des chemins vers l'ancien poste** |
| `py/res.py`, `scenes.py`, `tab_ref.py` | Tableaux ; `py/trace.py`, `balaye.py`, `lignes.py` + `sim_cs.c` : simulateur de caches |
| `py/bal_mesure.txt`, `py/bal_32.txt` | Deux tableaux de résultats du simulateur, cités au § 11 |

Relancer (depuis `prototypes/6_trafic/`, `iverilog` et `python3` + numpy) :

```
python3 py/micro.py                                              # fabrique w/micro/
./lot.sh SDRAM sd1 "$(ls -d w/micro/tri_z*)" +scan=1             # reference
./lot.sh PROTO um  "$(ls -d w/micro/tri_z*)" +scan=1 +latl=26 +lign=7 +lige=10 +tref=28   # prototype, valeurs mesurees
python3 py/scenes.py sd1 um                                      # cycles, rapport, controle d'image
VERIF=<dossier build rempli> ./bancs.sh proto "+latl=30" tb_gtri_z tb_ggeo   # bancs officiels
syn/syn.sh essai                                                 # synthese du cache seul (Mac avec Gowin)
```

- **Piège VÉRIFIÉ** : les bancs officiels impriment « OK » même si leurs fichiers `build/verif/*.hex` manquent (tb_ggeo : « OK » en 516 cycles). Ces fichiers viennent de `coeurs/gfx/verif/gen_*.py`, lancés par `coeurs/gfx/run_gfx_tests.sh`. `bancs.sh` affiche INVALIDE dans ce cas. Aucun de mes résultats n'est touché (journaux relus).
- **Perdu si le dossier temporaire disparaît** : les 10 scènes de l'OS (`w/sc/`, `w/scenes/`). Ce sont des entrées, pas des résultats ; elles se refabriquent avec `py/cap.py` après correction des chemins. Les opérations élémentaires et les bancs suffisent pour continuer.
- À ne **pas** reprendre : `proto_ancien_1cycle/`, `proto_v1/`, `proto_t/`, `proto_u/` (versions dépassées). Dans le dossier d'origine, `proto/` est maintenant identique à `a_garder/proto/`.

## 8. Coût et fréquence (synthèse Gowin, cache + file d'écriture seuls, GW5AST-138 C)

| Version | Fréquence | Remarque |
|---|---|---|
| v1 | 36,6 MHz | étiquettes lues et comparées en un seul cycle |
| v4 | 74,3 MHz | 3 étages, mais lecture et écriture simultanées de la même BSRAM (interdit) |
| v5 | 65,5 MHz | corrigé ; étiquettes parties en BSRAM, 2 ns de sortie |
| v6 | 69,6 MHz | étiquettes forcées en RAM distribuée, comparaison à l'étage T |
| **v7 (gardée)** | **77,98 MHz**, marge + 0,645 ns, 0 violation | « ligne sale » précalculée ; mêmes cycles et mêmes images que v5 (VÉRIFIÉ) |

v7, enveloppe d'essai comprise : 5 086 LUT + 931 ALU, 721 blocs SSRAM, 3 781 bascules, **32 BSRAM sur 340**. L'adaptateur `gpu_port` de l'agent mémoire est remplacé par ce bloc ; restent `mem_arb`, les FIFO et l'IP (32 BSRAM).


- BSRAM : 16 blocs portent les données (512 × 32 bits coûte 2 blocs en double port simple : `2_primitives/rapport.md` § 1.2). Le reste vient des files. **Passer à 32 Kio coûterait le même nombre de blocs de données** (DÉDUIT) pour un gain nul en pratique : 3D Z 0,51 → 0,51 (VÉRIFIÉ, `w/res/v30`).
- Le premier jet, qui lisait et comparait les étiquettes en un cycle, ne montait qu'à 36,6 MHz : à ne pas refaire.
- UG300 interdit de lire et d'écrire la même adresse de BSRAM dans le même cycle : l'écriture est retardée d'un cycle (corrigé, bancs repassés).
- **NON VÉRIFIÉ** : fréquence du GPU complet avec ce cache.

## 9. Contraintes à respecter (avec leur source)

Chemins dans `lignev/gfx/`.

| Contrainte | Source | Traitement dans le prototype |
|---|---|---|
| Réponses dans l'ordre pour un client ; donnée d'écriture exactement 1 cycle après `c_wreq` ; rafale dans la page | `sdram_gfx.v` l.51-72 | Protocole gardé ; la limite de page disparaît |
| Règle R : une écriture est postée quand il reste ≤ 3 mots à lire, et ne doit pas doubler ces lectures | `tri_gfx.v` l.895-897 | Une écriture attend que toutes les lectures d'avant soient rendues |
| BLIT d'une surface sur elle-même : ordre des lignes et des segments | `moteur_gfx.v` l.63-66, l.626-627 | Le préchargement ne fait que remplir le cache ; une écriture plus récente gagne toujours (bits D) |
| Fenêtre du CPU : une seule demande à la fois, demi-mots masqués | `gfx_ref.v` l.995-1022 | Passe par le même cache : elle voit tout de suite le dessin, et inversement |
| L'OS lit et écrit l'image **visible** | `os/gpu.c` l.269-300 | Idem |
| Le balayage doit voir ce qui vient d'être dessiné | `gfx_ref.v` l.924-944 | Il consulte les étiquettes ; une ligne modifiée est recopiée en mémoire juste avant sa lecture |
| SWAP, WAIT_VBL ; GFX_STAT[1] ; GFX_STAT[3] | `moteur_gfx.v` l.67-69, l.236, l.489-494 ; `gfx_ref.v` l.678-692, l.801-808 ; `gpu.c` l.41, l.394-421 | **Aucun vidage nécessaire** : tous les clients passent par le même cache |
| CALL lit la liste en mémoire quand le moteur est au repos | `moteur_gfx.v` l.392-402 | Idem ; la liste écrite par la fenêtre est lue juste |
| Reset du bus pendant un dessin : le reste de la rafale n'écrit rien (R9) | `moteur_gfx.v` l.70 | Vrai pour les écritures normales ; pour une écriture constante, **ce qui est déjà accepté se termine** : 464 mots vus au banc tb_g2dfifo F4 (VÉRIFIÉ), à l'intérieur du rectangle demandé (DÉDUIT) |
| Écran exact même si le CPU martèle la mémoire | `3_memoire/rapport.md`, arbitre `mem_arb` | Le cache est en amont de l'arbitre et n'y change rien |

**Quand faut-il vider le cache ?** Jamais pendant le fonctionnement normal. Seulement si un autre maître lisait la mémoire du GPU en passant à côté (par exemple le CPU directement par `cpu_port`). Aujourd'hui personne ne le fait ; à interdire, ou à prévoir avec une commande de vidage.

## 10. Traces des quatre clients

Un relevé par rafale (instant, client, adresse, longueur, sens, masque, commande d'origine) : `w/sc/*/trace.txt`, analyse `py/trace.py`. VÉRIFIÉ sur ces scènes.

| Scène | Moteur : rafales / mots de 32 bits | Répartition des mots |
|---|---|---|
| Bureau | 58 677 / 1 247 750 | BLIT 72 % (moitié lecture, moitié écriture), CLEAR 22 %, FILL 3 %, LINE 3 % |
| Terminal, glissement | – | BLIT 64 %, FILL 21 à 23 %, CLEAR 12 % |
| Modeleur | – | BLIT 56 à 61 %, CLEAR 28 à 30 %, triangles 4 à 12 % |
| 3D avec Z | 135 129 / 884 015 | CLEAR couleur + Z 35 %, BLIT 35 %, triangles 27 % (Z lu, couleur, Z écrit : 8,9 % chacun), CALL 1,6 % |

- **Écran** (client 0) : 640 mots toutes les 1 650 périodes en 720p 16 bits, parfaitement prévisible, 2 lignes d'avance (`video_gfx.v` l.606-640).
- **Fenêtre du CPU** (client 1) : dans les scènes de l'OS, des écritures isolées seulement, 0 lecture. Le programme de dessin (`mo_dessine`, `gpu.c` l.269-300) lit et écrit l'image **visible** : ce cas doit rester cohérent.
- **Moteur** (client 2) : c'est lui qui décide de la vitesse. Rafale médiane de **2 mots** en 3D réelle, 3 pour le maillage, 4 pour des triangles de 100 pixels, 19 à 32 dans les démos.
- **Auto-test** (client 3) : au démarrage seulement.
- **Débit utile** : en 3D réelle 35 % des demi-mots écrits par rafale sont utiles (le reste est masqué) ; LINE 55 %, GLYPH 13 %. Sans regroupement, un paquet DDR3 de 32 octets porterait donc souvent 2 à 8 octets.
- **Textures** : déjà en BSRAM (8 192 texels). Seul LOAD_TEX lit la mémoire : **un cache de textures ne servirait à rien** aujourd'hui.

## 11. Simulation de caches sur ces traces

Simulateur `sim_cs.c` (ordre strict, lignes ouvertes par banque, rafraîchissement, écran injecté). C'est une **estimation** : sur le bureau il donne 0,555 avec préchargement simple, le prototype Verilog mesure 0,53. Moteurs inchangés sauf mention.

### 11.1 Avec les valeurs mesurées sur la carte (temps / SDRAM ; taux de présence ; écriture constante comprise)

Réglages tirés de `mega/test_ddr3/mesures/2026-12-30_400MHz.txt` : L = 26 cycles de 10 ns, ligne changée 7 en lecture et 10 en écriture, rafraîchissement 28 toutes les 780. Avec ces réglages, le calcul redonne le débit suivi mesuré à 1 % près : 2 925 Mo/s en lecture (mesuré 2 929), 2 861 en écriture (mesuré 2 852) (DÉDUIT).

```
temps / SDRAM (taux de succes)                 demos 3D         bureau       modeleur    voir (3D Z)     maillage Z   tri Z isoles     BLIT 16x16
sans cache, ecritures groupees             0.536 ( 0 %)   0.596 ( 0 %)   0.541 ( 0 %)   0.962 ( 0 %)   1.287 ( 0 %)   1.109 ( 0 %)   1.061 ( 0 %)
16 Kio, lignes de 32 o                     0.563 (36 %)   0.615 (13 %)   0.559 (10 %)   0.714 (53 %)   0.970 (70 %)   1.241 (34 %)   1.138 ( 0 %)
16 Kio, lignes de 64 o                     0.546 (38 %)   0.592 (28 %)   0.544 (17 %)   0.700 (63 %)   0.858 (77 %)   1.231 (34 %)   0.862 (20 %)
16 Kio, lignes de 128 o                    0.545 (39 %)   0.586 (45 %)   0.547 (26 %)   0.699 (69 %)   0.800 (81 %)   1.238 (34 %)   0.728 (32 %)
16 Kio, lignes de 256 o                    0.550 (40 %)   0.576 (58 %)   0.558 (33 %)   0.709 (73 %)   0.737 (86 %)   1.251 (34 %)   0.684 (38 %)
16 Kio, lignes de 32 o, rangee suiv.       0.465 (60 %)   0.532 (41 %)   0.476 (46 %)   0.603 (75 %)   0.696 (83 %)   0.805 (59 %)   0.695 (30 %)
16 Kio, lignes de 64 o, rangee suiv.       0.443 (62 %)   0.510 (51 %)   0.463 (47 %)   0.595 (80 %)   0.655 (86 %)   0.782 (59 %)   0.638 (37 %)
16 Kio, lignes de 128 o, rangee suiv.      0.438 (64 %)   0.503 (62 %)   0.462 (49 %)   0.595 (84 %)   0.634 (89 %)   0.780 (59 %)   0.610 (42 %)
16 Kio, lignes de 256 o, rangee suiv.      0.433 (66 %)   0.496 (71 %)   0.462 (49 %)   0.599 (85 %)   0.615 (92 %)   0.784 (59 %)   0.602 (45 %)
32 Kio, lignes de 32 o                     0.573 (37 %)   0.609 (15 %)   0.553 (12 %)   0.655 (59 %)   0.939 (73 %)   1.257 (34 %)   1.141 ( 1 %)
32 Kio, lignes de 64 o                     0.549 (39 %)   0.589 (30 %)   0.542 (19 %)   0.640 (71 %)   0.842 (78 %)   1.241 (34 %)   0.869 (21 %)
32 Kio, lignes de 128 o                    0.546 (41 %)   0.581 (48 %)   0.545 (29 %)   0.643 (78 %)   0.801 (82 %)   1.244 (34 %)   0.729 (33 %)
32 Kio, lignes de 256 o                    0.549 (42 %)   0.570 (63 %)   0.549 (40 %)   0.647 (82 %)   0.738 (86 %)   1.257 (34 %)   0.669 (40 %)
32 Kio, lignes de 32 o, rangee suiv.       0.479 (60 %)   0.529 (42 %)   0.473 (48 %)   0.580 (78 %)   0.680 (85 %)   0.815 (59 %)   0.696 (31 %)
32 Kio, lignes de 64 o, rangee suiv.       0.446 (62 %)   0.511 (53 %)   0.464 (49 %)   0.573 (84 %)   0.649 (88 %)   0.790 (60 %)   0.639 (38 %)
32 Kio, lignes de 128 o, rangee suiv.      0.441 (64 %)   0.504 (65 %)   0.463 (52 %)   0.574 (88 %)   0.637 (89 %)   0.786 (60 %)   0.610 (43 %)
32 Kio, lignes de 256 o, rangee suiv.      0.434 (66 %)   0.496 (75 %)   0.462 (55 %)   0.576 (90 %)   0.617 (92 %)   0.790 (60 %)   0.599 (46 %)
16 Kio 4 voies, 128 o                      0.544 (39 %)   0.578 (44 %)   0.545 (25 %)   0.702 (69 %)   0.800 (81 %)   1.229 (34 %)   0.722 (33 %)
16 Kio 4 voies, 128 o, rangee suiv.        0.438 (64 %)   0.502 (62 %)   0.462 (48 %)   0.596 (83 %)   0.634 (89 %)   0.774 (59 %)   0.607 (42 %)
16 Kio 32 o, prechargement parfait         0.417 (36 %)   0.497 (13 %)   0.466 (10 %)   0.546 (53 %)   0.558 (70 %)   0.575 (34 %)   0.582 ( 0 %)
```

**Grandes lignes (128 et 256 octets), réponse à la question du coordinateur** :
- sans préchargement, elles aident là où les accès se suivent : maillage Z 0,97 → 0,80 (128 o) → 0,74 (256 o), petits BLIT 1,14 → 0,73 → 0,68 ;
- elles ne font **rien pour les triangles Z isolés** (1,24) et presque rien pour bureau, démos et modeleur ;
- la ligne de 32 octets **avec** préchargement de la rangée suivante bat déjà la ligne de 256 octets sans préchargement dans 6 colonnes sur 7 ;
- avec préchargement, passer de 32 à 128 octets ne rapporte plus que 1 à 12 %.
Le prototype garde donc des lignes de 32 octets, mais **demande et écrit par groupes** : préchargement par rectangle (4 rangées d'un même plan à la suite), écritures mises en attente et sorties en groupes (`ecr_diff.v`), CLEAR et FILL par rafales de 1 024 octets. Il profite ainsi du même effet que la mesure « un groupe de 256 o ne coûte que 23 % de plus ». Si on refuse de toucher aux moteurs, il faut au contraire prendre **128 octets**.

### 11.2 Balayage des options (réglages prudents : ligne changée 12 cycles ; L = 30 cycles de 10 ns)

| Option | Démos 3D | Bureau | Modeleur | 3D Z | Maillage Z | Tri. Z isolés | BLIT 16×16 |
|---|---|---|---|---|---|---|---|
| Regroupement d'écritures seul, sans cache | 1,01 | 0,73 | 0,69 | 1,11 | 1,44 | 1,22 | 1,13 |
| + écriture constante | 0,56 | 0,61 | 0,56 | 1,03 | 1,44 | 1,22 | 1,13 |
| Cache 4 Kio | 0,58 | 0,63 | 0,57 | 0,94 | 1,41 | 1,35 | 1,22 |
| **Cache 16 Kio, 2 voies, 32 o** | 0,60 | 0,65 | 0,59 | 0,75 | 1,05 | 1,38 | 1,24 |
| Cache 32 Kio | 0,62 | 0,64 | 0,58 | 0,68 | 1,01 | 1,41 | 1,25 |
| 16 Kio, 1 voie | 0,60 | 0,72 | 0,65 | 0,78 | **1,55** | 1,43 | 1,27 |
| 16 Kio, 4 voies | 0,59 | 0,62 | 0,56 | 0,74 | 1,06 | 1,37 | 1,24 |
| Couleur 8 Kio et Z 8 Kio séparés | 0,59 | 0,62 | 0,56 | 0,75 | 1,06 | 1,36 | 1,25 |
| **16 Kio + rangée suivante** | 0,49 | 0,56 | 0,50 | 0,62 | 0,74 | 0,89 | 0,75 |
| 16 Kio + préchargement parfait (borne) | 0,42 | 0,50 | 0,47 | 0,55 | 0,57 | 0,60 | 0,59 |
| Tuiles 4 × 4 | 0,50 | 0,65 | 0,59 | 0,67 | 0,87 | 0,98 | 1,24 |
| Plan Z entier en BSRAM | 0,41 | 0,65 | 0,59 | 0,55 | 0,49 | 0,52 | 1,24 |
| Effacement rapide (marqueurs) | 0,44 | 0,61 | 0,50 | 0,68 | 1,05 | 1,38 | 1,24 |
| Paquets de 128 bits | 0,67 | 0,69 | 0,63 | 0,78 | 1,10 | 1,48 | 1,32 |
| Cache 16 Kio **sans** écriture constante | 1,04 | 0,76 | 0,72 | 0,83 | 1,05 | 1,38 | 1,24 |

Sensibilité à la latence dans le simulateur (cache 16 Kio seul → avec rangée suivante) : à L = 15, maillage 0,94 → 0,68, triangles isolés 1,21 → 0,81 ; à L = 60, 1,26 → 0,86 et 1,72 → 1,07. Fichiers `w/bal_21.txt`, `w/bal_32.txt`, `w/bal_54.txt` (L en cycles du GPU, passage d'horloge compris).

Conclusions :
- **La taille compte peu, l'anticipation compte beaucoup.** De 4 à 64 Kio, bureau et modeleur ne changent presque pas.
- **L'écriture constante divise par deux le temps des démos** et coûte très peu de logique.
- **2 voies au moins** : avec une seule, couleur et Z se chassent mutuellement.
- **Tuiles : écartées.** Elles changent l'adresse des pixels, que le logiciel voit (fenêtre du CPU, BLIT, CALL), et font moins bien que le préchargement.
- **Plan Z en BSRAM : écarté.** 640 × 480 demande 300 blocs, 640 × 360 en demande 225 ; il en reste ≈ 254 avant l'IP DDR3, qui en prend 32 (`4_liaison_es/rapport.md` l.130, `3_memoire/rapport.md` § 5). Le prototype obtient la même chose avec 16 Kio.

## 12. Questions pour l'utilisateur

*Mise à jour du 30/12/2026 : la question 1 est tranchée, l'utilisateur accepte. La suite est dans `mega/gfx/`. Le GPU complet avec le cache n'atteint que 70,7 MHz : voir `mega/gfx/LISEZMOI.md`.*

1. **Accepter de modifier `tri_gfx.v` et `moteur_gfx.v`** (≈ 90 lignes de différence en tout) ? *Oui* : gain partout (3D Z × 0,51). *Non* : cache seul, de préférence avec des lignes de 128 octets ; bureau et modeleur gagnent, les démos ne gagnent presque rien (× 0,97), et les petits triangles Z isolés sont 20 à 35 % **plus lents** qu'aujourd'hui.
2. **Après un reset en plein CLEAR ou FILL, accepter que les écritures déjà en file se terminent** (≈ 2 Ko au plus, dans le rectangle demandé) ? *Oui* : rien à faire dans le cache, adapter F4. *Non* : ajouter au cache un signal d'annulation qui jette l'écriture constante et vide la file ; fréquence à revérifier.
3. **tb_g2dfifo suppose qu'un CLEAR 512 × 512 est lent** (§ 4). Accepter d'adapter ce banc (retenir le moteur par WAIT_VBL, comme sa partie F2 le fait déjà) ? *Non* : il faudrait brider le CLEAR.

## 13. Sources

- Verilog du GPU : `~/Documents/IM-1-irchystem/build/v2_lignev/lignev/gfx/` ; OS : `~/Documents/Irchystem/os/gpu.c`.
- Mesures DDR3 sur la carte : `/Users/shikosu/Documents/IM-1-TangMega/mega/test_ddr3/mesures/2026-12-30_400MHz.txt`.
- Autres agents : `../3_memoire/rapport.md` et `gfxsim/adapt_gfx.v`, `../2_primitives/rapport.md` § 1.2-1.3, `../4_liaison_es/rapport.md` l.130.
- Gowin UG300 (BSRAM Arora V). Un débit de tiers cité par l'agent mémoire (> 515 Mo/s dispersé, source secondaire) est désormais remplacé par la mesure (441 Mo/s par 32 octets).
- Données : `w/res/<étiquette>/`, `w/bancs/r_*`, `w/bancs/out/`, `w/bal_*.txt`, `syn/v*/impl/pnr/`. Tableaux : `python3 py/tab_ref.py`, `py/scenes.py sd1 u15 u30 u60 um`, `py/lignes.py`.
