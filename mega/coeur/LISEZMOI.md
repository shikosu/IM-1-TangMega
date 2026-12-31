# L'IM-1 entier dans la Tang Mega 138K

CPU, entrées/sorties, GPU et mémoire dans une seule puce. Mêmes adresses et mêmes registres que sur les trois Tang Nano : **Irchystem tourne sans changement en simulation**. Rien de ce dossier n'a encore été synthétisé ni essayé sur la carte.

![Irchystem sur le Verilog du portage, simulé](images/irchystem_simule.png)

*Image reconstruite depuis les symboles HDMI de la simulation, 2 s après la mise en marche.*

## Les fichiers

| Fichier | Rôle |
|---|---|
| `mega_coeur.v` | L'ordinateur : les trois cœurs, le bus de 8 bits devenu interne, les ponts et l'arbitre. Aucune primitive Gowin |
| `mega_top.v` | Ce qui dépend de la puce : 5 PLL, IP DDR3, HDMI, tri-états USB, LED |
| `mega.cst`, `mega.sdc` | Broches (en plus de celles de `test_ddr3` et `essai_gpu`) et horloges |
| `construire.sh`, `charger.sh` | Synthèse sur le Mac, puis chargement **en SRAM** |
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

## Sur le Mac

```
bash mega/coeur/construire.sh          # arrêt au premier placement qui tient tous les délais
bash mega/coeur/charger.sh 30          # charge en SRAM, puis lit l'UART 30 s
```

Attendu : l'invite `IM-1 Moniteur v0.2 FAT32` sur l'UART et à l'écran, LED V13 allumée. Avec une carte microSD qui contient `IRCHYS.IMX`, le bureau arrive tout seul après environ 2 s.

**Pas vérifié** : les fréquences, l'USB et la microSD sur les vraies broches, le son, l'écran.
