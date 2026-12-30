# Mémoire : de deux SDRAM à une DDR3 commune (Tang Mega 138K)

Trois niveaux de certitude : **VÉRIFIÉ** (avec la preuve), **DÉDUIT** (calcul ou raisonnement), **NON VÉRIFIÉ**.
`$T` = `prototypes/3_memoire`. Rien n'a été modifié dans `~/Documents`, rien n'a été chargé sur la carte.
« Cycle IP » = période de `clk_out` de l'IP, 10 ns à 100 MHz.

## 1. Ce qu'il faut retenir

1. **L'IP DDR3 de Gowin marche avec la version Education installée** (IDE 1.9.11.03, IP 5.9), pour notre puce en version C : synthèse, placement, routage et bitstream faits, sans refus de licence. VÉRIFIÉ sur l'outil, NON VÉRIFIÉ sur la carte.
2. **Un seul réglage convient aux deux puces possibles** (2 Gbit ou 4 Gbit) : pas besoin de décoller le radiateur (§4).
3. **CPU et GPU se branchent sur une DDR3 commune sans changer une ligne de leur logique** : on remplace seulement `im1r_sdram` et `im1gfx_sdram` par deux adaptateurs qui gardent les mêmes ports, plus un arbitre. Prototype écrit ; images et données exactes en simulation (§5, §6).
4. **La DDR3 n'est pas « forcément une amélioration »** : débit environ 10 fois plus grand, mais chaque accès isolé attend plus longtemps. Avec l'adaptateur simple, le GPU perd 0 à 17 % et le CPU 22 à 24 % sur des données dispersées, pour une latence supposée de 300 ns. Le gain demandé viendra du cache et du regroupement étudiés par l'agent « trafic » (§7).
5. **L'arbitre ne doit pas donner la priorité absolue au CPU** : mon premier essai a donné une image 720p fausse sous forte charge (§6.3).

## 2. Besoins réels, lus dans le code (VÉRIFIÉ)

| | CPU `im1r_sdram` | GPU `im1gfx_sdram` |
|---|---|---|
| Fichier | `/Users/shikosu/Documents/IM-1/im1_ref.v` l.2104-2405, instance l.3403 | `sdram_gfx.v` (identique en v1 et en v2 + LINE_V), instance `gfx_ref.v` l.1035-1050 |
| Horloge | 25,2 MHz | 74,25 MHz (repli 54) |
| Taille vue | 8 Mo, mots de 16 bits | 8 Mo, mots de 32 bits |
| Demande | une à la fois : mot de 16 bits ou ligne de 16 octets, mot voulu d'abord | rafale de 1 à 256 mots, 4 clients, n + 5 cycles |
| Fin d'accès | poignée de main `busy` / `ln_fin` : supporte une attente variable | `c_ack`, `c_rvalid` : supporte aussi une attente variable |
| Durée d'origine | ligne : 8 cycles de `busy` ; écriture : 4 | – |

