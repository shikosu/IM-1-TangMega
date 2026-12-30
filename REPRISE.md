# Reprise du portage de l'IM-1 sur Tang Mega 138K

État au 30/12/2026. À lire en premier dans une nouvelle session.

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
| Cache | Prototype à lancer dès que l'étude du trafic est rendue, sans redemander |

Carte : Dock 31005, puce GW5AST-LV138PG484AC1/I0 version **C**. Ne pas retirer le radiateur du module.

## 2. Où est quoi

| Dossier | Contenu |
|---|---|
| `coeurs/` | Copie de référence de l'IM-1 + GPU v2 + `LINE_V` (voir `ORIGINES.md`). **Ne pas modifier pour le portage** |
| `mega/test_ddr3/` | Test DDR3 maison : sources, simulation, mesures |
| `rapports/` | Un rapport par sujet : carte et brochage, primitives et horloges, mémoire, liaison et E/S, OS, trafic du GPU |
| `prototypes/` | Essais des agents. Code de recherche, **pas à livrer tel quel** ; les `.patch` s'appliquent sur `coeurs/`. Les scripts contiennent des chemins du Mac à adapter |

## 3. Ce qui est acquis

**Sur la vraie carte**
- Test DDR3 officiel de Sipeed : réussi.
- Test DDR3 maison : 1 Go vu, 0 erreur, masques d'octets bons, à 400 MHz sur 32 bits.

| Mesure (1 cycle = 10 ns, côté IP) | Valeur |
|---|---|
| Lecture isolée, même ligne / au hasard / pire cas | 26,9 / 32,5 / 58 cycles |
| 256 octets d'un coup, jusqu'à la dernière donnée | 40 cycles |
| Lecture suivie / écriture suivie | 2,9 / 2,85 Go/s |
| Lecture au hasard par 32 octets / par 256 | 441 / 1751 Mo/s |
| Écriture au hasard par 32 octets | 309 Mo/s |

Conséquence : grandes lignes de cache (128 ou 256 octets) et regroupement des écritures.

**En simulation ou en synthèse seulement**
- Les trois cœurs reliés dans un seul sommet : moniteur, clavier USB, UART et GPU justes. Le plan B aussi.
- Les trois cœurs ensemble : 19 % de la logique, 86 BSRAM sur 340.
- CPU et GPU derrière un adaptateur DDR3 : données et images justes, mais plus lents sans cache.

## 4. Points à ne pas oublier

1. **Délais serrés** : USB à 48 MHz et GPU à 74,25 MHz passent ou échouent selon le placement. `place_option 2`, et contrôler à chaque synthèse.
2. **Collision BSRAM** (UG300) : lecture et écriture simultanées interdites dans un même groupe de 16 mots. Petit test à faire sur la carte.
3. **Son** : `ws` doit valoir `s_nx >= 16` pour le PT8211. À corriger à la source, par un paramètre.
4. **Arbitre mémoire** : jamais de priorité absolue au CPU, sinon l'image 720p est fausse. 3 paquets GPU au plus après chaque paquet CPU.
5. **`ln_fin`** : le groupe demandé doit arriver en premier, et `ln_fin` un cycle après lui.
6. **`test_rapide_emu` échoue** (4 échecs) avec le GPU v2 + `LINE_V`, alors qu'il passe sur l'IM-1 d'origine. Voir § 6.
7. Suite de référence de `coeurs/` : **arrêtée avant la fin** (`rapports/suite_reference_partielle.txt`), à terminer.

## 5. Ce qu'une session cloud ne peut pas faire

- Synthétiser : l'IDE Gowin et l'IP DDR3 sont sur le Mac. L'IP n'est pas dans le dépôt, `construire.sh` la lit dans l'IDE.
- Charger la carte ou lire son port série.
- Lire `datasheet/`, resté sur le Mac (PDF de Gowin, 22 Mo).

Elle peut écrire le Verilog et le simuler (Icarus Verilog 12 ou plus, Python avec numpy). Tout résultat de délai ou de carte reste à vérifier sur le Mac.

## 6. Suite

1. **Prototype du cache** devant la DDR3. Un agent l'écrit et le teste sans toucher à `coeurs/`, un second essaie de le mettre en défaut. Critères : images identiques au pixel près ; plus rapide que la SDRAM actuelle opération par opération ; aucune ligne 720p en retard ; 74,25 MHz tenus (à vérifier sur le Mac). Dire franchement ce qui reste plus lent.
2. Corriger l'émulateur rapide : `prototypes/emulateur/`.
3. Finir la suite de référence : `python3 outils/run_tests_par.py -j N` dans une copie de `coeurs/`.
4. Cœur unique et ses bancs, puis premier bitstream : LED, HDMI, moniteur.
5. DDR3 pour le CPU et le GPU, puis microSD, son, USB, et enfin Irchystem.
