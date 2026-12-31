# L'IM-1 entier dans la Tang Mega 138K

CPU, entrées/sorties, GPU et mémoire dans une seule puce. Mêmes adresses et mêmes registres que sur les trois Tang Nano : **Irchystem tourne sans changement en simulation**. Synthétisé le 31/12/2026 avec tous les délais tenus, et **essayé sur la carte le même jour : moniteur, clavier, microSD, Irchystem, son et souris marchent** (tableau « Sur la carte »).

![Irchystem sur le Verilog du portage, simulé](images/irchystem_simule.png)

*Image reconstruite depuis les symboles HDMI de la simulation, 2 s après la mise en marche.*

## Les fichiers

| Fichier | Rôle |
|---|---|
| `mega_coeur.v` | L'ordinateur : les trois cœurs, le bus de 8 bits devenu interne, les ponts et l'arbitre. Aucune primitive Gowin |
| `mega_top.v` | Ce qui dépend de la puce : 5 PLL, IP DDR3, HDMI, tri-états USB, LED |
| `mega.cst`, `mega.sdc` | Broches (en plus de celles de `test_ddr3` et `essai_gpu`) et horloges |
| `construire.sh`, `charger.sh` | Synthèse sur le Mac, puis chargement **en SRAM** |
| `essais/collision.asm` | Programme de contrôle de la RAM interne, à envoyer par l'UART |
| `../mem/pont_cpu.v` | Mémoire du CPU vers la DDR3, avec un cache de 64 Ko |
| `../cpu/im1_ddr.patch`, `../es/usb_host_es.patch` | Les seules lignes changées dans le CPU et dans l'USB. `../outils/sources.sh` les applique à une copie de `coeurs/` |

## Ce qui change par rapport aux trois cartes

| Point | Changement | Raison |
|---|---|---|
| Mémoire du CPU | `im1r_sdram` remplacé par `im1m_pont_cpu` | DDR3 |
| Son | `WS` sans avance d'un bit, commande de l'ampli inversée | Le PT8211 du Dock n'est pas au format I2S |
| UART et son | Pris dans le cœur du CPU (`REMOTE_MASK = 0309`) | Décision du 30/12/2026 |
| USB | Même fonction, chemin de lecture de la clé raccourci | 48 MHz était manqué dans 2 placements sur 4 |
| Bouton de reset | Filtré (5 ms), ne coupe jamais un accès à la DDR3 | Une lecture partie doit toujours revenir |

## Simulation

```
bash mega/coeur/sim/coeur.sh                   # Icarus : liaison, coûts, moniteur, sommet, son (environ 15 min)
bash mega/cpu/sim/cpu.sh                       # les 19 bancs officiels du CPU avec SDRAM ; -o : contrôleur d'origine
bash mega/cpu/sim/pont.sh                      # le pont seul, au hasard, et 7 fautes volontaires
bash mega/es/sim/usb.sh /tmp/usb -j 4          # les bancs officiels USB
```

**La machine entière, avec Verilator 5** (environ 7 ms simulées par seconde de calcul, 60 fois Icarus) :

```
bash mega/coeur/sim/verif/construire.sh /tmp/machine
cd /tmp/machine && ./machine -sd irchys.img -ms 2500 -photo 2000 -sortie ecran
```

Carte SD, UART, écran, clavier et souris USB sont simulés (`-clavier "2500:ls\r"`, `-souris "2100:0,10,-60,3"`). `irchys.img` vient de `os/faire.sh` d'Irchystem.

### Résultats (31/12/2026)

