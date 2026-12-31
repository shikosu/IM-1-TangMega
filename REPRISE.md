# Reprise du portage de l'IM-1 sur Tang Mega 138K

État au 31/12/2026. À lire en premier dans une nouvelle session.

## 1. But et décisions déjà prises

Mettre le CPU, les entrées/sorties, la carte graphique et l'OS (Irchystem) sur **une seule** Tang Mega 138K Dock, au lieu de trois Tang Nano 20K.

| Sujet | Décision de l'utilisateur |
|---|---|
| Objectif | Portage **identique d'abord** (mêmes adresses, registres et logiciels), améliorations ensuite |
| DDR3 | IP Gowin acceptée. Elle doit apporter un **gain** par rapport aux SDRAM actuelles, pas une perte |
| Code | Dans ce dépôt. IM-1, IM-1-gfx et Irchystem restent intacts |
| Carte graphique | Version 2 + `LINE_V` |
| USB | Un port au départ (USB-A soudé), le deuxième plus tard sur J13. Plan B : une Tang Nano 20K gardée pour l'USB seulement |
| Son et UART | Sur la Mega dans tous les cas |
| LED et boutons | PMOD-LEDx8 sur PMOD0 = 6 LED habituelles + « horloges stables » + « DDR3 prête » ; les 3 boutons du Dock = reset, S1, S2 |
| Cache | Prototype accepté. **`tri_gfx.v` et `moteur_gfx.v` modifiés dans la version de portage** (`mega/gfx/`), accord du 30/12/2026 |

Carte : Dock 31005, puce GW5AST-LV138PG484AC1/I0 version **C**. Ne pas retirer le radiateur du module.

## 2. Où est quoi

