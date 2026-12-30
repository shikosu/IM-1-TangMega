# Agent 5 : Irchystem et le moniteur sur la Tang Mega 138K

*Recherche faite le 30/12/2026. Rien n'a été modifié dans `~/Documents`, aucune carte touchée. Essais faits dans des copies, sous `prototypes/5_os/`.*

Objectif retenu : **portage identique vu du logiciel** (mêmes adresses, mêmes registres, Irchystem inchangé ou presque). Les améliorations viennent après (§5, court).

Niveaux : **[V]** vérifié (source ou essai donné), **[D]** déduit de ce qui est vérifié, **[NV]** non vérifié.

Raccourcis de chemins :
`IM1` = `/Users/shikosu/Documents/IM-1` ; `OS` = `/Users/shikosu/Documents/Irchystem` ; `IRC` = `/Users/shikosu/Documents/IM-1-irchystem` ; `GFX` = `/Users/shikosu/Documents/IM-1-gfx` ; `V2LV` = `IRC/build/v2_lignev/lignev/gfx`.

---

## 0. Résumé

1. **Irchystem peut tourner sans changer une ligne**, si la nouvelle machine respecte le contrat du §2. [D]
2. **Le bon GPU est « v2 + LINE_V »**. Il n'est dans aucun dépôt git : ses sources sont dans `V2LV`, un dossier ignoré par git. Ni `IM1/gfx` ni `GFX/gfx` ne conviennent seuls. [V]
3. **Le CPU et ses deux caches acceptent une mémoire à latence variable**, essayé en simulation avec 0 à 400 cycles d'attente ajoutés au hasard. Un seul piège : l'ordre des mots pendant le remplissage du cache d'instructions (§4.2). [V]
4. **Le GPU reste exact lui aussi**, mais il ralentit nettement (§4.2). C'est le vrai risque de performance. [V, simulation]
5. **La latence de la DDR3 côté CPU ne coûte presque rien à l'OS** : dans l'émulateur, le bureau reste à 60 images/s avec une ligne absente à 40 cycles au lieu de 10. [V, émulateur]
6. **Garder le CPU à 25,2 MHz au début.** C'est la seule fréquence où tout reste juste sans toucher au code. [D]
7. Le moniteur et le noyau vont ensemble : le noyau lit des tables et des variables à des adresses fixes du moniteur. [V]

---

## 1. Chaîne de démarrage

| Étape | Ce qui se passe | Source |
|---|---|---|
| 1. BSRAM | `monitor_uart.hex` (4 096 mots) en 0x0000, `monitor_ext.hex` en 0x9000, `font_ref.hex` : chargés dans la BSRAM par le bitstream (`$readmemh`) | [V] `IM1/im1_ref.v` |
| 2. Reset | `BANK0` = 0, `BANK1` = 1, PC = 0 ; pile 0x8000 ; écran effacé ; bannière « IM-1 Moniteur v0.2 FAT32 » | [V] `IM1/monitor_uart.asm:413` |
| 3. Attente | saut à `EXT_BOOT` (0x97FD), 1 s comptée par `TIMER_MS`. Un octet UART, une touche ou Échap tenue : on reste au moniteur | [V] `IM1/monitor_ext_full.asm:1640` |
| 4. microSD | SPI mode 0, SDHC/SDXC seulement ; 80 coups d'horloge lents, CMD0, CMD8, ACMD41 (3,2 s au plus), CMD58, puis vitesse rapide | [V] `IM1/monitor_uart.asm:600-1420` |
| 5. Fichier | FAT32 (MBR 0B/0C ou sans MBR), 512 octets par secteur, noms 8.3, octet haut d'abord. Cherche `IRCHYS.IMX` à la racine et exécute `RUN IRCHYS.IMX` | [V] `IM1/monitor_uart.asm:2920` |
| 6. Noyau | 1er mot du `.IMX` = adresse de chargement (0x1000) ; limite 0x7C00 ; saut à cette adresse | [V] idem |
| 7. Carte graphique | refus si une condition du §2.5 manque | [V] `OS/os/gpu.c:316-326` |
| 8. Applications | `DEMARRE.TXT` : une ligne `Nom=FICHIER.IRX`. Chaque `.IRX` va dans deux banques SDRAM (code 0xC000, données 0xA000) | [V] `OS/os/demarre.txt`, `OS/os/noyau.c` |