- **Total utilisé : 16 Mo**, sur 512 Mo ou 1 Go. La capacité ne pose aucun problème.
- Balayage 720p : 2560 octets par ligne de 22,2 µs, soit 110,6 Mo/s en moyenne (DÉDUIT) : 3,5 % de la DDR3. `im1gfx_fetch` a 2 lignes d'avance ; il a au pire 13,1 µs pour recevoir une ligne (DÉDUIT).
- Trois pièges de comportement, à respecter dans l'adaptateur :
  - **`ln_fin`** : le groupe demandé par le CPU doit arriver en premier, sinon une donnée se perd (VÉRIFIÉ par l'agent OS : 4 bancs sur 9 en échec dans le cas contraire).
  - **Règle R** (`tri_gfx.v` l.895-897) : ne jamais demander une donnée d'écriture à un client GPU avant d'avoir rendu toutes ses lectures.
  - **Démarrage** : ni l'OS ni le moniteur ne regardent si la mémoire est prête. Un accès fait trop tôt doit attendre, pas être perdu.

## 3. Options comparées

| Option | Ce que ça donne | Verdict |
|---|---|---|
| **A. DDR3 + IP Gowin** | 32 bits à 800 Mbit/s = 3,2 Go/s crête ; ≈ 2900 LUT, 5300 registres, 32 BSRAM placées | **Recommandée** (décision de l'utilisateur déjà prise) |
| B. Contrôleur ouvert | [quickddr3](https://github.com/nand2mario/quickddr3) (source secondaire, Apache-2.0) : synthèse réussie pour la version C, 2645 LUT, 0 BSRAM ; mais le rapport n'analyse pas son horloge à 100 MHz, donc fréquence NON VÉRIFIÉE | Repli si l'IP refuse de marcher |
| C. Module SDRAM externe | Garde les contrôleurs actuels ; il faut l'acheter et il occupe les connecteurs | Repli du repli |
| D. Tout en BSRAM | 340 blocs au total ; un écran 720p 16 bits en demande ≈ 900 (DÉDUIT) | Impossible |
| E. DDR3 + BSRAM | DDR3 pour les 16 Mo ; BSRAM pour le tampon vidéo existant, la RAM basse du CPU et un cache GPU | **C'est le montage visé** |

Avantage gratuit de E : la RAM basse du CPU est déjà en BSRAM, donc le moniteur série démarre même si la DDR3 ne marche pas, ce qui aide au diagnostic (DÉDUIT).

## 4. La puce DDR3 : un réglage unique

**Puces possibles** (schémas Sipeed) : SOM 30354 = 2 × H5TQ4G63EFR-RDC (4 Gbit) ; SOM 30351/30353 = 2 × MT41J128M16JT-125 (2 Gbit). « v3740 » n'apparaît dans aucun schéma trouvé. Les deux puces partagent commandes et adresses : c'est un seul bus de 32 bits. Le brochage DDR3 est identique dans les 3 sources comparées (VÉRIFIÉ).

| Paramètre | Valeur conseillée | Pourquoi elle va aux deux puces |
|---|---|---|
| Lignes / colonnes / banques | 15 / 10 / 8 | Même nombre de colonnes et de banques. Sur la 2 Gbit x16, la bille A14 (T7) est **non connectée** : la piloter est sans effet (fiche Micron p.2 et p.17) |
| Adresses utilisées | bits de ligne A9 à A14 laissés à 0 | 16 Mo tiennent dans 512 lignes : la vraie taille n'a plus d'importance |
| tRFC (rafraîchissement) | 260 ns, ou 350 par prudence | 160 pour 2 Gbit, 260 pour 4 Gbit (Micron p.75). Trop long est permis. Coût 3,3 % ou 4,5 % du temps (DÉDUIT) |
| tFAW / tRRD | 50 ns / 10 ns ou 4 CK | Le plus lent des deux (Micron p.74) |
| CL / CWL | 6 / 5 | Permis par toutes les catégories de vitesse entre 2,5 et 3,3 ns (Micron p.67-71, Hynix p.27-32) |
| tRCD, tRP / tRAS / tRC | 15 / 37,5 / 52,5 ns | Valeurs DDR3-800E, les plus lentes (Hynix p.27) |

La fiche Hynix lue est celle de la révision A de la même puce, pas la révision E : NON VÉRIFIÉ pour la E.

- **L'IP accepte-t-elle ces réglages ? Oui.** Tous les délais sont des entiers libres dans l'IP. Trois variantes synthétisées avec ces valeurs (§5.1).
- **Fréquence : commencer à 400 MHz (800 Mbit/s).** C'est le maximum de l'IP pour cette puce ([IPUG281-2.6E](https://cdn.gowinsemi.com.cn/IPUG281E.pdf), p.5) et la seule configuration publiée par Sipeed pour cette carte.
- **Repli : 333 MHz** (3,0 ns, dans la norme). Ne pas descendre à 297 MHz : 3,367 ns dépasse la limite de 3,3 ns.

**Trouver la vraie taille sans voir la puce** : pour k = 14, 13, 12 :
1. écrire 0xA5A0 à la ligne 0 ;
2. écrire une autre valeur à la ligne 2^k ;
3. relire la ligne 0. Si elle a changé, la puce ignore ce bit d'adresse : elle est plus petite.

À faire séparément sur chaque moitié du bus, une par puce. Résultat attendu : repliement à k = 14 → 2 Gbit ; aucun repliement → 4 Gbit ou plus. Banc écrit (`$T/sim_ip/tb3.v`), **pas exécuté jusqu'au bout**.

## 5. L'IP Gowin : ce qui est mesuré

### 5.1 Synthèse (VÉRIFIÉ, `GW5AST-LV138PG484AC1/I0`, version C)

| Variante | Fréquence max de `clk_out` | Demandée |
|---|---|---|
| 32 bits, 400 MHz, 15 lignes, tRFC 260 ns | 117,5 MHz | 100 |
| 32 bits, 400 MHz, 14 lignes | 112,5 MHz | 100 |
| 16 bits, 400 MHz | 110,7 MHz | 100 |
| 32 bits, 333 MHz, délais les plus lents | 123,1 MHz | 83,3 |

Aucune violation de délai. Un avertissement PR1014 (horloge de 50 MHz passée par le routage ordinaire).

### 5.2 Données pour l'agent « trafic »

| Demande | Valeur | Certitude |
|---|---|---|
| Largeur utilisateur | 256 bits = 32 octets par commande (bus 32 bits) | VÉRIFIÉ (IP générée) |
| Horloge utilisateur | 100 MHz (mémoire à 400) ; 83,3 (à 333) | VÉRIFIÉ |
| Débit crête | 3,2 Go/s, une commande par cycle | DÉDUIT |
| Débit soutenu annoncé | 90 % de la crête | Guide p.5, NON VÉRIFIÉ ici |
| Ordre des réponses | **strictement l'ordre des commandes** | Guide fig. 4-17, p.17 |
| Écriture partielle | masque de 32 bits, 1 = octet non écrit | Guide p.24-25 |
| Donnée d'écriture | 1 cycle avant, pendant ou 1 cycle après la commande | Guide p.13 |
| Rafraîchissement | automatique et prioritaire ; ferme toutes les pages ; tous les 7,8 µs | Guide |
| Demandes en vol | pas de nombre publié ; il faut suivre `cmd_ready` | voir ci-dessous |
| Latence de lecture | **non chiffrée par Gowin** | voir ci-dessous |

**La latence réelle n'est PAS mesurée.** Ce que j'ai essayé : simuler l'IP après placement-routage devant un modèle de puce DDR3. L'IP s'initialise, règle ses écritures, écrit correctement son motif de test, puis son réglage de lecture ne converge pas. La cause exacte n'est pas établie ; la plus probable : la primitive `DQS` est une coquille vide dans la bibliothèque de simulation Arora V fournie par Gowin ; j'ai dû la remplacer par celle d'une autre famille (GW2A). Mon modèle de puce peut aussi être en faute. Cet échec ne dit rien du comportement sur la vraie carte. Un chiffre obtenu ainsi n'aurait pas été fiable. La mesure se fera sur la carte (étape 1).

Donc page ouverte, page fermée, sens inversé et rafraîchissement ne sont connus que par la part de la puce, calculée d'après les fiches :

| Cas | Part de la puce seule | Certitude |
|---|---|---|
| Page ouverte | CL 15 ns + 10 ns de données = 2,5 cycles IP | DÉDUIT |
| Page fermée | + 15 ns (tRCD) = 4 cycles | DÉDUIT |
| Autre ligne de la même banque | + 15 ns (tRP) = 5,5 cycles ; au moins 52,5 ns entre deux ouvertures | DÉDUIT |
| Pendant un rafraîchissement | + 260 à 350 ns, tous les 7,8 µs | DÉDUIT |
| Écriture puis lecture (sens inversé) | tWTR en plus | NON CHIFFRÉ |
| **Traversée de l'IP elle-même** | s'ajoute à tout ce qui précède, sans doute la plus grosse part | **INCONNUE** |

- **Mes bancs supposent 30 cycles IP (300 ns) + 12 si la ligne est fermée.** C'est une hypothèse, pas une mesure. Le tableau de sensibilité (§6.1) montre l'effet de 15 à 60.
- Ce que l'adaptateur, lui, permet : 8 rafales GPU et 64 paquets de 32 octets en vol ; l'arbitre s'arrête à 56 lectures en vol au total (VÉRIFIÉ, code).
- Débit réel mesuré par un tiers sur une carte proche (138K en version B, 16 bits, contrôleur quickddr3) : 1509 Mo/s en suite, soit 94 % de la crête ; plus de 515 Mo/s annoncés en accès dispersés sur 8 banques. [Source secondaire](https://github.com/nand2mario/quickddr3).

### 5.3 Branchements imposés par l'IP
- `memory_clk` doit venir de la sortie 2 de la PLL, avec `pll_stop` relié à sa validation. Module d'initialisation de PLL de Sipeed : ≈ 14 ms au démarrage.
- **Ces horloges s'ajoutent à celles du GPU et de la vidéo** : à compter dans le budget de PLL de l'agent « primitives ».

## 6. Architecture proposée

```
CPU 25,2 MHz ── cpu_port ──FIFO──┐
                                 ├── mem_arb (100 MHz) ── IP Gowin ── DDR3 32 bits
GPU 74,25 MHz ─ gpu_port ──FIFO──┘
```

- **On coupe exactement à `im1r_sdram` et `im1gfx_sdram`** : mêmes ports, même ordre des accès. CPU et GPU gardent leurs horloges ; des FIFO asynchrones font le passage.
- `cpu_port` : 4 tampons de 32 octets, paquet suivant demandé d'avance, écritures postées, mot voulu d'abord.
- `gpu_port` : même arbitre à 4 clients qu'aujourd'hui, regroupement en paquets de 32 octets, 8 rafales de lecture en vol, règle R respectée.
- `mem_arb` : CPU et GPU dans deux moitiés séparées de la mémoire. Priorité bornée : après un paquet CPU, le GPU peut en passer 3.
- `init_done` = fin de calibration de l'IP ; avant, les accès attendent.

Fichiers : `$T/gfxsim/adapt_gfx.v`, `$T/cpusim/adapt_cpu.v`. Ce sont des prototypes de recherche, pas du code à livrer tel quel.

### 6.1 GPU (v2 + LINE_V), images comparées mot pour mot (VÉRIFIÉ en simulation, modèle d'IP à latence supposée)

| Banc | Occupation d'origine | Avec DDR3 | Rapport |
|---|---|---|---|
| `tb_ggeo` (3D) | 267 870 | 313 116 | **× 1,17** |
| `tb_gtri_z` (triangles avec Z, balayage actif) | 468 649 | 516 028 | **× 1,10** |
| `tb_g2d` | 751 823 | 792 835 | **× 1,05** |
| `tb_glignev` | 323 138 | 320 184 | **× 0,99** |

Les quatre bancs sont OK avec la version finale de l'adaptateur. Unité : cycles de 74,25 MHz où le moteur est occupé (plus petit = plus rapide).

Effet de la latence, qui est l'inconnue principale :

| Latence supposée (cycles IP) | `tb_ggeo` | `tb_gtri_z` | CPU, données dispersées (`dcache_alea1`) |
|---|---|---|---|
| 15 | × 1,07 | × 0,96 | + 15 % |
| **30 (hypothèse)** | **× 1,17** | **× 1,10** | **+ 24 %** |
| 45 | × 1,27 | × 1,23 | + 31 % |
| 60 | × 1,37 | × 1,35 | + 40 % |

### 6.2 CPU (VÉRIFIÉ en simulation, même modèle)

| Cas | Durée d'origine | DDR3, GPU au repos | DDR3, GPU chargé |
|---|---|---|---|
| Programme en SDRAM (`sdram_alea1/2/3`) | 3146 / 4986 / 2768 | 3088 / 4902 / 2735 (−1 à −2 %) | identique |
| Deux banques alternées (`sdram_bank`) | 853 | 895 (+5 %) | 895 |
| Données dispersées (`dcache_alea1/2/x`) | 4759 / 5263 / 5162 | 5885 / 6490 / 6288 (**+22 à +24 %**) | 6414 / 7019 / 6616 (**+28 à +35 %**) |

- Durées en cycles de 25,2 MHz, de la fin d'initialisation à l'arrêt du programme ; 11 scénarios passés, dont 7 résumés ici.
- Une écriture n'occupe plus le CPU que 1 cycle au lieu de 4. Une ligne absente en coûte jusqu'à 35 au lieu de 10 (44 au pire avec le GPU chargé).
- Toutes les données lues sont justes dans les 11 scénarios.
- **À savoir** : les 3 bancs `dcache_alea*` affichent quand même « ECHEC ». Leur seule erreur est « des rafraîchissements ont eu lieu » : ils comptent les commandes reçues par l'ancienne puce SDRAM, qui n'existe plus ici. Ce contrôle sera à adapter.
- Le portage est donc **identique pour le logiciel, pas au cycle près**.

### 6.3 Vidéo 720p sous charge

Banc `tb_gimg720` avec une charge CPU volontairement extrême : un accès aléatoire toutes les 12 périodes de 100 MHz, chacun ouvrant une nouvelle ligne DDR3, ce qui prend à lui seul presque tout le temps de la mémoire dans le modèle.

- **Priorité absolue au CPU : ÉCHEC**, 918 581 pixels faux sur 921 600, 1 ligne signalée en retard, attente maximale du balayage 1561 cycles (21 µs pour 13,1 permis). VÉRIFIÉ.
- **Priorité bornée : image exacte**, 921 600 pixels sur 921 600, 0 ligne en retard, attente maximale 124 cycles (1,7 µs). VÉRIFIÉ, avec une version antérieure de deux petites retouches (la finale ajoute 1 cycle IP de latence). Banc 720p à rejouer avec la version finale.
- Le banc garde une erreur : la fenêtre 0xE000 attend 217 cycles du bus pour un plafond de 195. Ce plafond venait de l'ancienne SDRAM ; les données lues sont justes. À revoir avec une charge réaliste.

### 6.4 Synthèse de l'ensemble (CPU + GPU + arbitre + IP)

- Adaptateurs et arbitre seuls : ≈ 4150 LUT, 210 ALU, 2150 registres, 416 blocs SSRAM, 0 BSRAM. Ensemble avec l'IP : 8 % de la logique, 32 BSRAM sur 340 (VÉRIFIÉ).
- Première version : domaine GPU à 64,4 MHz pour 74,25 demandés, trop lente. Trois calculs mis derrière des registres.
- **Version finale : tous les délais sont tenus** (VÉRIFIÉ) : GPU 92,6 MHz pour 74,25 ; CPU 66,3 pour 25,2 ; IP 100,6 pour 100. Cet essai contient l'IP, les adaptateurs et l'arbitre, **pas** le CPU ni le GPU. La marge côté IP est presque nulle : c'est un point à surveiller quand la puce sera pleine.

## 7. La DDR3 comme gain

- **Gain sûr** : débit (3,2 Go/s contre 0,3 pour le GPU) et capacité.
- **Perte probable sans cache** : le moteur 3D attend chaque petite lecture de Z ou de texture. Même à 15 cycles IP, `tb_ggeo` perd encore 7 % (§6.1).
- **Accepter plus de lectures en vol n'aide presque pas** (VÉRIFIÉ) : une seule rafale en vol par client donne 320 074 sur `tb_ggeo` et 511 921 sur `tb_gtri_z`, contre 313 116 et 516 028 avec plusieurs. Le moteur ne demande pas assez tôt pour en profiter.
- **Le moins risqué, dans l'ordre** :
  1. l'adaptateur ci-dessus, sans autre changement ;
  2. un petit cache ou des tampons de Z et de texture en BSRAM devant `gpu_port` : c'est le travail de l'agent « trafic » ;
  3. seulement ensuite, changer le moteur pour qu'il demande plus tôt.
- Toute écriture du CPU dans la mémoire GPU passe par la fenêtre, donc par `gpu_port` : un cache placé là reste cohérent (DÉDUIT).

## 8. Plan d'étapes, chacune testable seule

| Étape | Contenu | Réussite |
|---|---|---|
| 0 | Charger l'[essai DDR3 officiel de Sipeed](https://github.com/sipeed/TangMega-138K-example/tree/main/ddr_memory/ddr_memory_test_uart), bitstream « Ver.C » déjà fait | « DDR3 TEST OKAY! » sur l'UART à 115200 |
| 1 | **Auto-test maison** sur l'IP, dans l'esprit de `sdt_top.v` : écrire/relire 16 Mo, masques, taille par repliement, **latence mesurée en cycles**, LED + UART | 0 erreur pendant 1 h ; sinon ODT, puis 333 MHz |
| 2 | Arbitre, deux auto-tests simultanés et une image 720p lue en DDR3 | Aucune ligne en retard, 0 erreur |
| 3 | GPU branché par `gpu_port` | Bancs de l'IM-1, puis programmes de démonstration du GPU |
| 4 | CPU branché par `cpu_port` | Moniteur, puis programmes en SDRAM |
| 5 | Irchystem | Bureau comme sur les Nano |

La mesure de latence de l'étape 1 est la plus importante : elle fixe la taille utile du cache GPU.

## 9. Risques

| Risque | Parade |
|---|---|
| L'IP ne calibre pas sur la carte | L'étape 0 le dit avant d'écrire du code ; puis ODT, 333 MHz, version plus récente de l'IP, quickddr3 |
| Latence réelle plus grande que celle supposée | Mesure à l'étape 1 ; cache plus grand, demandes faites plus tôt par le moteur |
| Horloge de l'IP avec peu de marge (100,6 MHz pour 100 avec les adaptateurs) dans une puce plus remplie | Contraindre tôt, registres dans `mem_arb`, repli à 333 MHz (83,3 MHz côté utilisateur) |
| Ligne vidéo en retard sous charge | Priorité bornée ; garder `late_flag` lisible par le logiciel |

## 10. Sources

- Gowin, [IPUG281-2.6E, DDR3 Memory Interface](https://cdn.gowinsemi.com.cn/IPUG281E.pdf) ; copie `$T/web/ipug/IPUG281E.pdf`.
- Gowin UG304, primitives d'entrée/sortie : dossier de documentation de l'IDE installé.
- Fiches Micron 2 Gbit DDR3 (Rev. R) et Hynix H5TQ4G63AFR (Rev. 1.0) : `$T/web/ds/`.
- Sipeed, [TangMega-138K-example](https://github.com/sipeed/TangMega-138K-example) ; schémas des SOM 30353 et 30354.
- Source secondaire : [quickddr3](https://github.com/nand2mario/quickddr3).
- Agent OS : `prototypes/5_os/rapport.md`.