| Dossier | Contenu |
|---|---|
| `coeurs/` | Copie de référence de l'IM-1 + GPU v2 + `LINE_V` (voir `ORIGINES.md`). **Ne pas modifier pour le portage** |
| `mega/gfx/` | GPU de portage : moteurs modifiés, cache, bancs, synthèse d'essai. Voir son `LISEZMOI.md` |
| `mega/essai_gpu/` | Essai à charger sur la carte : GPU, cache, pont, arbitre et vraie IP DDR3, avec HDMI et contrôle automatique. Voir son `LISEZMOI.md` |
| `mega/coeur/` | **L'IM-1 entier dans la puce** : cœur unique, sommet, broches, construction, machine simulée. Voir son `LISEZMOI.md` |
| `mega/mem/` | Ponts mémoire du CPU et du GPU, arbitre et file entre horloges, devant l'IP DDR3 |
| `mega/cpu/`, `mega/es/` | Correctifs du CPU et de l'USB, et leurs bancs |
| `mega/outils/` | `arbre.sh` : version de portage des outils (correctif de l'émulateur) ; `sources.sh` : tout le Verilog de la Mega ; `gowin.sh` : essais de placement ; `orphelins.py` : origine des clusters orphelins d'une carte SD ou d'une clé (lecture seule) |
| `mega/test_ddr3/` | Test DDR3 maison : sources, simulation, mesures |
| `rapports/` | Un rapport par sujet : carte et brochage, primitives et horloges, mémoire, liaison et E/S, OS, trafic du GPU |
| `prototypes/` | Essais des agents. Code de recherche, **pas à livrer tel quel** ; les `.patch` s'appliquent sur `coeurs/`. Les scripts contiennent des chemins du Mac à adapter |

## 3. Ce qui est acquis

**Sur la vraie carte**
- Test DDR3 officiel de Sipeed : réussi.
- Test DDR3 maison : 1 Go vu, 0 erreur, masques d'octets bons, à 400 MHz sur 32 bits.
- **GPU de portage, cache, pont, arbitre et DDR3 ensemble** (`mega/essai_gpu/`, 31/12/2026) : en 12,6 min, 808 images 720p justes sur 808, 0 ligne en retard, 117 Go relus sans faute par le CPU de banc. Image juste à l'écran en HDMI 720p.
- **L'IM-1 entier** (`mega/coeur/`, placement 2r, 31/12/2026) : le moniteur répond, `mt` donne `MT : OK` sur les 8 Mo du CPU, le clavier USB écrit bien, **Irchystem démarre depuis la microSD et affiche son bureau**, la souris USB et le son (prise jack) marchent. `fs_diag15` : 0 écriture fantôme ; `collision.asm` : aucune faute ; compilation dans l'OS et écriture sur la microSD bonnes, système de fichiers jugé sain par macOS. Clé USB lue et écrite (100 000 octets identiques après l'aller-retour).

| Mesure (1 cycle = 10 ns, côté IP) | Valeur |
|---|---|
| Lecture isolée, même ligne / au hasard / pire cas | 26,9 / 32,5 / 58 cycles |
| 256 octets d'un coup, jusqu'à la dernière donnée | 40 cycles |
| Lecture suivie / écriture suivie | 2,9 / 2,85 Go/s |
| Lecture au hasard par 32 octets / par 256 | 441 / 1751 Mo/s |
| Écriture au hasard par 32 octets | 309 Mo/s |

Conséquence : demander et écrire par groupes de paquets voisins. Le prototype de cache le fait par préchargement, avec des lignes de 32 octets.

**En simulation ou en synthèse seulement**
- Les trois cœurs reliés dans un seul sommet : moniteur, clavier USB, UART et GPU justes. Le plan B aussi.
- Les trois cœurs ensemble : 19 % de la logique, 86 BSRAM sur 340.
- CPU et GPU derrière un adaptateur DDR3 : données et images justes, mais plus lents sans cache.
- **Prototype du cache GPU** (`prototypes/6_trafic/`, rapport `rapports/6_trafic.md`) : images identiques au modèle dans les bancs passés. Temps par rapport à la SDRAM actuelle, écran 720p actif (× 0,5 = deux fois plus rapide) :

| Bureau | Terminal | Modeleur | 3D avec Z | Démos 3D | CLEAR | BLIT |
|---|---|---|---|---|---|---|
| × 0,53 | × 0,49 | × 0,46 à 0,49 | × 0,51 | × 0,30 à 0,48 | × 0,09 | × 0,57 à 0,70 |

  Le cache seul ne suffit pas : sans modifier `tri_gfx.v` et `moteur_gfx.v`, les petits triangles avec Z sont 26 à 36 % plus lents. Synthèse du cache seul : 77,98 MHz pour 74,25 demandés ; GPU complet avec le cache : 70,7 MHz au départ, **75,01 MHz avec les registres ajoutés** (`mega/gfx/LISEZMOI.md`).
- **Cœur unique** (`mega/coeur/`) : Irchystem démarre depuis une image de carte SD sur le Verilog du portage (Verilator), écran relu depuis les symboles HDMI. Le CPU gagne 3 à 25 % sur les vrais programmes en SDRAM, et perd 3 à 5 % sur les très courts.
- **GPU de portage** (`mega/gfx/`) : 35 bancs sur 35 OK (`tb_g2dfifo` adapté) avec le 1er tour de registres, dont l'image 720p pendant que le moteur dessine et que le CPU utilise la fenêtre. 2e tour : 35 sur 35 aussi (`a39a0bc`).

## 4. Points à ne pas oublier

1. **Délais serrés** : USB à 48 MHz et GPU à 74,25 MHz passent ou échouent selon le placement. `place_option 2`, et contrôler à chaque synthèse.
2. **Collision BSRAM** (UG300) : lecture et écriture simultanées interdites dans un même groupe de 16 mots. `fs_diag15` ne provoque jamais ce cas (0 collision comptée en simulation). Programme écrit pour cela : `mega/coeur/essais/collision.asm`, **juste sur la carte le 31/12/2026** (100 352 collisions, placement 2r, une seule carte). À rejouer après chaque nouvelle synthèse. Remède si une faute apparaît : `rapports/2_primitives.md` § 1.3.
3. **Son** : `ws` doit valoir `s_nx >= 16` pour le PT8211. À corriger à la source, par un paramètre.
4. **Arbitre mémoire** : jamais de priorité absolue au CPU, sinon l'image 720p est fausse. 3 paquets GPU au plus après chaque paquet CPU.
5. **`ln_fin`** : le groupe demandé doit arriver en premier, et `ln_fin` un cycle après lui.
6. **`test_rapide_emu`** échoue (4 échecs) dans `coeurs/` avec le GPU v2 + `LINE_V`, et **passe en entier (0 échec, 31/12/2026)** dans la version de portage : `bash mega/outils/arbre.sh <dossier neuf>`.
7. **Suite de référence** : `bash mega/outils/suite.sh <dossier neuf> [-p k/n]` (découpage entre machines ; le dossier ne doit pas exister, et un arrêt dit maintenant pourquoi). **Jouée en entier le 31/12/2026 : 266 tests justes sur 266**, dont 2 qui demandent macOS (`test_fenetre_emu`, `test_im1convert`). Échecs connus qui ne viennent **pas** du code :
   - `mkfs.fat` absent : une vingtaine de tests échouent ; installer `dosfstools` et `mtools` ;
   - `test_fenetre_emu` et `test_im1convert` : macOS seulement ;
   - `test_usb_emu` : projette 16 Go en mémoire, refusé par Linux sur une petite machine ;
   - `tb_cpuvid0_mon` et `tb_cpuvid0_card` : Icarus 12 complète par des octets nuls le nom de fichier choisi par `MON ? "..." : ...`, et le moniteur n'est pas chargé. Avec le nom écrit en clair, les deux passent (31/12/2026).
8. **Bancs du GPU** : sans les fichiers `build/verif/*.hex`, certains impriment « OK » sans rien tester. Lancer d'abord les `coeurs/gfx/verif/gen_*.py`.

9. **Attente du CPU par la fenêtre `0xE000`** : limite de 767 cycles du bus. Tout registre ajouté sur le choix du client du cache peut la faire dépasser : contrôler « LATENCE MAXIMALE » dans `tb_g2d54` et dans `tb_g2d720` avec `+cpup=1 +gpa=3`.

## 5. Ce qu'une session cloud ne peut pas faire

- Synthétiser : il faut l'IDE Gowin et l'IP DDR3, installés sur le Mac. L'IP n'est pas dans le dépôt, `construire.sh` la lit dans l'IDE.
- Charger la carte ou lire son port série.
- Lire `datasheet/`, resté sur le Mac (PDF de Gowin, 22 Mo).

Elle peut écrire le Verilog et le simuler (Icarus Verilog 12 ou plus, Python avec numpy). Tout résultat de délai ou de carte reste à vérifier sur le Mac.

## 6. Suite

1. **Essai GPU + DDR3 sur la carte** (`mega/essai_gpu/`). La synthèse du 30/12/2026 (Verilog de `a39a0bc`) n'a tenu à aucun placement : `clk_core` entre 60,4 et 68,0 MHz pour 74,25. Le même GPU seul tenait 75,01 : dans une puce plus pleine, les chemins justes ne passent plus. **3e tour de fréquence écrit** (`87f5a18`) : cache, arbitre, moteurs et codeur TMDS raccourcis, sans cycle perdu, tous les bancs justes. **Synthétisé le 31/12/2026 : tous les délais tenus au placement 4r** (`clk_core` 75,94 MHz, + 0,300 ns ; `util` 103,43 MHz, + 0,331 ns), refusé aux 7 autres ; tableau et chemins dans `mega/essai_gpu/LISEZMOI.md`. **Fait : chargé en SRAM le même jour, 0 erreur en 12,6 min, image juste à l'écran, LED V13 clignotante.**
2. **L'IM-1 entier** (`mega/coeur/`) : tout marche en simulation, Irchystem compris. **Synthétisé le 31/12/2026 : tous les délais tenus au placement 2r** (au pire + 0,954 ns, sur `util` ; `clk_core` 83,08 MHz), 4r refusé ; tableau dans `mega/coeur/LISEZMOI.md`. **Chargé en SRAM le même jour** (`bash mega/coeur/charger.sh 15`) : moniteur, mémoire du CPU, clavier USB, microSD, démarrage d'Irchystem, son et souris justes.
3. Sur la carte, dans l'ordre : ~~invite du moniteur, clavier, microSD, démarrage d'Irchystem, son, souris~~ (faits le 31/12/2026), ~~collisions de la BSRAM, compilation et écriture sur la microSD~~ (faits aussi), ~~clé USB~~ (juste ; **2 clusters orphelins sur la clé à expliquer** : `mega/coeur/LISEZMOI.md`), puis **essai long**.
4. ~~Sur le Mac (avec Pillow et `ffmpeg`) : `test_fenetre_emu` et `test_im1convert`~~ (justes le 31/12/2026 : § 4, point 7).
5. Ensuite seulement : ponts 16 bits à la place du bus de 8 bits (stratégie (b), `rapports/4_liaison_es.md`), deuxième port USB sur J13.

## 7. Décisions du 30/12/2026

1. Reset en plein CLEAR ou FILL : **on laisse finir** les écritures déjà prises par le cache (environ 2 Ko, dans le rectangle demandé). Écart avec la règle R9 de la carte d'origine.
2. `tb_g2dfifo` : **banc adapté** (`mega/gfx/sim/tb_g2dfifo.patch`), `coeurs/` inchangé.

Resté sur le Mac, hors dépôt : `build/scenes_os.tgz` (17,6 Mo), les 10 scènes de l'OS qui servent d'entrée aux mesures du cache. Les bancs et les opérations élémentaires marchent sans.