| Essai | Résultat |
|---|---|
| Programme de liaison d'origine | mêmes valeurs que sur les trois cartes ; mêmes coûts par accès, sauf la lecture de la fenêtre `0xE000` (22,31 cycles contre 22,06 à 22,12) |
| Moniteur, clavier USB, SDRAM par les deux fenêtres, écran, reset en marche | juste |
| Sommet complet (PLL et IP simulées), commandes par l'UART | juste |
| Son relu par un modèle du PT8211 | 600 échantillons justes ; le code d'origine échoue au même banc |
| Bancs officiels USB, clavier, souris et clé (`mega/es/sim/usb.sh`), contrôleur raccourci | 70 sur 70 |
| Démarrage d'Irchystem depuis la carte SD | bureau et 5 programmes à 2,0 s, 0 violation du protocole de l'IP |
| Souris et clavier USB dans l'OS | clic sur le Terminal, `ls` tapé au clavier : la carte SD est listée ([image](images/terminal_simule.png)) |
| Compilation dans l'OS : `cc suivre.c` au Terminal, écriture sur la carte SD | `SUIVRE.IRX` identique octet pour octet à celui de `cc.mac` et `as.mac` ; `SUIVRE.S` ne diffère que par la casse d'un nom de fichier ; `fsck.fat` ne trouve rien ([image](images/compilation_simulee.png)) |

### La mémoire du CPU : un gain, sauf sur les tout petits programmes

Cycles de 25,2 MHz depuis la première demande, mêmes bancs, même mesure (`cpu.sh` et `cpu.sh -o`) :

| Banc | SDRAM d'origine | DDR3 + cache | Écart |
|---|---|---|---|
| Blocs en conflit (`sdram_refresh`) | 8 114 | 6 119 | −25 % |
| Code en SDRAM au hasard (`sdram_alea1/2/3`) | 3 124 / 4 964 / 2 746 | 3 045 / 4 834 / 2 667 | −3 % |
| Données dispersées (`dcache_alea1/2/x`) | 4 733 / 5 241 / 5 140 | 4 427 / 4 884 / 4 859 | −5 à −7 % |
| Très courts, tout est lu pour la première fois (`dcache_bank`, `dcache_coh`, `sdram_bank`) | 398 / 630 / 831 | 419 / 651 / 852 | +3 à +5 % |

Une ligne déjà dans le cache arrive en 5 cycles au lieu de 9 ; une ligne absente en demande une vingtaine.

## Sur la carte (placement 2r, chargé en SRAM)

| Étape | Résultat (31/12/2026) |
|---|---|
| Moniteur : le CPU répond aux commandes | **juste** |
| `mt` : les 8 Mo de DDR3 du CPU, à travers son cache | **`MT : OK`** |
| Clavier USB sur le port USB-A soudé | **juste**, le texte tapé s'affiche |
| microSD (copie de celle des Tang Nano, FAT32) et démarrage d'Irchystem | **juste**, le bureau s'affiche |
| Son sur la prise jack (`tone.asm`, note de 492 Hz) | **juste** à l'oreille : la correction du format PT8211 est bonne |
| Souris USB dans Irchystem, sur le même port que le clavier (un à la fois) | **juste** |
| `coeurs/exemples/fs_diag15.asm` (écritures fantômes de la RAM interne, vues sur la Tang Nano) | **juste** : 5 passes, `n=0000` à chaque fois |
| Système de fichiers de la microSD, contrôlé ensuite par macOS (`diskutil verifyVolume`) | **sain** : code 0, aucun cluster orphelin. Nombre de clusters libres marqué « inconnu » : c'est ce que fait le moniteur à sa première écriture, ce n'est pas une faute |
| `essais/collision.asm` (règle des 16 mots de la BSRAM, ci-dessous) | **juste** (résultat annoncé, sortie non recopiée ici) : aucune faute sur 100 352 collisions |
| Compilation dans l'OS (`cc suivre.c`) et écriture sur la microSD | **juste** : le fichier produit est relu par le Mac (présence contrôlée, pas le contenu) |
| Clé USB FAT32 de 16 Go : `cp /usb/essai.bin`, puis `cp /sd/essai.bin /usb/retour.bin` | **juste** : 100 000 octets aléatoires partis du Mac et revenus identiques (`cmp`), donc lecture et écriture de la clé et de la microSD |
| Système de fichiers de cette clé après l'essai | **écritures justes** : les deux FAT sont identiques, aucune chaîne fautive, `RETOUR.BIN` a ses 7 clusters. macOS signale 2 clusters orphelins (1927 et 1928), **présents avant l'essai** : le Mac les avait déjà sautés en écrivant le fichier de départ (clusters 1922 à 1926, puis 1929 et 1930), et ils contiennent le début d'un film `IMV2`, pas nos données (`../outils/orphelins.py`). Mêmes commandes sur une clé émulée saine : 0 orphelin |
| Port USB 2, essai long | à faire |

