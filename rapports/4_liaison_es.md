# Liaison CPU / E/S / GPU : comment fusionner les trois cartes dans la Tang Mega 138K

Agent 4 (liaison et E/S), 30 décembre 2026. Rien n'a été écrit dans `~/Documents`, aucune carte touchée.

Niveaux : **[V]** vérifié (fichier:ligne, sortie d'outil, essai), **[D]** déduit, **[N]** non vérifié.
Abréviations : `IM1` = `/Users/shikosu/Documents/IM-1` (commit d52ec27) ; `GFX` = `/Users/shikosu/Documents/IM-1-gfx` (commit 7137bbd) ; `V2LV` = `/Users/shikosu/Documents/IM-1-irchystem/build/v2_lignev` ; `T` = `prototypes/4_liaison_es` (mes essais).

## 0. Conclusions

1. **La stratégie (a) « trois cartes dans une puce » marche en simulation** : un sommet unique de 119 lignes, sans tri-état, relie les trois cœurs inchangés. Le programme de liaison, le moniteur, le clavier USB, l'UART et l'écran du GPU passent. [V]
2. **Tout tient largement dans la puce** : 18 % de la logique, 26 % des BSRAM, 7 % des DSP pour les trois cœurs ensemble, sans la mémoire externe. [V]
3. **Je recommande (a) d'abord, (b) ensuite.** (a) garde le code des trois cartes tel quel, donc aussi leurs bancs. (b) est un changement local, déjà prototypé : même programme de liaison et même moniteur, résultats justes. [V]
4. **Gain de (b), mesuré** : une boucle réaliste d'écriture vers le GPU passe de 12 à 8 cycles par mot (×1,5), une attente clavier de 16 à 8 (×2). [V]
5. **(b) contient un vrai piège** : `SW DSK_PTR` suivi de `LW DSK_DATA` n'est juste aujourd'hui que parce que le bus est lent. Sans précaution, 63 mots sur 64 sont faux ; avec un cycle de garde, 0. [V]
6. **Le plan B (Nano 20K gardée pour l'USB) tient en un paramètre du sommet**, avec la carte E/S inchangée : essayé en simulation (§ 5.2). [V]
7. **UART et son : prendre ceux de `im1r_core` dans tous les cas** (`REMOTE_MASK = 16'h0309`). Ce sont les mêmes modules que ceux de la carte E/S, au nom près (§ 5.1). [V]
8. **Le bon GPU (v2 + LINE_V) n'est dans aucun commit.** Il existe seulement dans un dossier `build/` ignoré par git. C'est la première chose à mettre en sécurité. [V]
9. **Le cœur du GPU à 74,25 MHz est juste en timing** quand les trois cœurs sont ensemble : selon l'essai, il passe ou il échoue (§ 3.1). [V]
10. **Aucun RTL ne se cache dans les autres branches** (irchystem, usb-natif, mp4-animation, im1-convert). [V]

## 1. Le protocole actuel

### 1.1 Fils
Bus partagé : `CLK` (25,2 MHz **inversée**), `RST_N`, `WE`, `AD[7:0]`. Fils propres à chaque carte : `REQ`, `ACK`, `RDY_N` (0 = prête). [V : `IM1/im1_ref.v:2637-2965`, `IM1/es/es_ref.v:103-185`, `IM1/gfx/gfx_ref.v:162`]

### 1.2 Phases

| | Carte E/S (`im1r_bridge` et `im1es_link`) | Carte graphique (`im1r_gbridge` et `im1gfx_link`) |
|---|---|---|
| Adresse | 1 octet (0xF0xx) | 2 octets |
| Écriture | REQ 3 cycles : adresse, octet haut, octet bas ; ACK 2 cycles | REQ 4 cycles ; ACK 2 cycles quand l'écriture est acceptée |
| CPU pendant l'écriture | **bloqué** | **libre** : FIFO de 8 écritures en attente ; bloqué seulement si elle est pleine |
| Lecture | REQ 1 cycle, silence, octet haut 2 cycles, octet bas 2 cycles, ACK pendant les 4 | REQ 2 cycles, même réponse ; part après toutes les écritures en attente |
| Délai maximum | 1 023 cycles (40 µs) | 1 023 cycles côté CPU ; la carte se tait d'elle-même après 768 |
| Carte absente ou muette | lit 0xFFFF, ou 0 pour les registres de `REMOTE_SAFE` (UART_STATUS : 0x0002) | lit 0x0000 ; écritures jetées |
| Priorité | passe d'abord | attend que le bus soit libre |

- Chaque accès est fait **une seule fois**, sans réessai : plusieurs lectures ont un effet (KBD_DATA, UART_DATA, AUD_STAT, SOU_ETAT, DSK_DATA). [V]
- Côté GPU, les mots passent ensuite par une FIFO asynchrone de 16 cases (25,2 vers 74,25 MHz), puis une FIFO de **1 024 mots de commandes**. Si celle-ci est pleine, le mot est **perdu** (GFX_LOST, GFX_STAT[10]), pas retardé. [V]
- `LINK_STAT` (0xF0F0) : [0] E/S prête, [1] délai E/S dépassé, [2] GPU prêt, [3] délai GPU dépassé ; [1] et [3] s'effacent à la lecture. [V]

### 1.3 Coût par accès (mesuré, `T/essai_a/tb_mega.v`, banc `tb_mega_cout`)

| Accès (instruction complète, en cycles de 25,2 MHz) | Bus actuel | (b) 16 bits synchrone |
|---|---|---|
| LW en RAM (référence) | 3,06 | 3,06 |
| LW registre E/S | 14,06 | **6,06** |
| SW registre E/S | 11,06 | **1,06** |
| LW registre GPU du domaine du bus (GFX_TEST) | 15,06 | **7,06** |
| LW registre GPU du cœur (GFX_STAT) | 19,06 à 19,19 | **11,25** |
| SW GPU, 64 de suite | 10,53 | **1,02** |
| LW fenêtre 0xE000 | 22,06 à 22,12 | **14,06** |
| SW fenêtre 0xE000, 64 de suite | 10,53 | **1,58** |

Recoupement : 14,06 − 3,06 = 11 cycles d'attente en lecture et 10 en écriture, soit les valeurs du rapport 15 §6.3. [V]

Boucles réalistes (`T/essai_a/boucles.asm`, 2 000 ou 500 tours) [V] :

| Cycles par tour | Bus actuel | (b) | Gain |
|---|---|---|---|
| Défilement d'écran (VRAM + miroir GPU) | 12,01 | 8,01 | ×1,5 |
| Copie RAM vers fenêtre GPU | 12,01 | 8,01 | ×1,5 |
| Relecture de la fenêtre GPU | 25,02 | 17,01 | ×1,5 |
| Attente d'une touche (KBD_STATUS) | 16,01 | 8,01 | ×2 |

Sur les boucles d'écriture, la limite devient alors le CPU lui-même.

### 1.4 Ce que le logiciel voit et ce dont il dépend
- `Irchystem/os/gpu.c` : vérifie `GFX_ID == 0x6F01` ; attend `GFX_STAT[8]` (auto-test fini) au plus 3 000 ms de `TIMER_MS` ; exige `(GFX_STAT & 0x230) == 0x30` (SDRAM prête, 720p, pas d'erreur) ; lit `GFX_STAT[12]` (LINE_V) et `GFX_CAPS >= 2` (v2). Il **compte lui-même** les places de la FIFO de commandes (`gplace()`) et ne relit `GFX_FREE` que si son compte ne suffit plus. [V]
- Donc : la FIFO doit garder **au moins 1 024 mots**, `GFX_FREE` doit rester exact, et une lecture doit rester derrière les écritures. [D]
- Les attentes sont en `TIMER_MS` ou `GFX_VFRAME`. Aucune en nombre de cycles du pont n'a été trouvée, ni dans le moniteur ni dans l'OS (recherche de texte, même résultat chez l'agent OS). [V pour la recherche, D pour la conclusion]

## 2. Les trois stratégies

| | (a) trois cartes dans une puce | (b) ponts 16 bits synchrones | (c) refonte profonde |
|---|---|---|---|
| Principe | cœurs intacts, bus de 8 bits en interne, `AD` = multiplexeur | registres et adresses inchangés, ponts remplacés | mémoire commune, bus large, CPU plus rapide |
| Taille du changement | 1 sommet de 119 lignes, 0 ligne dans les cœurs | 56 lignes de ponts, 24 lignes changées dans les 3 cœurs | la plus grande partie du CPU et du GPU |
| Vitesse | identique à aujourd'hui | ×1,5 à ×2 sur les boucles limitées par la liaison | non chiffrée |
| Vu du logiciel | **identique** | identique, sauf durées et compteurs d'erreurs | à redéfinir |
| Bancs gardés | 188 sur 265 sans rien changer (§ 6) | idem si le lien direct est un **paramètre** | presque tous à refaire |
| Risque | faible | faible à moyen (§ 2.3) | élevé |

**(c)** : à garder pour après un portage identique validé. Elle change le contrat du logiciel ou la structure mémoire, et retire la référence qui sert à trouver les erreurs.

### 2.1 Points d'attention
- **Tri-états** : les trois cœurs ont déjà `AD`, la SDRAM et l'USB en entrée / sortie / validation séparées ; les tri-états ne sont que dans les trois sommets de carte. [V : `im1_ref.v:2977`, `es_ref.v:188`, `gfx_ref.v:399`]
- **Noms de modules** : préfixes `im1r_`, `im1es_`, `im1gfx_`, donc pas de doublon, sauf `im1r_sdram` défini dans `im1_ref.v:2149` **et** `sdram/sdram_ctrl.v:31`. Ne pas compiler `sdram_ctrl.v` avec le reste. [V]
- **Horloges** : garder les domaines actuels, traités comme asynchrones : 25,2 MHz (CPU, pont, registres E/S, UART, son), 48 MHz (USB), 74,25 MHz cœur du GPU, 74,25 MHz pixel et 371,25 MHz série. Tout passer à 25,2 MHz ralentirait le moteur du GPU d'un facteur 3 et ne permet pas le 720p. [D]
- **Horloge du bus** : l'inversion et la prise sur front descendant servaient aux fils. En interne, `bus_clk = clk_sys` sans inversion passe tous les essais et supprime les chemins d'un demi-cycle. [V]
- **Resets** : un seul `lock` de PLL et un seul bouton ; chaque domaine garde sa synchronisation. Le filtre de `RST_N` du GPU et son chien de garde (mire si le bus meurt) deviennent inutiles mais ne gênent pas. [D]
- **Vidéo de la carte CPU** : `CPU_VIDEO = 0`. L'écran vient du GPU, dont la VRAM miroir est égale à celle du CPU (2 400 cases comparées). `im1r_vidlite` garde VID_FRAME. [V]
- **Paramètres obligatoires** : `CPU_RAPIDE = 1`, `CACHE_DONNEES = 1`, `CPU_VIDEO = 0`, `GFX_MASK = 0C00`, `GFX_MIRROR = 111`, `GFX_WIN = 1`, et `REMOTE_MASK` / `REMOTE_SAFE` du § 5.1. Attention : sans `CPU_RAPIDE`, c'est l'**ancien** cœur (`im1_ref.v:56-61`). [V]
- **Dépendance mémoire** : si la mémoire du GPU ne répond pas, le bus actuel rend 0 et met `LINK_STAT[3]` à 1 au lieu de se bloquer. C'est un bon filet pour la mise en route. Rien d'équivalent n'a été cherché pour la SDRAM du CPU. [D]

### 2.2 Ce que j'ai prototypé pour (b)
`T/essai_a/b/pont_direct.v` (deux petits ponts) et `T/essai_a/b/gen_b.py` (modifie des copies des trois cœurs). Le GPU garde sa FIFO asynchrone et ses registres ; seuls disparaissent les paquets d'octets.

### 2.3 Ce que (b) casse si on ne fait pas attention
1. **Latence cachée du tampon de clé USB** : `ram_q` suit `dptr` avec un cycle de retard (`es_ref.v`, `always @(posedge clk) ram_q <= sbuf[dptr]`). Essai `tb_ptr` : bus actuel 0 faute, (b) sans garde **63 mots faux sur 64**, (b) avec garde 0 faute. [V]
2. **Compteurs** `LINK_CNT` et `GFX_CNT` : l'original compte un accès avant de le servir. Ma première version donnait 1 de moins ; corrigé. [V]
3. **Filet de sécurité** : sans paquets, il n'y a plus de délai maximum. À remettre sur les lectures du GPU, sinon une mémoire muette fige le CPU. **Mon prototype ne l'a pas.** [V]
4. `LINK_STAT[1]` et `[3]`, `LINK_ERR` et `GFX_ERR` restent à 0 : les programmes `link_test.asm` et `gfx_link_test.asm`, qui provoquent des paquets mal formés, perdent leur objet. [D]

## 3. Essai réel de (a)

Fichiers : `T/essai_a/mega_a.v` (sommet), `tb_mega.v`, `tb_mega_mon.v`. CPU et E/S d'`IM1` d52ec27 ; SDRAM simulées par les modèles du dépôt.

| Essai en simulation | Résultat |
|---|---|
| Compilation du sommet unique | aucun avertissement |
| `gfx_link_sim.asm`, mêmes valeurs attendues que `tb_glink_sys` (202 paquets E/S, 223 GPU, fenêtre 0xE000) | OK |
| Même programme, 4 réglages (bus inversé ou non, prise sur front montant ou descendant) | OK × 4 |
| Même programme, 3 GPU : v2 + LINE_V, v2 seul (`GFX`), v1 + LINE_V (`IM1/gfx`) | OK × 3 |
| Moniteur + faux clavier USB + UART + GPU : invite, `w`/`r`, GFX_ID = 6F01, LINK_STAT = 0005, écran CPU = écran GPU | OK (bus inversé, et bus direct) |
| Deux conducteurs en même temps sur `AD` | jamais |
| Programme de liaison et moniteur avec (b) | OK |

**Ce qui casse avec (a) : rien dans les cœurs.** Seuls les trois sommets de carte sont à remplacer (PLL, tri-états, HDMI, broches).

**Limites** : dans le sommet unique, je n'ai pas essayé le second port USB, la clé USB, la microSD ni l'OS. Les cœurs étant identiques, leurs bancs d'origine restent la preuve. [D]

### 3.1 Synthèse et placement-routage des trois cœurs ensemble
Cible GW5AST-LV138PG484AC1/I0 version C, GPU v2 + LINE_V, 720p. Sans PLL, sans sérialiseurs HDMI, sans DDR3, broches laissées à l'outil : ces chiffres mesurent la place et les chemins internes, pas une carte prête. [V : `T/syn/*/impl/pnr/e.rpt.txt` et `e.tr`]

| `place_option 1` | (a) bus inversé | (a) bus direct | (b) | Puce |
|---|---|---|---|---|
| Logique | 24 762 | 24 740 | 24 209 | 138 240 (18 %) |
| Bascules | 14 512 | 14 455 | 13 956 | 138 240 (11 %) |
| BSRAM | 86 | 86 | 86 | 340 (26 %) |
| DSP | 19,5 | 19,5 | 19,5 | 298 (7 %) |
| `clk_sys` (25,2 MHz voulus) | 50,7 | 42,1 | 48,9 | |
| `clk_core` (74,25 voulus) | 75,1 | **65,9, échec** | 78,0 | |
| Pixel (74,25 voulus) | 100,3 | 104,6 | 98,8 | |
| USB (48 voulus) | 51,7 | 52,5 | 50,6 | |

(a) bus direct, autres placements, `clk_core` : `place_option 0` : **71,1, échec** ; `2` : **78,8** ; `3` : 74,3 (marge 0,009 ns).

- Les chemins fautifs sont **dans le GPU** (`u_tri` vers lui-même, `u_moteur` ou `u_sdram`), pas dans la liaison. La carte graphique seule donne 83,9 MHz chez l'agent primitives.
- La dispersion vient donc du placement. **Il faudra choisir le réglage qui passe, et le vérifier à chaque synthèse** ; `place_option 2` est le meilleur de mes essais. [D]

## 4. Branches et fusion du GPU

| Branche | Dernier commit | RTL absent de main ? |
|---|---|---|
| main (`IM1`) | d52ec27 | référence CPU et E/S |
| carte-graphique (`GFX`) | 7137bbd | **oui : moteur v2** (`tri_gfx.v` réécrit, `geo`, `moteur`, `gfx_ref`) |
| irchystem | 724d73f | non |
| usb-natif | 21a2779 | non |
| mp4-animation | 660c63e | non |
| im1-convert | a0de0f9 | non |

[V : `git diff` des .v, .vh, .cst, .sdc, .hex et moniteurs, dans mon clone]

- Base commune : **1d2c237** (21/12). 3 commits propres à carte-graphique (2b04f9b, 0898eae, 7137bbd), 43 à main. [V]
- Merge réel : **5 fichiers en conflit** : `geo_gfx.v` (3 blocs), `moteur_gfx.v` (9), `verif/gen_2d.py` (1), `outils/gfx_card.py` (3), `outils/gfx_model.py` (4). Les codes de commande ne se recouvrent pas (LINE_V = 0x1F ; v2 = 0x0A, 0x0B, 0x17, 0x18, 0x19, 0x1C). [V]
- **Cette fusion est déjà faite**, hors de git : `V2LV/lignev/gfx/` et le patch `V2LV/lignev_v2.patch` (13 fichiers, +3 210 / −39 lignes). Il s'applique proprement sur 7137bbd et redonne les sources de `lignev/gfx/`, sauf un commentaire de `tri_gfx.v`. `tb_glignev.v`, `gfx/run_gfx_tests.sh`, `gen_glignev.py`, `gfx_model.py` et `gfx_card.py` y sont identiques octet pour octet : ce sont bien les bancs à reprendre. [V : `T/controle_patch`] Son `RAPPORT.md` annonce 78 bancs et tests sans échec. [N : lu, pas refait en entier]
- `GFX/im1_ref.v` et `GFX/es/` sont **anciens** : ne prendre que `gfx/` et les outils du GPU là-bas. [V]
- **Arbre complet reconstitué** : main + carte-graphique + patch, 9 conflits, tous réglés en prenant la version du patch (`T/essai_patch`, commit local 8b7b169). **À rattraper à la main** : les 4 lignes de `gfx/run_gfx_tests.sh` qui lancent `test_anim_emu` (ajoutées par 420b93b). [V]
- **Échantillon relancé sur cet arbre : 17 tests sur 17 justes** (`T/echantillon.sh`) : `tb_glink`, `tb_glink_sys`, `tb_glignev`, `_ale`, `_stat`, `tb_gv2`, `_ale`, `tb_ggeo`, `tb_g2dfifo`, `tb_tassement`, `tb_cpu_rapide_dir`, et 6 tests d'émulateur (LINE_V, transparence, géométrie, 2D, animation, souris). La suite complète reste à passer. [V]

## 5. E/S : ce qui dépend de la Tang Nano 20K

| Élément | Aujourd'hui | Sur la Mega |
|---|---|---|
| Quartz 27 MHz | sert seulement à la LED 0, à la WS2812 et à l'entrée de la PLL 48 MHz [V] | entrée `clk27` du cœur reliée à `clk_sys` (essayé) ; 48 MHz par PLL depuis 50 MHz (réglage exact trouvé par l'agent primitives) |
| UART | 219 cycles à 25,2 MHz = 115 068 bauds (−0,1 %) [V] | inchangé si `clk_sys` reste à 25,2 MHz |
| `TIMER_MS` | `CLK_HZ = 25 200 000` [V] | idem |
| Son | 1 échantillon pour 1 600 cycles = 15 750 Hz [V] | cadence inchangée ; **format et commande d'ampli à changer** |
| Ampli | MAX98357A, I2S Philips, `pa_en` actif à 1 | PT8211 (justifié à droite), ampli **actif à 0** : agent carte § 5 |
| USB, 2 ports | 3,3 V bidirectionnel, 2 × 15 kΩ vers la masse, hôte à 48 MHz [V] | RTL inchangé ; un port déjà soudé, second à câbler : agent carte § 6 |
| Boutons | actifs à 1 | **actifs à 0** : inverser au sommet, tirage interne (agent carte § 7) |
| LED | 3 × 6 LED | seulement le PMOD de 8 LED |
| WS2812 | maintenue éteinte par `im1es_ws_off`, réglé pour 27 MHz | à recalculer pour la nouvelle horloge [D] |

- **Son** : la correction change `ws` dans `im1_ref.v` (section 7b). `tb_audio_ref` décode la trame actuelle : il devrait échouer. Je conseille un **paramètre** (format actuel par défaut, justifié à droite dans le sommet Mega) : bancs, `audio_es.v` généré et Nano de secours restent justes. [D]
- **LED** : le registre `LEDS` (0xF030) commande les 6 LED de la carte E/S (`REMOTE_MASK` contient F03x). [V] Proposition : LED 0-5 du PMOD = LED E/S, 6 = santé du CPU, 7 = santé du GPU.

### 5.1 UART et son : ceux de `im1r_core`
Le bit n de `REMOTE_MASK` envoie les registres 0xF0nx vers la carte E/S (`im1_ref.v:3199`). À 0, les registres locaux de `im1r_core` répondent.

| `REMOTE_MASK` | `REMOTE_SAFE` | UART, son | LED, boutons | Usage |
|---|---|---|---|---|
| 0399 | 0191 | carte E/S | carte E/S | machine actuelle |
| **0309** | **0101** | **im1r_core** | im1es_core | **défaut conseillé, E/S internes** |
| 0301 | 0101 | im1r_core | im1r_core | Nano gardée, LED et boutons sur la Mega |

- `im1r_uart` / `im1es_uart` et `im1r_audio` / `im1es_audio` ne diffèrent **que par le nom du module** (`diff`). Même horloge 25,2 MHz : débit, cadence, FIFO et drapeaux identiques. [V]
- **Pourquoi `im1r_core` aussi dans le cas par défaut** : une seule configuration à valider pour les deux plans, correction du PT8211 à un seul endroit, accès plus rapides (3 cycles au lieu de 14 par lecture). Les bancs `tb_audio_ref`, `tb_core_av_ref`, `tb_monitor_uart_ref` et `tb_send_ref` couvrent déjà ce chemin local. [V pour les faits]
- `REMOTE_SAFE` ne sert qu'aux registres distants (`im1_ref.v:3214-3229`) : laisser ses bits 4 et 7 à 1 serait sans effet ; 0101 est simplement cohérent. [V]
- `REMOTE_MASK[7] = 0` rallume la FIFO du son de la carte CPU (`im1_ref.v:3723`) : un bloc BSRAM. Celle de `im1es_core` reste, inutilisée. [V]
- Avec 0301, `0xF031` ne donne que S2 : le bit 0 (S1) **lit toujours 0** (`im1_ref.v`, lecture 8'h31). Dans les sources de l'OS (`os/`, `lib/`, `apps/`), `BUTTONS` est défini dans `lib/im1.h:31` mais je n'ai trouvé aucune utilisation. [V pour la recherche]

### 5.2 Plan B : garder une Tang Nano 20K pour l'USB
**Oui, un paramètre du sommet suffit** : `ES_INTERNE = 1` met `im1es_core` dans la Mega ; `ES_INTERNE = 0` sort le bus de `im1r_bridge` sur des broches. Prototype : `T/essai_a/planb/gen_planb.py`. La carte E/S et son bitstream ne changent pas. [V en simulation]

| Essai, avec le vrai `im1es_top` et un quartz séparé | Résultat |
|---|---|
| Programme de liaison, masque 0399, fils de 1, 6 et 12 ns | OK × 3, aucune collision sur `AD` |
| Nano absente, masque 0309 | invite à l'écran et sur l'UART de la Mega, CPU non bloqué, GPU prêt |
| Moniteur, clavier sur la Nano, UART sur la Mega, masque 0309 | OK (écran CPU = écran GPU compris) |
| Idem, masque 0301 | OK |
| Moniteur, E/S internes, masque 0309 | OK |
| Son local, masque 0309, relu par le récepteur I2S indépendant de `tb_aud.v` | OK : 128 + 2 800 échantillons justes, 1 600 cycles exactement entre trames (format actuel, pas encore PT8211) |

Ce que ça coûte :
- **14 signaux** : CLK, RST_N, WE, AD[7:0], REQ, ACK, RDY_N, plus au moins 3 ou 4 masses, dont une le long de CLK (rapport 15 §5.4). PMOD1 seul (8 signaux) ne suffit pas si PMOD0 porte les LED ; J13 convient (brochage : agent carte), mais prend la place d'un module SDRAM. [D]
- **Tri-état** : seulement `AD`, dans le sommet Mega, au bord de la puce. À l'intérieur, tout reste en multiplexeur. [V]
- **Horloge** : il faut revenir à `bus_clk` inversée et `BUS_RX_NEG = 1`, y compris pour le GPU interne qui partage le bus. Réglage essayé (§ 3). [V]
- **Tirages côté Mega** : `AD` haut, `ACK` bas, `RDY_N` haut (`im1_ref.cst`). Une Nano absente ou non configurée veut alors dire « pas prête ». Ceux de la Nano sont déjà dans son bitstream (`es_ref.cst`). [V]
- **Temps à revérifier sur la nouvelle puce** : Mega vers Nano, un demi-cycle (19,8 ns) pour sortie + fil + entrée ; retour, un cycle (39,7 ns) pour l'aller-retour. La simulation compte les fils, pas les retards des broches de la GW5AST : contraintes d'entrée et de sortie à écrire dans le `.sdc`. [D]
- **Électricité** : 3,3 V des deux côtés, masse commune, **ne jamais relier les 5 V**. Effet d'une carte alimentée et l'autre non : [N]. `RST_N` a déjà pris des parasites de son voisin `AD[0]` côté GPU (rapport 16 §28.6), et la carte E/S n'a pas de filtre : écarter ces deux fils. [D]
- **Vitesse** : celle d'aujourd'hui pour l'USB seulement. (b) reste possible pour le GPU. [D]

**microSD** : confirmé, elle reste sur la Mega dans les deux cas. Ses registres 0xF05x sont dans `im1r_core` (bit 5 à 0 dans les trois masques) et `im1es_core` n'a aucun port SD. [V]

## 6. Plan des bancs

La suite fusionnée compte **265 tests** (`outils/run_tests_par.py --liste` sur l'arbre fusionné). [V]

| Groupe | Nombre | Avec (a) | Avec (b) |
|---|---|---|---|
| Émulateur, assembleur, outils Python | 54 | tels quels | tels quels |
| Cœurs et modules (CPU, caches, vidéo, SD, USB hôte seul, GPU complet) | 134 | tels quels | tels quels **si** le lien direct est un paramètre : les bancs du GPU pilotent `im1gfx_core` par `im1r_gbridge` |
| Système CPU + carte E/S (`tb_kbd*`, `tb_aud*`, `tb_uart_*`, `tb_usb5/6/7/8`, `tb_souris*`…) | 63 | valables sur `im1es_top` d'origine, donc aussi pour le plan B ; à **doubler** sur le sommet unique | à passer sur le sommet unique |
| Ponts et fils (`tb_link`, `tb_link_sys`, `tb_link_absent`, `tb_glink`, `_absent`, `_timeout`) | 6 | tels quels | utiles seulement au plan B |
| Sommets Nano 20K (`tb_top_*`, `tb_glink_sys*`) | 8 | à remplacer par `tb_mega_*` | idem |

- **Méthode conseillée** : un seul module `mega_sys` (déjà écrit dans `T/essai_a/tb_mega.v`) qui cache le sommet, les SDRAM simulées et les horloges. Dans les 63 bancs système, il reste surtout à changer l'instanciation et les noms hiérarchiques. [D]
- **SDRAM** : les bancs qui branchent un modèle de puce SDRAM restent valables pour les contrôleurs d'origine. Si la DDR3 les remplace, il faut un modèle de plus (agent mémoire).
- **À ajouter** : `tb_ptr` (piège DSK_PTR), miroir VRAM CPU = GPU, second port USB et clé dans le sommet unique, plan B, démarrage de l'OS avec une image de carte SD.
- **Durée** (journaux de l'utilisateur, `IM-1-irchystem/build`) : 207 tests en 80 min avec 6 travailleurs (6,9 h cumulées) ; 250 tests en 145 min avec 2 travailleurs (4,4 h cumulées). Parmi les plus longs : `tb_g2d54`, `tb_gher480a/b`, `tb_gtri54`, `tb_gimg720`, `tb_gtri720`. [V]
- **Python** : il faut numpy, donc `IM1/.venv/bin/python3` ; le `python3` par défaut ne l'a pas. [V]
- `test_fenetre_emu` ouvre une fenêtre sur le Mac et demande `swiftc`.

## 7. Fichiers à copier dans IM-1-TangMega

### 7.1 Sources

| Quoi | Depuis | Commit |
|---|---|---|
| CPU, E/S, moniteurs, bancs, outils, exemples | `IM1` | **d52ec27** (`d52ec27fefbe7ba55e0570ae223aee563310b259`) |
| GPU v2, démo et bancs v2 | `GFX` | **7137bbd** (`7137bbd6cb6d36e1e88d45a200e9f359410c62db`) |
| LINE_V pour la v2 | `V2LV/lignev_v2.patch` | **aucun commit** ; SHA-256 `c88f76f657daf7996eca884cbb2fd7d8725449c9314260ff2fb494479eceb80a` |

Copier avec `git archive <commit>` et non depuis le dossier de travail : `IM1` contient des fichiers non suivis et un fichier modifié (`es/impl/im1_es_process_config.json`). [V]

### 7.2 RTL et mémoires initiales

| Fichier | Dépôt | SHA-256 (début) |
|---|---|---|
| `im1_ref.v` | IM1 | 2817c1a6600e |
| `es/es_ref.v` | IM1 | d8385e083e31 |
| `es/usb_host_es.v` | IM1 | 8a55e966249d |
| `es/audio_es.v` | IM1 | 970225ec1984 |
| `gfx/gfx_ref.v` | GFX + patch | c0d8ff16ac02 |
| `gfx/moteur_gfx.v` | GFX + patch | 89ebdec58c2b |
| `gfx/geo_gfx.v` | GFX + patch | b368af93cee7 |
| `gfx/tri_gfx.v` | GFX | 917b4673979b |
| `gfx/video_gfx.v` | GFX (= IM1) | 7c5a680adcd9 |
| `gfx/sdram_gfx.v` | GFX (= IM1) | 8c57d6d6a15d |
| `gfx/tmds_gfx.v` | GFX (= IM1) | d7aaa7abc53b |
| `font_ref.hex` | IM1 | df9af91f7b16 |
| `monitor_uart.hex` (celui de la carte) | IM1 | cb3e0389ee05 |
| `monitor_ext.hex` | IM1 | ad09f0e029d4 |
| `monitor_ref.hex` (bancs seulement) | IM1 | da1945a0b0ae |
| `es/usb_kbd_es.v` (hors synthèse, contrôlé par `mk_es_usb`) | IM1 | ffcb406d1312 |

`tri_gfx.v` de `V2LV` ne diffère de celui de 7137bbd que par un commentaire. La démo `gfx_v2` (`.asm`, `.tpl`, `.IMX`) et son test diffèrent aussi : 7137bbd y corrige l'attente de l'UART (`BEQ` placé juste après `AND`). **Prendre ceux de 7137bbd.** [V]

### 7.3 Bancs, modèles, outils
Prendre l'arbre fusionné, pas un tri fichier par fichier : les scripts supposent la disposition d'origine.

- **De `IM1`** : `run_tests.sh`, tous les `tb_*.v` de la racine et `tb_cpu_rapide_gen.vh` ; `monitor_ref.asm`, `monitor_uart.asm`, `monitor_ext_full.asm`, `monitor_ext.sym` ; tout `outils/` (sauf `gw_build_cpu.sh`, `build_cpu.tcl`) ; tout `exemples/` ; `gfx/verif/`, `gfx/run_gfx_tests.sh`, `gfx/mutants.py` ; `sdram/sdram_model.v`, `sdram_ctrl.v`, `sim_stubs.v`, `tb_sdram_ref.v`, `mutants.py`, `run_sdram_tests.sh`, `README.md`.
- **Ajoutés par `GFX`** : `exemples/gfx_v2.asm`, `exemples/GFX_V2.IMX`, `gfx/verif/gen_v2.py`, `outils/gfx_v2.tpl`, `outils/mk_gfx_v2.py`, `outils/test_gfx_v2_emu.py`.
- **Modifiés par `GFX`** (prendre cette version, puis le patch) : `gfx/mutants.py`, `gfx/run_gfx_tests.sh`, `gfx/verif/gen_2d.py`, `gen_geo.py`, `gen_tex.py`, `outils/gfx_card.py`, `gfx_model.py`, `test_gfx_geo_emu.py`, `test_gfx_tex_emu.py`, `test_gfx_transp_emu.py`, `tb_glink.v`, `tb_gtransp.v`.
- **Modifiés ou ajoutés par le patch** : `gfx/geo_gfx.v`, `gfx_ref.v`, `moteur_gfx.v`, `run_gfx_tests.sh`, `verif/gen_2d.py`, `verif/gen_glignev.py`, `verif/lv_misepoint/` (3 fichiers), `outils/gfx_card.py`, `gfx_model.py`, `test_gfx_ligne_v_emu.py`, `tb_glignev.v`.

[V pour les listes, tirées des diffs ; N : la suite complète n'a pas été lancée après ce tri]

**Ne pas copier** : `*.cst`, `*.sdc`, `*.gprj`, `*.tcl` et `gw_build*` de la GW2AR ; `es/impl/` ; `gfx/gfx_top480.v` ; `sdram/sdt_*` et `tb_sdt_ref.v` (essai de la SDRAM intégrée de la Nano) ; `appli/`, `archive/`, `rapports/`, tous les `build/` ; `im1_ref.v` et `es/` de `GFX` ; `IMAGE.F16` et `PHOTO.F16` (non suivis).

### 7.4 Arborescence conseillée
```
IM-1-TangMega/
  README.md          ORIGINES.md (dépôt, commit, SHA-256 de chaque source copiée)
  coeurs/            copie de l'arbre fusionné, MÊMES chemins relatifs qu'IM-1
    im1_ref.v  es/  gfx/  sdram/  outils/  exemples/  tb_*.v  run_tests.sh  *.hex  monitor_*.asm
  mega/
    mega_top.v       sommet : PLL, tri-états (USB, AD du plan B), HDMI, boutons, LED, ampli
    mega_coeur.v     les cœurs et le bus interne, sans primitive Gowin ; ES_INTERNE
    pont_direct.v    stratégie (b), choisie par paramètre
    memoire/         adaptateur vers les ports SDRAM des cœurs
    mega.cst  mega.sdc  mega.gprj
  bancs/             tb_mega_*.v, modèles propres à la Mega
  outils/            construction, lancement de toute la suite
  rapports/  datasheet/
```
- `coeurs/` garde les chemins d'origine, pour que `run_tests.sh` marche sans modification.
- Faire **trois commits séparés** : import d'IM1, GPU v2, patch LINE_V. Le code du portage vient après : `git diff` montre alors toute différence avec la référence.
- `mega_coeur.v` sans primitive reste simulable avec Icarus, comme les cœurs actuels.

## 8. Ordre conseillé
1. Mettre la v2 + LINE_V en sécurité dans le nouveau dépôt, importer l'arbre fusionné, passer la suite complète une fois : c'est la référence.
2. `mega_coeur.v` en stratégie (a), bus non inversé, masque 0309, avec ses bancs.
3. Sommet Mega : PLL, HDMI, UART, LED. Viser la mire du GPU, puis l'invite du moniteur, qui vit en BSRAM.
4. Mémoire externe derrière les ports SDRAM du CPU et du GPU, puis SD, USB, son, OS. Si l'USB interne bloque, `ES_INTERNE = 0` et la Nano.
5. Une fois l'OS validé : (b) par paramètre, avec garde et délai maximum.

## 9. Questions pour l'utilisateur
1. **GPU** : la v2 + LINE_V est-elle bien la version à prendre, et peut-elle être commitée dans IM-1-TangMega ? La consigne du 22/12 était de ne pas commiter la v2. Si non, la seule copie reste dans un `build/` ignoré.
2. **Liaison** : (a) puis (b) après validation de l'OS (conseillé), ou (b) tout de suite (plus rapide, mais deux nouveautés à déboguer en même temps) ?
3. **LED** : le PMOD-LEDx8 montre-t-il les 6 LED de `LEDS` + 2 de santé (conseillé), ou autre chose ?
4. **Boutons** : reset, S1 et S2 sur les 3 boutons de la Dock (conseillé) ?
5. **Plan B** : LED et boutons restent-ils sur la Nano (0309, S1 et S2 lisibles) ou passent-ils sur la Mega (0301, S1 lu à 0 sauf petite modification) ?
