# Test DDR3 maison (Tang Mega 138K Dock)

Projet à part, à charger **en SRAM** : il ne touche pas à la flash et disparaît à l'extinction.
Il écrit et relit toute la DDR3, contrôle les masques d'octets et mesure la latence, puis recommence sans fin.

## Utilisation

```sh
sh construire.sh            # synthèse ; refuse le bitstream si les délais ne sont pas tenus
python3 charger.py 90       # charge en SRAM et lit le port série pendant 90 s
python3 charger.py 30 --lire   # lit seulement, sans recharger
python3 sim/essais.py -j 4  # 5 cas sains et 15 pannes simulées
```

Bouton 0 (AA13) : recommencer. LED V13 : clignote = sans erreur ; fixe = erreur ou DDR3 bloquée.

## Fichiers

| Fichier | Rôle |
|---|---|
| `ddt_test.v` | Émetteur, comparaison, mesures, impression sur l'UART |
| `ddt_top.v` | PLL, IP DDR3, branchements de la carte |
| `gen_textes.py` → `ddt_textes.vh` | Textes affichés |
| `ip/` | Nos réglages de l'IP Gowin. Son code chiffré est lu dans l'IDE installé, il n'est pas copié ici |
| `sim/` | Modèle de l'IP avec pannes au choix, banc, série d'essais |
| `mesures/` | Résultats relevés sur la carte |

## Mesures du 30/12/2026

Réglage : 400 MHz, bus de 32 bits, 15 lignes / 10 colonnes / 8 banques, CL6, CWL5, tRFC 260 ns.
1 cycle = 10 ns. Latence : de la commande présentée à l'IP jusqu'à la donnée, attente de `cmd_ready` comprise.

| Lecture isolée | min | moyenne | max |
|---|---|---|---|
| Même ligne | 26 | 26,9 | 58 |
| Autre ligne, même banque | 30 | 32,3 | 58 |
| Adresse au hasard | 30 | 32,5 | 58 |
| Juste après une écriture | 32 | 36,9 | 67 |

| Taille du groupe | Isolé, jusqu'à la dernière donnée | Enchaînés au hasard |
|---|---|---|
| 32 octets | 32,5 cycles | 441 Mo/s |
| 64 octets | 33,8 | 766 Mo/s |
| 128 octets | 35,8 | 1229 Mo/s |
| 256 octets | 40,1 | 1751 Mo/s |

Accès suivis : 2929 Mo/s en lecture, 2852 en écriture. Écriture au hasard par 32 octets : 309 Mo/s.

Ces latences sont celles de l'IP seule : l'arbitre et le passage vers les horloges du CPU et du GPU s'ajoutent.
