# Primitives Gowin, horloges et synthèses réelles sur la GW5AST-138C

Agent `2_primitives`. Phase de recherche : rien n'est porté, tout a été fait sur des copies.

- **[V]** = vérifié (sortie d'outil, fichier:ligne, page de guide). **[D]** = déduit. **[N]** = non vérifié.
- `T/` = `prototypes/2_primitives/`
- `IM1/` = `/Users/shikosu/Documents/IM-1/`, `GFX/` = `/Users/shikosu/Documents/IM-1-gfx/`
- Outil : Gowin EDA V1.9.11.03 Education, `gw_sh`. Puce : `GW5AST-LV138PG484AC1/I0`, version C. Modèle de timing : Slow, 0,855 V, 0 °C, C1/I0.
- **Aucun essai sur la vraie carte.** « Ça passe » veut dire : synthèse, placement-routage et bitstream réussis.

## 0. Conclusions

1. **Les trois cœurs tiennent ensemble, avec beaucoup de place** : 19 % de la logique, 11 % des bascules, 26 % des BSRAM, 7 % des DSP. [V]
2. **La Mega n'est pas plus rapide que la Nano 20K : elle est seulement plus grande.** Les Fmax sont du même ordre. [V]
3. **Toutes les horloges actuelles sont tenues dans 2 placements sur 4** (`place_option` 2 et 4). Avec 1 et 3, le cœur du GPU ou l'USB échoue. Le timing est donc juste, et à contrôler à chaque synthèse. [V]
4. **Le port des primitives est court** : seul `rPLL` doit être réécrit. `CLKDIV` et `OSER10` perdent un ou deux paramètres. Le reste passe tel quel. [V]
5. **Toutes les fréquences voulues existent exactement à partir de 50 MHz** : 25,2 / 48 / 74,25 / 371,25 MHz, avec 4 PLL sur 12. [V]
6. **La sortie HDMI 720p passe dans l'outil sur les broches officielles**, en `TLVDS_OBUF` comme en `ELVDS_OBUF`. [V]
7. **Un risque BSRAM est à lever tôt** : le guide interdit de lire et d'écrire en même temps deux mots d'un même groupe de 16 dans la RAM du CPU (§ 1.3). [V pour le texte, N pour l'effet réel]
8. **Monter le CPU à 50 MHz n'est pas acquis** : il rate de très peu (46,7 MHz pour 50 demandés). [V]

## 1. Primitives : GW2AR vers GW5AST

### 1.1 Tableau

| Aujourd'hui | Où | Sur la Mega | Travail |
|---|---|---|---|
| `rPLL` | `IM1/im1_ref.v:3900, 3937`, `IM1/es/es_ref.v:856`, `GFX/gfx/gfx_ref.v:1150, 1183` | `PLL` (et non `PLLA`, réservée aux 15K/25K/60K) | **À réécrire** : 7 sorties, diviseurs donnés en valeur réelle (plus de « +1 »), fraction /8 sur `MDIV` et `ODIV0` [V] |
| réglages de boucle | dans `rPLL`, automatiques | `ICP`/`LPF` balayés par le module Gowin `PLL_INIT` | À ajouter, comme le fait Sipeed (`TMDS_PLL_60HZ.v`). Il ne donne `lock` qu'à la fin, après plusieurs étapes d'environ 2,6 ms [V dans le code] |
| `CLKDIV` ÷5 | `IM1/im1_ref.v:3930`, `GFX/gfx/gfx_ref.v:1213` | identique | Enlever `GSREN` (sinon `EX3907`) [V] |
| `OSER10` | `IM1/im1_ref.v:4065`, `GFX/gfx/gfx_ref.v:1257` | identique | Enlever `GSREN` et `LSREN` (sinon `EX3816`) [V] |
| `TLVDS_OBUF` | `IM1/im1_ref.v:4073-4076`, `GFX/gfx/gfx_ref.v:1265-1268` | identique | Rien, ou `ELVDS_OBUF` (§ 5) [V] |
| `O_sdram_*`, `IO_sdram_dq` | `IM1/im1_ref.v:3875-3884` | **n'existent plus** : pas de SDRAM dans la puce | Les noms deviennent des broches ordinaires. Mémoire externe : voir l'agent `3_memoire` [V] |
| BSRAM inférées | `IM1/im1_ref.v:551, 592, 621, 656` | inférées pareil | Rien, sauf largeur 32/36 bits et collisions (§ 1.2, 1.3) [V] |
| `syn_ramstyle`, `syn_dspstyle` | `IM1/im1_ref.v:2453-2456, 2553-2554, 2842`, `GFX/gfx/tri_gfx.v:324, 339-340, 467-472` | acceptés | Rien [V] |
| `$readmemh` | police, moniteur | accepté | Chemin relatif au dossier **du fichier source** : garder la même arborescence [V] |
| bascules sur front descendant | bus, étiquettes du cache de données | acceptées | Rien. UG303 ne liste que DFFSE/DFFRE/DFFPE/DFFCE, mais l'outil gère l'inversion d'horloge [V] |

### 1.2 BSRAM : ce que l'outil fait vraiment

Essais dans `T/bsram_essais.py`, résultats dans `T/bsram_essais.txt`. [V]

| Construction | GW2AR | GW5AST |
|---|---|---|
| RAM CPU 32K×16, vraie double port | 32 DPB | 32 DPB (16K×1 chacune) |
| Semi-double port 512×32 | **1** | **2** |
| Semi-double port 512×36 | **1** | **2** |
| Semi-double port 1024×18, 4096×16 | 1, 4 | 1, 4 |
| Vraie double port 512×32 | 2 | 2 |
| Double port « lit avant d'écrire » | refusé (`PA2122`) | refusé (`PA2122`) |
| Simple port « lit avant d'écrire » | SP | accepté, converti en SDPB |

- C'est ce qui fait passer le GPU v2 de 32 à 40 BSRAM. [D, cohérent avec les comptes]
- Les RAM de l'IM-1 utilisent le mode normal : elles ne sont pas touchées par le refus. [V]

### 1.3 Risque : collision dans la RAM du CPU

- UG300-1.3.6E, p. 6 et 24 : un port ne doit pas lire pendant que l'autre écrit « la même adresse », **définie par les bits [13:4]** de l'adresse de 14 bits (`T/doc/UG300.txt:397, 1029, 1330`). [V]
- Le guide du GW2AR (UG285) dit seulement « même adresse », sans cette définition. [V]
- La RAM du CPU est faite de blocs 16K×1. Les bits [13:4] y désignent **un groupe de 16 mots**. [D]
- Cas visé : le CPU lit une instruction pendant qu'il écrit une variable rangée dans les 16 mêmes mots. [D]
- Effet réel sur la puce : **[N]**. À tester en premier sur la carte, avec un programme qui écrit juste à côté de son propre code et relit.
- Remède possible : 32 blocs de 1K×16 plus un multiplexeur, où [13:4] désigne un seul mot. Même nombre de BSRAM, chemin de lecture plus long. [D]

## 2. Horloges à partir du quartz de 50 MHz

### 2.1 Limites de la PLL

| | Outil, C1/I0 version C [V] | Datasheet DS1104-1.0E, préliminaire [V] |
|---|---|---|
| PFD | 19 à 81,25 MHz (**erreur** `PA2078` sinon) | 10 à 400 MHz |
| VCO | 650 à 1300 MHz (avertissement `PA1019` sinon) | 800 à 2000 MHz |

- Les deux se contredisent. **Je recommande de rester dans 800-1300 MHz**, que les deux sources acceptent. Tous les réglages retenus ci-dessous y sont. [D]
- Avec un PFD d'au moins 19 MHz, `IDIV` ne peut valoir que 1 ou 2.

### 2.2 Réglages (`T/calc_pll2.py`, `T/pll_calcul_outil.txt`)

| Fréquence | Réglage exact | Meilleur réglage entier |
|---|---|---|
| 25,2 (CPU) | IDIV 1, MDIV 23,625, VCO 1181,25, ODIV0 46,875 | IDIV 2, MDIV 47,375, /47 : −21 ppm |
| 48 (USB) | IDIV 1, MDIV 24, VCO 1200, /25 (**entier et exact**) | le même |
| 74,25 (GPU) | IDIV 2, MDIV 37,125, VCO 928,125, ODIV0 12,5 | IDIV 1, MDIV 25,25, /17 : +198 ppm |
| 371,25 (série 720p) | IDIV 2, MDIV 37,125, VCO 928,125, ODIV0 2,5 | IDIV 1, MDIV 22,25, /3 : −1122 ppm |
| 126 (série 480p) | IDIV 1, MDIV 23,625, VCO 1181,25, ODIV0 9,375 | IDIV 2, MDIV 45,375, /9 : +331 ppm |

- Le pixel 74,25 MHz vient de 371,25 par `CLKDIV` ÷5, comme aujourd'hui.
- **La fraction n'existe que sur `CLKOUT0`** : une PLL par horloge fractionnaire. [V]
- Sipeed utilise le réglage entier pour son 720p (370,833 MHz, `TMDS_PLL_60HZ_mod.v:86-96`), donc −0,11 %. [V]
- La gigue de la sortie fractionnaire n'est pas connue : **[N]**. Si l'image est instable, le réglage entier de Sipeed est le premier à essayer.
- La PLL à 1200 MHz peut donner 48 et 75 MHz à la fois : le moteur du GPU à 75 MHz économiserait une PLL. [D]

### 2.3 Ressources et contraintes

| Ressource | Utilisé par les trois cœurs | Total |
|---|---|---|
| PLL | 4 | 12 |
| Horloges primaires | **6** | **8** |
| `CLKDIV` | 1 | 24 |

- **Il ne reste que 2 horloges primaires**, à surveiller quand on ajoutera la DDR3. [V pour le compte, D pour le risque]
- V22 n'est pas une entrée d'horloge dédiée : l'outil route le 50 MHz par le réseau ordinaire (`WARN PR1014`). Même broche dans les exemples Sipeed. [V]
- `OSER10` : horloge rapide sur un HCLK de la banque (4 par banque, UG306 p. 3), prise sur `CLKOUT0` à `CLKOUT3` (p. 45). L'outil a choisi `BANK3_HCLK0` tout seul. [V]
- **Piège** : l'outil ignore les fractions quand il crée les horloges lui-même (370 au lieu de 371,25 ; 25,0 au lieu de 25,2). Il faut un `create_clock` par horloge dans le `.sdc`. Les `TA1123` qui en résultent sont sans gravité. [V]

## 3. Synthèses de chaque carte

### 3.1 Occupation

| Carte | Logique | Bascules | BSRAM | DSP | Rappel Nano 20K |
|---|---|---|---|---|---|
| CPU (cœur rapide, 2 caches) | 3 786 | 1 543 | 43 | 1 | 3 730 logique, 43 BSRAM |
| E/S | 8 005 | 5 400 | 3 | 0 | 6 977 logique, 5 123 bascules, 3 BSRAM |
| GPU v2, 720p | 12 794 | 7 843 | 40 | 18,5 | 12 732 logique, 7 630 bascules, 32 BSRAM, 10 DSP |

Le cœur rapide exige `` `define IM1R_CPU_RAPIDE `` : sans lui, on synthétise l'ancien cœur.

### 3.2 Fréquences, carte par carte

P0 à P4 = `place_option`. « Non » = au moins un chemin raté.

| Essai | Demandé | Obtenu | Tenu |
|---|---|---|---|
| CPU `cpur_25` | 25,2 | 42,9 | oui |
| CPU `cpur_50` P1 / `cpur_50p3` P3 | 50 | 46,7 / 46,5 | **non** (6 / 63 points) |
| CPU `cpur_60*` P0 / P1 / P2 / P3 / P4 | 60 | 40,5 / 43,7 / 44,8 / **54,0** / 49,5 | **non** |
| Ancien cœur `cpu_vid0_50` / `_100` | 50,4 / 100 | 52,5 / 59,8 | oui / **non** |
| E/S `es_25` | bus 25,2 ; USB 48 | 83,0 ; 63,2 | oui |
| E/S `es_100` | bus 100 ; USB 60 | 88,8 ; 65,3 | bus **non** |
| GPU `gfx_74`, broches libres | cœur 74,25 | 83,9 (pixel 100,2) | oui |
| GPU + HDMI `gfx_74hdmi` P1 / P2 / P3 | cœur 74,25 | **68,9** / 77,4 / 74,8 | **non** / oui / oui |
| GPU + HDMI ELVDS `gfx_74elvds` P2 | cœur 74,25 | 77,4 | oui |
| GPU `gfx_90p3` / `gfx_100` / `gfx_125` | cœur 90 / 100 / 125 | 79,6 / 80,1 / 77,2 | **non** |

- Repères Nano 20K : CPU rapide 44,9 MHz, cœur du GPU 78,2 MHz, USB 50,7 MHz (sources au § 8).
- Aucune erreur de maintien (hold) dans aucun essai. [V]
- `gfx_90p0/p1/p2` ont été arrêtés avant la fin et `gfx1_74` (GPU v1) n'a pas été lancé : pas de résultat.

### 3.3 Ce qui limite

| Horloge | Chemin critique | Piste |
|---|---|---|
| CPU | sortie de la RAM → instruction → lecture des registres → multiplieur → ALU → registres (12-13 étages, environ 18 ns) ; et un chemin d'un demi-cycle vers le cache de données | couper la multiplication en deux cycles, revoir le demi-cycle du cache [D] |
| Cœur du GPU | `u_tri` (`fs`, `busy`, `ec2_32`) vers la SDRAM ou vers lui-même ; `bx_go` alimente 122 entrées ; 60 à 75 % du retard est du routage | mettre `busy` en registre, déjà proposé par le rapport 18 du projet [D] |
| USB | `u_port/step` → choix de l'octet reçu → `u_bot/csw_ok` (14 étages, 71 % de routage) | ajouter un registre sur l'octet reçu [D] |
| Bus E/S | adresse de registre → grand multiplexeur de lecture | sans objet à 25,2 MHz |

### 3.4 Avertissements

Rien de bloquant : `EX3791` (troncatures : `tri_gfx.v:881`, `im1_ref.v` et `pll_init.v`), `NL0002` (modules inutilisés supprimés), `TA1123` et `PR1014` expliqués au § 2.3. [V]

## 4. Les trois cœurs ensemble

Sommet d'essai `T/trio/trio_top.v` : CPU rapide, E/S, GPU v2, bus 8 bits gardé mais interne, 4 PLL, HDMI sur les vraies broches. Les deux SDRAM restent sur des broches quelconques. **Sans DDR3 et sans LINE_V.**

### 4.1 Occupation [V]

| | Utilisé | Total | Reste |
|---|---|---|---|
| Logique | 25 009 | 138 240 | environ 113 000 |
| Bascules | 14 681 | 139 095 | environ 124 000 |
| BSRAM | 86 | **340** (confirmé) | 254 |
| DSP | 19,5 | 298 | 278 |

### 4.2 Horloges : Fmax en MHz selon le placement [V]

| Horloge | Voulu | P1 `trio` | P2 `trio_p2` | P3 `trio_p3` | P4 `trio_p4` |
|---|---|---|---|---|---|
| CPU | 25,2 | 45,2 | 45,6 | 46,3 | 42,4 |
| USB | 48 | **47,3** | 54,2 | **42,9** | 49,5 |
| Pixel | 74,25 | 106,4 | 101,1 | 99,5 | 96,6 |
| Cœur du GPU | 74,25 | **69,4** | 80,8 | 75,7 | 78,8 |
| Tout est tenu ? | | non | **oui** | non | **oui** |

- L'agent `4_liaison_es` trouve la même chose avec son propre sommet (GPU v2 + LINE_V) : même occupation, dispersion de 65,9 à 78,8 MHz pour le cœur, `place_option 2` en tête.
- Quatre essais ne prouvent pas que P2 passera toujours : tout changement de code ou de brochage peut faire basculer le résultat. [D]
- La DDR3 et ses broches imposées ajouteront de la contrainte. [N]

### 4.3 Mémoire possible en BSRAM

- 340 BSRAM × 2 Ko = 680 Ko. Les 254 libres font **508 Ko**, soit environ 260 000 mots de 16 bits.

| Usage en 16 bits par pixel | Taille | Tient ? |
|---|---|---|
| Image ou tampon Z 640×360 | 450 Ko | oui |
| Image 640×480 | 600 Ko | non |
| Image 1280×720 | 1 800 Ko | non |
| Remplacer une SDRAM de 8 Mo | 8 192 Ko | non |

**La BSRAM ne remplace donc pas les SDRAM : il faut une mémoire externe.** [V par le calcul]

## 5. HDMI 720p

Brochage officiel, identique dans deux exemples du dépôt `sipeed/TangMega-138K-example` (`cam_dvi/cam2dvi/src/138K_DOCK.cst` et `hdmi_colorbar/eda_proj/src/hdmi.cst`) : [V]

| Signal | P / N |
|---|---|
| Données 0 | J14 / H14 |
| Données 1 | J15 / H15 |
| Données 2 | K17 / J17 |
| Horloge | G15 / G16 |
| Quartz 50 MHz | V22 |

| Sortie | Exemple Sipeed | Essai avec le GPU |
|---|---|---|
| `TLVDS_OBUF`, LVDS25, DRIVE 3,5 | `cam2dvi` | bitstream OK [V] |
| `ELVDS_OBUF`, LVCMOS33D, DRIVE 8 | `hdmi_colorbar`, `hdmi_svo` | bitstream OK [V] |

- L'agent `1_carte` indique que la banque 3 est alimentée en 3,3 V et recommande `ELVDS_OBUF`. DS1104 recommande 2,5 V pour le vrai LVDS. **Je suis cet avis** : commencer par ELVDS, garder TLVDS en second choix.
- 720p60 demande 742,5 Mbit/s par paire. La limite LVDS de DS1104 est 1,25 Gbit/s : 720p passe, 1080p60 (1,485 Gbit/s) est hors spécification. [V pour la limite]
- Aucune image n'a été vue sur un écran. **[N]**
- Les exemples Sipeed visent la version **B** de la puce, celle de l'utilisateur est la **C** : régénérer les IP au lieu de copier leurs fichiers. [V]

## 6. Deux branches à réunir

- `IM1/gfx` : GPU v1 + LINE_V. `GFX/gfx` : GPU v2, sans LINE_V. Mes synthèses utilisent la v2.
- `es/` et `im1_ref.v` diffèrent aussi ; `IM1/` est le plus récent (molette de souris, cœur rapide).
- L'agent `4_liaison_es` a retrouvé un correctif v2 + LINE_V dans un dossier `build/` ignoré par git : voir son rapport.

## 7. Rejouer

```sh
cd prototypes/2_primitives
python3 prepare.py                 # recopie les sources et remplace les PLL
python3 syn.py trio_p2             # un essai (la liste est dans ESSAIS, syn.py)
sh lot.sh gfx_74elvds trio_p4      # plusieurs essais, 3 à la fois
python3 syn.py =trio_p2            # réaffiche le résumé sans relancer
python3 modules.py cpur_25         # occupation module par module
python3 chemin.py trio_p2 3        # chemins critiques
```

| Fichier | Contenu |
|---|---|
| `T/runs/<essai>/build.tcl`, `contraintes.sdc` | script et contraintes de l'essai |
| `T/runs/<essai>/journal.txt` | sortie complète de l'outil |
| `T/runs/<essai>/impl/pnr/e.rpt.txt`, `e.tr` | occupation et timing |
| `T/runs/<essai>.txt` | résumé |
| `T/commun/pll_mega.v`, `pll_init.v`, `hdmi_*.cst` | PLL d'essai et brochage HDMI |

- `syn.py` efface les bitstreams après chaque essai pour gagner de la place.
- **Ce dossier est temporaire** : un redémarrage peut l'effacer. À recopier dans le projet si on veut le garder.

## 8. Sources

- Guides Gowin, texte extrait dans `T/doc/` : UG306 (horloges), UG304 (E/S), UG300 (BSRAM), UG285 (BSRAM GW2A), UG303, UG305, SUG100, SUG940, SUG949, SUG1018.
- DS1104-1.0E : `(dossier temporaire, perdu)/pdf/DS1104_GW5AST_datasheet.txt` (tab. 1-1 pour les ressources, 3-18 pour la PLL).
- Broches : `/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA/IDE/data/device/GW5AST-138C/PBGA484A.json`.
- Exemples Sipeed : https://github.com/sipeed/TangMega-138K-example (branche main), copie dans `T/web/sipeed/`.
- Repères Nano 20K : CPU, `/Users/shikosu/Documents/Irchystem/rapports/` (rapport 03, ligne 146) ; GPU, `GFX/rapports/18_carte_graphique_v2.md` et `GFX/build/syn17/v2_720/gfx/impl/pnr/v2_720.tr` ; E/S, `IM1/rapports/15_carte_ES.md` et `IM1/es/impl/pnr/im1_es.tr`.