Vérifications sur le chemin : jeton 0xFE, type de partition, extension, taille. **Pas de somme de contrôle** sur les programmes. [V]

Le noyau construit aujourd'hui (0x0F04) fait 20 699 mots de code et 3 104 de variables, sur 27 648 possibles (0x1000 à 0x7BFF). [V, construit dans la copie `os_latence/`]

---

## 2. Le contrat matériel à respecter

### 2.1 Mémoire vue par le CPU (mots de 16 bits)

| Adresses | Contenu | Remarque |
|---|---|---|
| 0x0000-0x0EFF | moniteur, écriture interdite | tables du clavier `TAB_N` 0x0E9A et `TAB_S` 0x0ECD lues par le noyau (`OS/os/entrees.c:364-365`) |
| 0x0F00-0x0FFF | variables du moniteur | |
| 0x1000-0x7BFF | noyau et sa pile | |
| 0x7C00-0x7EFB | tampons SD/FAT et variables FAT du moniteur | adresses recopiées dans `OS/os/moniteur.h` |
| 0x8000-0x8BFF | écran texte 80 × 30 | miroir vers le GPU |
| 0x8C00-0x8D7F | attributs | avec `CPU_VIDEO=0`, la seule copie est dans le GPU |
| 0x9000-0x9FFF | extension du moniteur | `EXT_BOOT` 0x97FD |
| 0xA000-0xBFFF | fenêtre `BANK0` | 512 banques de 8 192 mots |
| 0xC000-0xDFFF | fenêtre `BANK1`, **code exécutable** | cache d'instructions obligatoire |
| 0xE000-0xEFFF | fenêtre sur la mémoire du GPU | page de 4 096 mots, `GWIN_BANK` |
| 0xF000-0xF0FF | registres | §2.4 |

**Deux mémoires de 8 Mo séparées.** Le CPU a ses 4 194 304 mots, le GPU a les siens. Dans une seule DDR3, il faut deux zones de 8 Mo distinctes, soit 16 Mo. [D] Les banques 504 à 507 du CPU sont une exception : toute écriture y est aussi recopiée dans la mémoire du GPU, au mot 0x3F0000 (image 4 bits héritée). [V] `IM1/im1_ref.v` (`mir_win`), en-tête de `V2LV/gfx_ref.v`

### 2.2 Processeur

- **ISA v1.2 obligatoire**, donc le cœur `im1r_cpu_rapide`. Il ajoute `LWX`, `SWX` (0xD) et `SLLI`, `SRLI`, `SRAI` (0xE) ; la v1.1 avait déjà les multiplications et divisions (0xA). Sur l'ancien cœur, 0xD et 0xE arrêtent la machine. [V]
- Réglages à donner **explicitement** : `CPU_RAPIDE=1` n'est pas la valeur par défaut (`IM1/im1_ref.v:57-61`), et `CPU_VIDEO=0`, qui active le cache de données (`CACHE_DONNEES=1`). [V]
- Exécution depuis 0xC000-0xDFFF, y compris du code qui vient d'être écrit (compilateur, débogueur, chargement des `.IRX`). [V]

### 2.3 Caches et cohérence

| | Instructions | Données |
|---|---|---|
| Taille | 2 048 mots, 256 lignes de 8 | 1 024 mots, 128 lignes de 8 |
| Étiquette | adresse réelle (banque comprise) | idem |
| Écriture du CPU | oublie la ligne | met à jour le mot, écrit toujours en mémoire |

Changer de banque ne vide rien. **Les caches ne surveillent que le CPU** : si un autre bloc écrit un jour dans la mémoire du CPU, il faudra les invalider. Aujourd'hui personne ne le fait. [V] `IM1/im1_ref.v:2419-2600`