### Lire une instruction pendant une écriture dans le même groupe de 16 mots

Le guide de la puce (UG300) interdit ce cas, qui peut arriver quand un programme écrit une variable rangée juste à côté de son code. Ni la synthèse ni la simulation ne le signalent. `essais/collision.asm` le provoque 100 352 fois en 10 s environ, moitié dans le groupe du code, moitié à la même place 0x4000 plus loin, et compte trois fautes : instruction mal lue (`I`), case écrite fausse (`E`), case voisine changée (`V`).

| Contrôle du programme (31/12/2026, simulation, 8 passes sur 64) | Résultat |
|---|---|
| Verilog du portage, RAM saine | `fin : JUSTE`, 12 544 collisions comptées pour 12 544 essais |
| Trois pannes ajoutées exprès dans la RAM (un bit d'instruction faux, écriture perdue, voisine changée) | `fin : FAUX` à chaque fois, dans le bon compteur |
| Émulateur rapide, 64 passes | `fin : JUSTE` |
| Pour comparer : `fs_diag15.asm` ; moniteur au repos et `mt` | **0 collision** : ils ne disent rien de cette règle |

```
cd coeurs
python3 outils/im1send.py ../mega/coeur/essais/collision.asm --follow
```

Attendu : 8 lignes `I=0000 E=0000 V=0000`, puis `fin : JUSTE`. Un arrêt avant `fin` est aussi une faute (le CPU a exécuté un mot faux).

## Synthèse du 31/12/2026 : le placement 2r tient tous les délais

Verilog de `c6b8626`, Gowin V1.9.11.03 Education, `construire.sh 4r 2r 3r 1r` (3r et 1r pas essayés : arrêt au premier qui tient). Fréquences en MHz, marge entre parenthèses.

| Horloge | Demandé | 4r | **2r** |
|---|---|---|---|
| `clk_core` (GPU) | 74,25 | 64,41 (− 2,058 ns) | **83,08 (+ 1,431 ns)** |
| `util` (IP DDR3) | 100 | 96,98 (− 0,311 ns) | **110,54 (+ 0,954 ns)** |
| `clk_pix` | 74,25 | 104,53 (+ 3,902 ns) | 101,95 (+ 3,660 ns) |
| `clk_usb` | 48 | 64,42 (+ 5,310 ns) | 64,36 (+ 5,295 ns) |
| `clk_bus` (CPU) | 25,2 | 46,69 (+ 18,263 ns) | 46,98 (+ 18,396 ns) |
| Points en retard | 0 | 95 | **0** |

Occupation : 32 % de la logique, 19 % des bascules, 200 BSRAM sur 340, 19,5 DSP sur 298, 5 PLL sur 12.

Le 4r, le seul bon pour `mega/essai_gpu/`, échoue ici (`u_fetch/busy` → `wi`, puis les arêtes du triangle), et le 2r y échouait : le bon placement change d'un projet à l'autre, il faut les essayer.

## Sur le Mac

```
bash mega/coeur/construire.sh          # arrêt au premier placement qui tient tous les délais
bash mega/coeur/charger.sh 30          # charge en SRAM, puis lit l'UART 30 s
```

Attendu : l'invite `IM-1 Moniteur v0.2 FAT32` sur l'UART et à l'écran, LED V13 allumée. Premières commandes, dans un terminal série à 115 200 bauds, avec les réponses de la simulation : `r f0a0` → `F0A0: 6F01` (GPU présent), `r f0f0` → `F0F0: 0005` (E/S et GPU prêts), `mt` → `MT : OK` (test des 8 Mo du CPU). Avec une carte microSD qui contient `IRCHYS.IMX`, le bureau arrive tout seul après environ 2 s.

**Pas encore vérifié sur la carte** : usage prolongé d'Irchystem, port USB 2 (J13).