### 2.4 Registres

| Bloc | Adresses | À garder absolument |
|---|---|---|
| Clavier | F000-F002 | lire F001 retire **une** touche |
| Souris | F003-F006 | lire F003 efface les appuis ; F006 = molette |
| Touches tenues | F008-F00F | 128 bits ; Échap = F00A bit 9 au démarrage |
| Texte et vidéo héritée | F010-F017 | miroir vers le GPU |
| Millisecondes | F020 | 1 000 par seconde, vraiment |
| LEDs, boutons | F030, F031 | |
| UART | F040, F041 | 115 200 bauds |
| microSD | F050-F055 | F053 : lire rend le mot et lance le suivant |
| Banques | F060-F062 | 9 bits |
| Son | F070-F072 | file de 1 024 mots, **7 875 mots par seconde** |
| USB, disque | F080-F08A | utilisés par `USB.IMX`, pas par le noyau |
| GPU | F0A0-F0AF, F0B0-F0B4 | §2.5 |

- **Lectures à effet** : une instruction `LW` doit donner une seule lecture réelle. C'est le cas aujourd'hui (`d_re` dure un cycle). Un pont remplacé par un accès direct doit garder ça pour F001, F003, F053, F0B0, F0B2 et F0B3. [D]
- **Le son est l'horloge de la vidéo et de la musique.** Elles comptent les mots sortis de la file (`OS/apps/video.c:7`, `:1514`, `:1572` ; `OS/apps/musique.c:1018`). Si la file ne se vide pas, le film reste figé. **Le bloc son doit donc tourner même sans amplificateur branché.** [V pour le code, D pour la conséquence]

### 2.5 Ce que le noyau exige du GPU pour démarrer

`OS/os/gpu.c:316-326` [V] :

1. `GFX_ID` (F0A0) = 0x6F01 ;
2. `GFX_STAT[8]` (auto-test fini) à 1 en moins de 3 s ;
3. `GFX_STAT[4]` = 1 (mémoire bonne), `[5]` = 1 (**720p**), `[9]` = 0 (pas d'erreur) ;
4. `GFX_STAT[12]` = 1 annonce `LINE_V` ;
5. `GFX_CAPS` (F0B4) ≥ 2 annonce la v2.

Sans les points 1 à 3, pas de bureau. L'écran est fixé à 1280 × 720 en dur (`ECRAN_L`, `ECRAN_H`).

Autres valeurs supposées : file de commandes de 1 024 mots (`gplace`, `video.c:1148` et `:1195`), mémoire GPU de 4 194 304 mots.

### 2.6 Le mode texte hérité reste nécessaire

`cc`, `as`, `GIF.IMX`, `PLAY.IMX` et `FILM.IMX` prennent tout l'écran : le noyau se range dans les banques 32 à 35, remet `GFX_DISP` à 0, puis revient. Le texte 80 × 30 affiché par le GPU et le miroir de la VRAM servent donc toujours. [V] `OS/os/outil.c`, `gfin()` et `gretour()` dans `OS/os/gpu.c`

---

## 3. Quelle carte graphique ?

### 3.1 Les trois versions

| | `IM1/gfx` | `GFX/gfx` | `V2LV` |
|---|---|---|---|
| Version | étape 10 | v2 | **v2 + LINE_V** |
| `carte()` | 1 | 2 | **3** |
| Sous git | oui | oui | **non** (`IRC/.gitignore:17`, `build/`) |
| Validée avec l'OS sur les vraies cartes | non pour la version finale | non | **oui** (`gfx_v2_lignev_720.fs`, fiches du 29/12) |

`V2LV` diffère de `GFX/gfx` par trois fichiers : `geo_gfx.v`, `moteur_gfx.v` et `gfx_ref.v`. [V, diff] Le même changement existe en patch : `IRC/build/v2_lignev/lignev_v2.patch`, à appliquer sur `GFX` au commit 7137bbd.

**Risque : ces sources n'existent qu'en un exemplaire, dans un dossier de construction.** Les copier est la première chose à faire.

### 3.2 Chaque commande utilisée par l'OS

Codes acceptés, lus dans `known` et `plen` des trois `moteur_gfx.v` (l.229-239, l.260-272, l.269-281). [V] Les longueurs sont identiques partout où le code existe.

| Code | Commande | Utilisée par | `IM1/gfx` | `GFX/gfx` | `V2LV` |
|---|---|---|---|---|---|
| 01 | SET_TARGET / SOURCE / Z | noyau, toutes | oui | oui | oui |
| 02 | CLEAR | noyau, toutes | oui | oui | oui |
| 03 | FILL_RECT | noyau, toutes | oui | oui | oui |
| 04 | LINE | noyau, `repli3d.s` | oui | oui | oui |
| 05 | BLIT (clé) | noyau, toutes | oui | oui | oui |
| 06 | clé de transparence | noyau, images | oui | oui | oui |
| 07 | SWAP (p0 = 0 : sans attendre) | noyau | oui | oui | oui |
| 09 | SET_STATE | noyau, 3D, vidéo | oui | oui | oui |
| 0A, 0B | SET_TEXT, GLYPH | noyau si `carte() & 2` | **non** | oui | oui |
| 10 | TRI_2D | vidéo | oui | oui | oui |
| 11-14 | matrice, vue, sommet, triangle | Lune, VOIR, modeleur | oui | oui | oui |
| 15 | LOAD_TEX | vidéo | oui | oui | oui |
| 17 | CALL | **VOIR** | **non** | oui | oui |
| 1C | SET_TEX | vidéo si `carte() & 2` | **non** | oui | oui |
| 1F | LINE_V | noyau, **modeleur** | oui | **non** | oui |

- « SWAP sans attendre » n'est pas une nouvelle commande : c'est `SWAP` avec p0 = 0. Les trois versions l'ont. [V]
- `GFX/gfx` seul : le bureau marche (repli en logiciel), mais **le modeleur refuse de s'ouvrir** (`OS/apps/modele/modele.c:146`). [V]
- `IM1/gfx` seul : **VOIR refuse** (`OS/apps/voir/voir.c:290`), et le texte passe par des copies de polices au lieu de `GLYPH`. [V]
- `im1_ref.v`, `es/` et le moniteur de `GFX` sont **anciens** : pas de cœur rapide, pas de démarrage automatique, pas de souris. [V, sommes SHA]

### 3.3 Quoi prendre, et où

| Bloc | Source |
|---|---|
| CPU | `IM1/im1_ref.v` (identique à `IRC`), avec `CPU_RAPIDE=1` et `CPU_VIDEO=0` |
| E/S | `IM1/es/` (souris et molette) |
| Moniteur | `IM1/monitor_uart.*`, `IM1/monitor_ext*` |
| GPU | `V2LV` |
| OS | `OS`, commit f6ce24c |

---

## 4. Ce qui casse si on change quelque chose

### 4.1 Fréquence du CPU

Tout ce qui dépend du temps, dans le matériel : [V]

| Bloc | Réglage | À 50 MHz sans rien changer |
|---|---|---|
| `TIMER_MS` | paramètre `CLK_HZ` (`im1_ref.v:3585`) | juste si on change le paramètre |
| UART | `UART_CPB` = 219 (`:784`, `:2983`) | idem |
| Son | 1 600 cycles par échantillon (`:1245`, `audio_es.v`) | son deux fois trop rapide, vidéo aussi |
| **microSD** | **en dur** : ÷64 et ÷4 (`:885-937`) | **781 kHz à l'initialisation** au lieu de 394, et 12,5 MHz ensuite |
| WS2812 | en dur, 31 cycles par bit | hors délais |
| USB | horloge à part de 48 MHz | rien |

La norme SD demande 400 kHz au plus à l'initialisation. À 50 ou 75 MHz il faut donc refaire les diviseurs de `im1r_sdspi`.

Dans le logiciel, une seule attente est comptée en tours et non en millisecondes : le jeton de début de secteur, `i < 40000`. Elle est copiée à 5 endroits : [V]
`OS/os/sd.c:74`, `OS/apps/medias.c:80`, `OS/apps/voir/secteur.c:25`, `OS/apps/images/bmp.c:68`, `OS/apps/fichiers/banque2.c:393`.

| CPU | Attente minimale (40 000 × 32 cycles, sans compter le code) |
|---|---|
| 25,2 MHz | 51 ms |
| 50 MHz | 26 ms |
| 75 MHz | 17 ms |

La carte microSD mesurée répond en 343 µs au pire (`OS/rapports/fiche_essai_sdvit.md`). Le risque est donc faible, mais une carte plus lente pourrait échouer. Le moniteur, `PLAY`, `FILM`, la vidéo et la musique utilisent `TIMER_MS`. [V]

`VITESSE.IMX` (59, 13 et 15 ms attendus) devient faux à une autre fréquence. [D]

### 4.2 Latence mémoire : la DDR3 à la place de la SDRAM

**Côté CPU.** J'ai remplacé `im1r_sdram` par le même contrôleur entouré d'attentes au hasard, puis lancé les bancs `tb_cpu_rapide_*` d'IM-1 (dossier `banc_latence/`, 0 à 60 cycles avant l'accès, 0 à 30 après, 0 à 5 cycles de trou entre les groupes de mots). [V, simulation]

| Réglage | Résultat |
|---|---|
| Groupe demandé en premier | **18 bancs justes sur 20.** Les 2 autres (`sdram_hit`, `sdram_conf`) ne vérifient que des durées |
| Même chose, 0 à 400 cycles | 4 sur 4 justes |
| Groupes dans l'ordre 0, 1, 2, 3 | 9 sur 9 justes, mais voir la règle 2 |
| **Groupe demandé en dernier, avec `ln_fin`** | **4 bancs sur 9 en échec** : le CPU exécute un ancien mot |
| Le même, `ln_fin` un cycle plus tard | 8 sur 8 justes |

Règles pour l'adaptateur DDR3 :

1. `busy` peut durer autant qu'on veut, et les 4 groupes peuvent arriver avec des trous.
2. **Le groupe demandé (`req_addr[2:1]`) ne doit jamais arriver au même cycle que `ln_fin`.** Le plus simple : `ln_fin` un cycle après le dernier groupe. L'ordre 0-1-2-3 sans ce cycle est faux quand on entre par le dernier groupe ; les bancs ne l'ont pas montré. [D pour ce dernier cas]
3. Une écriture acceptée doit être visible par la lecture suivante, dans l'ordre.
4. **Ni le moniteur ni l'OS ne lisent `SDRAM_STAT`** (F062). [V, recherche dans tout le code] Un accès fait avant la fin de la calibration doit attendre, pas être perdu.

**Effet sur la vitesse de l'OS** (émulateur, carte v2 + LINE_V, 180 images mesurées après 400) : [V, émulateur]

| Coût d'une ligne absente | Vague + Lune | Démarrage complet (5 programmes) |
|---|---|---|
| 10 cycles (aujourd'hui) | 60,0 images/s | 60,0 images/s |
| 20 | 60,0 | 60,0 |
| 40 (1,6 µs) | 60,0 | 60,0 |
| 80 (3,2 µs) | 59,7 | 58,7 |

Réserve : le coût des écritures n'a pas été changé, et l'émulateur compte trop peu de temps pour les copies du GPU.

**Côté GPU.** C'est là que la latence compte. L'interface est décrite dans l'en-tête de `V2LV/sdram_gfx.v` :

- `c_rvalid` y est promis **sans trou**. Les clients comptent en fait les mots reçus et supportent des trous (essai ci-dessous). Une seule ligne prend de l'avance : `V2LV/tri_gfx.v:895` demande l'écriture quand il reste 3 mots à lire. C'est juste tant que **l'adaptateur traite les demandes d'un client dans l'ordre**. Si lectures et écritures passaient par deux chemins, le test Z serait faux. [D]
- **Affichage 720p** : une ligne de 640 mots de 32 bits toutes les 22,2 µs, avec deux lignes d'avance (`video_gfx.v:625-641`). Une ligne en retard met `GFX_STAT[11]` à 1 et l'image est fausse sur cette ligne. Le noyau ne lit pas ce bit : c'est à la validation de le faire. [V]
- **Accès courts** : `LINE` en oblique écrit un pixel par rafale (1 846 cycles pour 300 pixels), les triangles lisent Z puis écrivent par petites rafales. Une latence plus grande les ralentit directement. [V, essai ci-dessous]
- **Ordre entre le CPU et le GPU** : ce que le CPU écrit par la fenêtre 0xE000 doit être visible par la commande envoyée ensuite, et quand `GFX_STAT[1]` tombe à 0 les pixels doivent être lisibles par la fenêtre. Le noyau compte dessus (`gattend`). [V pour l'usage]

**Essai** (dossier `gpu_latence/`) : j'ai mis devant `im1gfx_sdram` un intermédiaire qui traite une demande à la fois, dans l'ordre, avec des attentes au hasard et des trous entre les mots. Puis j'ai lancé 7 bancs officiels de la v2 + LINE_V. [V, simulation]

| Banc | Attentes (avant et après) / trous | Résultat | Durée simulée du banc |
|---|---|---|---|
| `tb_g2d` | 0-20 / 0-2 | OK, mot pour mot | × 1,3 |
| `tb_ggeo` | 0-20 / 0-2 | OK | × 2,6 |
| `tb_glignev` | 0-20 / 0-2 | OK | × 1,6 |
| `tb_gv2` | 0-20 / 0-2 | OK | × 1,9 |
| `tb_gtri` | 0-6 / 0-1 | OK | × 3,0 |
| `tb_gtri_z` (test Z) | 0-6 / 0-1 | OK | × 5,0 |
| `tb_gtransp_blit` | 0-6 / 0-1 | OK | × 3,3 |

- **Les images restent exactes** avec une mémoire lente et irrégulière, tant que l'ordre est gardé.
- **La vitesse chute vite**, surtout pour les triangles avec test Z. Ces facteurs sont pessimistes : mon intermédiaire range chaque rafale en entier avant de la passer. Ils montrent où regarder, pas ce que donnera la vraie DDR3.
- Avec 0-20 cycles, les trois derniers bancs n'avaient pas fini après 9 minutes : je les ai relancés avec 0-6.
- L'affichage 720p réel n'a pas été essayé avec ces attentes.

### 4.3 Pont supprimé, registres plus rapides

Aucune attente de l'OS ne compte sur la lenteur du pont. [V pour les recherches faites, D pour la conclusion] Trois choses à garder :

- **`SWAP`** : `DISP_BASE` et `GFX_STAT[3]` changent au même cycle. Le noyau lit `DISP_BASE` d'abord, `GFX_STAT` ensuite (`gcache()`, `OS/os/gpu.c:403-421`). Si les deux passent par des domaines d'horloge différents, l'ordre doit rester le même.
- Les écritures postées vers le GPU restent dans l'ordre.
- Les bus actuels abandonnent après 1 023 cycles (40 µs) et rendent 0. Sans pont, ce filet disparaît : un bloc qui ne répond pas bloque le CPU.

### 4.4 Taille mémoire

`BANK0` et `BANK1` font 9 bits, les adresses du GPU 22 bits. Donner plus de mémoire ne casse rien, mais l'OS ne la verra pas. [V]

### 4.5 Fréquence d'image

Comptés **en images**, donc liés aux 60 Hz : [V]

| Quoi | Où |
|---|---|
| répétition des touches : 24 images puis 2 | `OS/os/entrees.c:382` |
| écran d'arrêt : 59 images | `OS/os/noyau.c` |
| vitesse des GIF et des anciens IMV sans son | `OS/apps/medias.c:379-390` |

Lune, Vague, les jeux et les répétitions du Terminal utilisent les millisecondes. [V] Il faut donc garder 720p à 60 Hz (74,25 MHz).

---

## 5. Limites actuelles de l'OS (pour plus tard)

| Limite | Preuve | Coût logiciel pour la lever |
|---|---|---|
| Débit microSD, 663 Ko/s mesurés | SPI à 6,3 MHz ; la vidéo IMV3 est faite pour ce débit | nul si on accélère le SPI |
| CPU : la vidéo prend 50 à 63 % du temps | `OS/rapports/39_imv3.md` §8.4 | nul, mais refaire les diviseurs du §4.1 |
| 8 192 mots de code par programme | `EDIT.IRX` 8 047, `DEBUG.IRX` 7 994, `FICHIERS.IRX` 7 921, `VIDEO.IRX` 7 812 ; déjà contourné par `.BK2` à `.BK4` | élevé : ce sont les fenêtres d'adresses |
| RAM du noyau : 23 803 mots pris sur 27 648 | construit dans la copie ; 3 837 mots de pile jamais touchés sur la carte | moyen |
| 16 programmes, 14 banques en plus chacun | `OS/os/noyau.c` | faible : les banques 320 à 503 sont libres |
| 512 banques | `BANK` sur 9 bits | moyen : moniteur, noyau, débogueur |

---

## 6. Les outils comme référence

| Outil | Sert de référence pour | Limite |
|---|---|---|
| `im1rapide.c` et `im1emu.py` | résultats exacts du CPU et des caches | une image = 420 000 cycles **en dur** (`im1rapide.c:20`, `:95`), donc 25,2 MHz seulement |
| `gfx_model.py`, `gfx_card.py` | image du GPU au pixel près | compte trop peu de temps pour les `BLIT` (environ 1,5 fois) |
| `im1fenetre.py` | essai à la main | idem |
| `OS/outils/emu.c` | compilateur | pas de moniteur, pas d'image |
| bancs Verilog `tb_*.v` | cœur, caches, GPU | utilisables avec un autre contrôleur mémoire : c'est ce que j'ai fait |

- **Réglages déjà prévus** : `cache_miss` (coût d'une ligne absente), `clk_hz`, `sdram_wait`. Pour 50 MHz, il faudrait aussi sortir les 420 000 cycles du code. [V]
- **Quelle copie d'IM-1 ?** `OS` prend `IM1_DIR`, par défaut `OS/build/im1k` : une copie **figée et ancienne** (vieux `im1_ref.v`, vieux moniteur), dont les émulateurs sont à jour. Pour émuler la vraie machine il faut `IRC/build/v2_lignev/im1k_v2` avec `IM1_CARTE=v2lv`. Cette copie est elle aussi hors git. [V]
- `OS/tests/os/carte.py` et `OS/os/faire.sh` ont des chemins `IM-1-irchystem` en dur. [V]

**État validé**

| Sur les vraies cartes | En émulateur ou simulation seulement |
|---|---|
| noyau 0x0F03 puis 0x0F04, 3 séries d'essais, vidéo IMV3 (29/12) | GIF 65 536 couleurs |
| modeleur 512 faces, VOIR, Terminal, éditeur, débogueur (29/12) | GPU en 480p |
| cœur rapide, `PAIRA`, `PAIRES`, `SDRAMTST`, `cc` (23/12) | durée de `VITESSE.IMX` (jamais renvoyée) |
| `gfx_cube`, `gfx_tex`, `gfx_v2` (22/12) | tout ce qui touche à la Mega 138K |

Sources : `OS/rapports/fiche_essai_os_complet.md`, `fiche_essai_paquet2.md`, `IRC/build/irchystem/fiche_cpu_rapide.md`, `GFX/rapports/18_carte_graphique_v2.md`.

---

## 7. Validation sur la nouvelle carte

Règle : ne pas passer à la ligne suivante tant que la précédente n'est pas juste. Les `.IMX` du CPU sont dans `IRC/build/irchystem/`.

| # | Ce qu'on vérifie | Programme | Attendu |
|---|---|---|---|
| 1 | CPU, BSRAM, UART | moniteur par l'UART | bannière, `H` |
| 2 | Texte par le GPU, 720p | le même à l'écran | bannière lisible |
| 3 | microSD | `LS` | la liste des fichiers |
| 4 | Pas d'écriture perdue en BSRAM | `IM1/exemples/fs_diag15.asm` | `n=0000` à chaque passe ; à refaire **après chaque synthèse** |
| 5 | Mémoire du CPU | `SDRAMTST.IMX` | 0 erreur. 8 711 ms sur les Nano : la durée changera |
| 6 | Lignes de cache | `LIGNES.IMX` | `LIGNES : OK` (le piège du §4.2) |
| 7 | Code en mémoire externe | `CODESDR.IMX` | `RESULTAT : OK` |
| 8 | Écritures enchaînées | `PAIRA.IMX`, `PAIRES.IMX` | compteurs à 0000 |
| 9 | Vitesse | `VITESSE.IMX` | 59, 13 et 15 ms à 25,2 MHz |
| 10 | Mémoire du GPU | `gfx_sdram.asm` | `RESULTAT : OK` |
| 11 | Affichage F16 | `gfx_img.asm` | pas de ligne fausse, `GFX_STAT[11]` = 0 |
| 12 | Moteur 2D et 3D | `gfx_2d.asm`, `gfx_cube.asm`, `gfx_tex.asm` | `RESULTAT : OK` |
| 13 | v2, puis LINE_V | `GFX_V2.IMX`, `gfx_fil.asm` | `RESULTAT : OK` |
| 14 | Son (la file se vide) | `TONE.IMX` | son, ou au moins `AUD_STAT` qui descend |
| 15 | Clavier, souris | `CLAVIER.IMX`, `SOURIS.IMX` | touches et pointeur |
| 16 | L'OS | démarrage automatique | le bureau et ses 5 programmes |
| 17 | L'OS en entier | `fiche_essai_os_complet.md`, séries A, B, C | comme le 29/12 |
| 18 | Le plus dur | `fiche_essai_paquet2.md`, lignes 9 et 10 | film fluide avec Lune, Vague et Horloge |

- Les lignes 1 à 14 et 16 se font **sans clavier ni souris** : moniteur par l'UART, puis démarrage automatique. [D]
- `gfx_link_test.asm` et `link_test.asm` testent les ponts : ils n'ont plus de sens si les ponts disparaissent. [D]
- Toujours essayer sur une **copie** de la microSD, avec une sauvegarde.

---

## 8. Questions que seul l'utilisateur peut trancher

1. **Les sources v2 + LINE_V peuvent-elles entrer dans le dépôt `IM-1-TangMega` ?** La décision du 22/12 était de ne pas les commiter.
   - Oui (conseillé) : une seule source, sauvegardée.
   - Non : copie locale non suivie ; si le dossier `build/` est effacé, il ne reste que les bitstreams et le patch, au même endroit.
2. **Garder le CPU à 25,2 MHz pour le premier portage ?**
   - Oui (conseillé) : rien à changer dans l'OS ni le moniteur.
   - 50 MHz ou plus : diviseurs SD à refaire, 5 attentes à corriger, émulateur à adapter.
3. **La microSD de la nouvelle carte : copie de l'actuelle, ou la même ?** Il faut une SDHC ou SDXC en FAT32. Une copie permet de garder les trois Nano en état de marche pour comparer.
4. **Un ampli I2S sera-t-il branché ?** Sinon le bloc son tourne à vide : vidéos et musique avancent, sans son.

---

## 9. Pas vérifié

- Rien n'a tourné sur la Tang Mega 138K.
- La latence réelle de la DDR3 avec l'IP Gowin : voir l'agent `memoire`.
- La vitesse du GPU avec cette latence, et l'affichage 720p en même temps que les dessins.
- Le débit des écritures du CPU vers la DDR3 : l'émulateur l'a gardé constant.
- La limite de 400 kHz de la norme SD vient des commentaires d'IM-1 et de mes connaissances, pas d'un document relu ici.
