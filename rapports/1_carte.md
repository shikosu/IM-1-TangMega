# Rapport 1 — Le matériel de la Tang Mega 138K Dock (non Pro, PG484A) pour l'IM-1

Date : 2026-12-30. Phase recherche : rien n'a été écrit dans `~/Documents`, la carte n'a pas été touchée.

Niveaux de confiance :
- **VÉRIFIÉ** = lu dans un document cité, ou obtenu par synthèse ou simulation.
- **DÉDUIT** = raisonnement à partir de faits vérifiés.
- **NON VÉRIFIÉ** = à essayer sur la carte.

« Essai PnR » = placement-routage Gowin V1.9.11.03 fait dans `1_carte/syn/` (§ 9).

## 0. Résumé

1. **Tout ce qu'il faut pour un portage identique est déjà sur la carte** : HDMI, microSD, sortie son (casque ou haut-parleurs), UART par l'USB de débogage, 3 boutons, et **un port USB-A relié au FPGA avec ses 15 kΩ déjà soudées**.
2. **Second port USB** : ses pistes, ses protections et ses deux 15 kΩ sont déjà là (M15/M16). Il ne manque que le connecteur : 4 fils à souder dans les 4 trous vides derrière l'USB-A.
3. Toutes les broches utiles sont dans des banques à **3,3 V**. Les banques 6 et 7 (1,5 V) servent à la DDR3.
4. **Deux pièges cassent un portage « à l'identique »** : le DAC son (PT8211) n'est pas au format I2S Philips, et la commande de l'ampli est **active à 0** (actif à 1 sur la Nano).
5. **Un piège dépend de la révision du Dock** : la broche K14 (sens du HDMI sur 31005, CEC sur 31002/31004).
6. Le brochage complet proposé **passe** la synthèse, le placement-routage et la génération du bitstream.

## 1. Tableau de brochage : besoin IM-1 → broche

Balles et banques recoupées dans trois sources : UG986 (section PG484A), `tang_mega_138K_pins.cst` officiel, schémas SOM (p. 4-7) et Dock (p. 6-7). S'y ajoute l'essai PnR. Les numéros de page « Dock » sont ceux des schémas 31002/31004/31005 (21 pages, même numérotation).

| Besoin IM-1 | Broche(s) | Banque | Tension | Source | Confiance |
|---|---|---|---|---|---|
| Horloge 50 MHz | V22 (IOB104B, EMCCLK) | 4 | 3,3 V | SOM p. 4-7, UG986, cst officiel | VÉRIFIÉ |
| HDMI horloge P/N | G15 / G16 | 3 | 3,3 V | Dock p. 15 et 7, exemples Sipeed | VÉRIFIÉ |
| HDMI D0 P/N | J14 / H14 | 3 | 3,3 V | idem | VÉRIFIÉ |
| HDMI D1 P/N | J15 / H15 | 3 | 3,3 V | idem | VÉRIFIÉ |
| HDMI D2 P/N | K17 / J17 | 3 | 3,3 V | idem | VÉRIFIÉ |
| HDMI détection (HPD) | K13 | 3 | 3,3 V | Dock p. 15 (pont 5,1k/10k) | VÉRIFIÉ |
| HDMI sens (31005 seulement) | K14 = 1 pour émettre | 3 | 3,3 V | Dock 31005 p. 15 | VÉRIFIÉ (schéma) |
| HDMI DDC SCL / SDA (inutile ici) | M13 / L13 | 3 | 3,3 V | Dock p. 15 | VÉRIFIÉ |
| SD CLK | V15 | 5 | 3,3 V | Dock p. 16 | VÉRIFIÉ |
| SD MOSI (CMD) | Y16 | 5 | 3,3 V | Dock p. 16 | VÉRIFIÉ |
| SD MISO (DAT0) | AA15 | 5 | 3,3 V | Dock p. 16 | VÉRIFIÉ |
| SD CS (DAT3) | W15 | 5 | 3,3 V | Dock p. 16 | VÉRIFIÉ |
| SD DAT1 / DAT2 (laisser en entrée) | AB15 / W14 | 5 | 3,3 V | Dock p. 16 | VÉRIFIÉ |
| Son BCK | Y17 | 5 | 3,3 V | Dock p. 10 | VÉRIFIÉ |
| Son WS | AB17 | 5 | 3,3 V | Dock p. 10 | VÉRIFIÉ |
| Son DIN | AA16 | 5 | 3,3 V | Dock p. 10 | VÉRIFIÉ |
| Ampli PA_EN, **0 = marche** | AB16 | 5 | 3,3 V | Dock p. 10 | VÉRIFIÉ (schéma + projet tiers) |
| USB hôte n° 1 D+ / D− (USB-A soudé) | H13 / G13 | 3 | 3,3 V | Dock 31002/31004 p. 9, exemple USB officiel | VÉRIFIÉ (docs), NON VÉRIFIÉ sur sa carte |
| USB hôte n° 2 D+ / D− (à câbler) | M15 / M16 | 3 | 3,3 V | Dock p. 9 et 7 | VÉRIFIÉ (docs) |
| USB n° 2, variante connecteur J13 | A15 / A16 | 2 | 3,3 V | Dock p. 19 | VÉRIFIÉ (docs) |
| UART FPGA → Mac | U15 | 5 | 3,3 V | Dock p. 8, SOM p. 5 | VÉRIFIÉ |
| UART Mac → FPGA | V14 | 5 | 3,3 V | idem, ticket Sipeed n° 3 | VÉRIFIÉ |
| Bouton 0 (S4) | AA13, actif à 0 | 5 | 3,3 V | Dock p. 9 | VÉRIFIÉ |
| Bouton 1 (S1) | AB13, actif à 0 | 5 | 3,3 V | Dock p. 9 | VÉRIFIÉ |
| Bouton 2 (S2) | Y12, actif à 0 | 5 | 3,3 V | Dock p. 9 | VÉRIFIÉ |
| WS2812 | J16 | 3 | 3,3 V (décalée à 5 V par Q16) | Dock p. 9 | VÉRIFIÉ |
| 6 LED IM-1 → PMOD-LEDx8 sur PMOD0 | P19 R19 T21 U21 P16 R17 (R18 T18 libres) | 4 | 3,3 V | Dock p. 19, exemple `pmod_led` | VÉRIFIÉ |

Les broches du bus 8 bits entre les trois Nano disparaissent : il devient interne.

## 2. Inventaire de la carte

| Élément | Ce qu'il y a | Relié au FPGA ? |
|---|---|---|
| HDMI | **Un seul** connecteur (J29), utilisable en sortie ou en entrée. Paires sur des broches ordinaires de la banque 3, capables de LVDS. **Pas de SerDes.** Condensateurs 100 nF en série. | oui |
| DDR3 | 2 puces × 16 bits = bus de 32 bits, banques 6 et 7. SOM 30354 : 2 × H5TQ4G63EFR-RDC (1 Go en tout). Schémas SOM 30351/30353 : MT41J128M16JT-125 (2 Gbit par puce). | oui (voir rapport mémoire) |
| Flash | SPI W25Q64 sur le schéma (64 Mbit) ; le wiki annonce 128 Mbit depuis la version « Anniversary » d'octobre 2025. CS T19, D0 P22, D1 R22, D2 P21, D3 R21, CLK L12. | oui |
| microSD | J31, série 22 Ω, tirages 10k sauf CLK. Bus **partagé avec le BL616** (§ 4). | oui |
| Son | DAC stéréo **PT8211-S**, ampli NS4263, 2 sorties haut-parleur (J27, J28 ; 3 W chacune), prise casque 3,5 mm (J25) à bascule automatique | oui |
| USB-A (J18) | Un port soudé, hôte, + emplacement d'un second | oui (H13/G13 ; M15/M16) |
| USB-C « USB-DEBUG » (J7) | JTAG + UART par le BL616 | **non** (seulement via le BL616) |
| USB-C « USB-3.0 » | Puce CH569, bus parallèle 16 bits vers le FPGA, partagé avec l'écran RGB | non utilisable comme hôte simple |
| Boutons | 3 utilisateur, 1 RECONFIG (N12), 1 PWR (appui 2 s), 1 sur le SOM (F4) | oui, sauf PWR |
| LED | **Aucune LED utilisateur simple.** WS2812 (J16), LED DONE/READY du SOM, 4 LED de batterie | WS2812 seulement |
| PMOD | 2 (J9 = PMOD0, J8 = PMOD1), 3,3 V, **pas de 5 V** | oui, banque 4 |
| Connecteurs 2×20 | J13 (SDRAM0, banque 2, broches mâles montées), J14 (SDRAM1, banque 4, trous vides sur la photo officielle) | oui |
| Ethernet | RTL8211F, RGMII, 1 Gbit/s | oui |
| PCIe | Bord de carte x4, sur SerDes Q0 | oui |
| Divers | Écran RGB 40 broches, caméra DVP, 2 connecteurs JoyCon, réseau de micros, ventilateur, horloge programmable MS5351 | oui |
| AE350 | Processeur RISC-V câblé dans la puce, inutile pour l'IM-1 | interne |

Sources : schémas Dock et SOM, wiki Sipeed v0.7 (2026-11-09), PDF PT8211.

## 3. HDMI

**Mode de sortie recommandé : `OSER10` + `ELVDS_OBUF`, `IO_TYPE=LVCMOS33D`, `DRIVE=8`.**

- C'est ce que font les exemples officiels `hdmi_colorbar` et `hdmi_svo` (VÉRIFIÉ, `ex/sip/`).
- Deux projets tiers utilisent les mêmes balles et le même mode : NESTang (Mega 60K) et `vdalex/tangmega-138k-fpga-projects`. Ce dernier vise la 138K version C et sort du 720p à 75 MHz et du 1080p à 150 MHz (source secondaire).
- L'IM-1 sur Nano utilise `TLVDS_OBUF` + `LVDS25`, `DRIVE=3.5`. Sur la Mega, l'outil l'accepte aussi (essai PnR), et l'exemple officiel `cam_dvi` emploie `USE_TLVDS_OBUF`. DS1104 autorise la sortie LVDS25 à 3,3 V (p. 10-11), mais recommande 2,5 V pour les banques en vrai LVDS (p. 36). La banque 3 est fixée à 3,3 V. À garder en second choix.

**Broche K14 : dépend de la révision imprimée sur le Dock.**

| Dock | Rôle de K14 | Que faire |
|---|---|---|
| 31005 | Sens du HDMI : **1 = sortie**, 0 = entrée. À 1, active le 5 V du connecteur et les 499 Ω de polarisation. | Piloter K14 à 1 |
| 31002, 31004 | Ligne CEC, à travers 49,9 Ω | **Ne pas piloter** (entrée) |

- Sur 31005, sans pilotage, le niveau dépend de résistances qui se combattent (DÉDUIT) : ne pas compter dessus.
- Sur 31002/31004, le 5 V du connecteur est activé par la détection de l'écran. Un écran qui attend le 5 V pour se signaler pourrait rester noir (DÉDUIT). Le schéma prévoit un cavalier de forçage près de U13.
- Un ticket du dépôt Sipeed (n° 9) décrit un HDMI muet sur 31005, puis réparé sans explication.

## 4. microSD

- Câblage direct en SPI, comme sur la Nano : voir le tableau § 1.
- Les mêmes fils vont au BL616. Le schéma (p. 16) indique : en « EVB mode », le BL616 libère le bus ; en « Game mode », il en est maître. Le choix se fait par l'interrupteur DIP n° 5.
- **Doute** : la table du schéma et la photo officielle des DIP ne concordent pas (§ 8). Si la carte SD ne répond pas, c'est la première chose à essayer.
- J10, un connecteur 2×4 non monté, sort les mêmes signaux : pratique pour un analyseur logique.

## 5. Son : deux corrections obligatoires

La Nano 20K a un MAX98357A (I2S Philips, `pa_en` actif à 1). La Mega a un **PT8211** (format « justifié à droite », sans retard d'un bit) et un ampli **actif à 0**.

| Point | IM-1 actuel (`es/audio_es.v`) | Pour la Mega |
|---|---|---|
| WS | ligne 88 : `ws <= (s_nx >= 5'd15) && (s_nx <= 5'd30);` | `ws <= (s_nx >= 5'd16);` |
| PA_EN | ligne 56 : `assign pa_en = amp;` | inverser (`~amp`) au sommet |

- `audio_es.v` est **généré** depuis `im1_ref.v` (section 7b) par `outils/mk_es_audio.py` : la correction se fait à la source.
- **VÉRIFIÉ en simulation** (`1_carte/sim/`, iverilog, modèle simplifié du PT8211 : registre à décalage verrouillé au changement de WS) :

| Échantillon attendu | Reçu, code actuel | Reçu, code corrigé |
|---|---|---|
| 16384 | 8192 | 16384 |
| −4096 | **30720** | −4096 |
| −16384 | **24576** | −16384 |
| −32768 | **16384** | −32768 |

- Sans la correction, le signe est perdu : le son serait très déformé.
- WS bas = voie droite, WS haut = gauche (PT8211 V1.6 p. 4). Sans effet ici : l'IM-1 est mono.
- BCK max 18,4 MHz ; l'IM-1 est à 504 kHz.
- Au démarrage, le tirage de 100k garde l'ampli éteint.

## 6. Les deux ports USB hôte

### Port n° 1 : l'USB-A soudé (rien à acheter, rien à souder)
- D+ = **H13**, D− = **G13**, liaison directe (0 Ω), protections ESD, **15 kΩ vers la masse déjà montées** (R129, R130).
- **L'interrupteur SW4 (sérigraphie « USB-Switch FPGA/DBG ») doit être sur FPGA.** Sur DBG, le port est en parallèle avec l'USB du débogueur et le perturbe (note du schéma p. 9).
- La feuille du schéma 31005, datée d'octobre 2024, dit l'inverse (« USB_A2 non connecté »). Elle est jugée périmée : 31002 et 31004, l'exemple officiel, le plan d'implantation et la photo concordent sur H13/G13.
- Ne pas ajouter d'autres 15 kΩ sur ce port.

### Port n° 2, solution recommandée : les 4 trous vides de J18
- D+ = **M15**, D− = **M16**. Pistes, protections et **15 kΩ (R111, R127) déjà là**. Il suffit de souder 4 fils vers un connecteur USB-A, sans résistance.
- Repérage, carte vue de dessus, bord vers le haut, HDMI à gauche et USB-C débogage à droite :

| Trou, de la droite (côté USB-C) vers la gauche (côté HDMI) | 1er | 2e | 3e | 4e |
|---|---|---|---|---|
| Broche | 1 | 2 | 3 | 4 |
| Signal | VBUS 5 V | D− | D+ | GND |

- Les numéros et signaux viennent du schéma ; la position du trou 1 vient du plan d'implantation ; l'ordre 2-3-4 est **DÉDUIT**. **Contrôler au multimètre avant de souder**, carte débranchée : le trou 4 doit être en continuité avec la masse, le trou 1 avec le contact VBUS de l'USB-A déjà monté.

### Port n° 2, solution sans toucher à J18 : connecteur J13
- Broche 11 = 5V_Peripheral, 12 = GND, 14 = **A15** (D+), 13 = **A16** (D−). Ici, les 15 kΩ de l'utilisateur sont **nécessaires** (une par fil, vers GND).
- Fils femelles possibles, sans soudure sur la carte. Occupe J13, donc incompatible avec un module SDRAM.
- Les PMOD conviennent aussi pour D+/D−, mais n'ont pas de 5 V.

### Courant disponible

| Ligne | Limite | Partagée avec |
|---|---|---|
| VBUS de J18 (ports 1 et 2) | **0,45 A au total** (U41) | les deux ports |
| 5V_Peripheral | **1,0 A au total** (U31) | J18, 5 V HDMI, ventilateur, LED, J13/J14, rétroéclairage |
| USB-C débogage | fusible 1,5 A | toute la carte si elle est seule branchée |

- Un clavier et une souris filaires ordinaires tiennent sous 0,45 A en principe (DÉDUIT). Éviter les claviers très éclairés.
- Le 5 V ne doit **jamais** toucher une broche du FPGA.
- L'IM-1 ne gère pas les hubs USB : un hub ne remplace pas le second port.
- Aucun PMOD USB hôte dans la liste officielle Sipeed. Il existe des PMOD DVI, carte TF, boutons et manettes, sans intérêt ici.

## 7. Tensions, broches à double usage, horloge

- VCCIO 2, 3, 4, 5 et 10 = **3,3 V** ; 6 et 7 = **1,5 V** (DDR3) ; VCCX ≈ 1,8 V (SOM 30354 p. 1). Aucun connecteur utilisateur n'est en 1,8 V.
- Bouton F4 du SOM : banque à 1,5 V, environ 0,75 V à l'appui. À ne pas utiliser.
- Les PMOD et J14 sont sur les broches SSPI et CPU : il faut `-use_sspi_as_gpio 1` et `-use_cpu_as_gpio 1`. HDMI, SD, son, USB, UART et boutons n'en ont pas besoin.
- PMOD1, la caméra DVP et J14 partagent des broches ; PMOD0 et J14 aussi.
- V22 n'est pas une broche d'horloge dédiée : l'outil émet l'avertissement PR1014 (routage générique). Sans conséquence si l'horloge attaque une PLL et que la logique tourne sur ses sorties (DÉDUIT).
- Pendant la configuration, toutes les broches ont un tirage faible vers le haut (DS1104).
- **Boutons inversés** : actifs à 1 sur la Nano, **à 0** sur la Mega, avec tirage interne obligatoire.

## 8. Configuration et openFPGALoader

### Interrupteurs DIP (SW2)

| N° | Rôle | Position de la photo officielle |
|---|---|---|
| 1, 2, 3 | MODE0, MODE1, MODE2 (démarrage sur la flash = 001) | ON, OFF, OFF |
| 4 | Entrée libre, broche AB12 | OFF |
| 5 | Mode du BL616 (EVB / Game) | OFF |
| 6 | BL616 en marche | ON |

La table du schéma semble associer la position 5 de la photo au « Game mode ». Contradiction **non résolue** sur documents. Garder la photo officielle ; si la SD ne répond pas, essayer le n° 5 sur ON (NON VÉRIFIÉ).

### openFPGALoader (v1.1.1 installée, v1.2.0 disponible)
- SRAM : `openFPGALoader -b tangmega138k fichier.fs` (documenté « OK »).
- Flash : ajouter `-f`. Documenté **« TBD »** pour `tangmega138k`, mais OK pour `tangconsole`, qui porte le même SOM.
- Défauts connus : n° 389 et 544 (la première écriture peut échouer, la seconde passe), n° 798 (échec aléatoire si le FPGA charge encore depuis la flash : flash à moitié effacée, recommencer après coupure).
- Un échec de flash ne condamne pas la carte : le chargement en SRAM reste possible (DÉDUIT).
- Repli : Gowin Programmer, « exFlash Erase, Program through GAO-Bridge 5A », fréquence ≤ 2,5 MHz, sans « Verify » (wiki).
- Ouvrir l'UART pendant une programmation JTAG peut la perturber (wiki).
- UART illisible ou débit multiplié par 4 : mettre à jour le micrologiciel du débogueur (FAQ du wiki). Seulement si le problème apparaît.
- **Pendant le développement : SRAM. Flash seulement pour une version stable.**

### Version C
- La lettre est le 5e caractère de la 3e ligne du marquage de la puce. L'essai existant de l'utilisateur est déjà en version C.
- La mémoire distribuée (SSRAM) n'est prise en charge que sur la version C (wiki).

## 9. Vérifications faites

**`~/Documents/FPGA/tangmega/test/mega_test.cst` : toutes les broches sont justes.** V22, J16, AB13/AA13/Y12 avec tirage, et les 8 LED du PMOD0 concordent avec les sources officielles. Seule remarque : `key_n[0]` = AB13 est « EX_KEY.1 » sur le schéma, et `key_n[1]` = AA13 est « EX_KEY.0 ». L'ordre suit le cst officiel, ce n'est pas une erreur.

**Essai PnR du brochage complet** (`syn/src/broches.v`, `e.cst`, `t.cst`), sur GW5AST-LV138PG484AC1/I0 version C : HDMI, SD, son, UART, 3 ports USB, boutons, LED, WS2812, K13 et K14.
- Variante `e` (ELVDS/LVCMOS33D) et variante `t` (TLVDS/LVDS25) : **0 erreur, bitstream produit** pour les deux.
- Avertissements : PR1014 (horloge V22), TA1132 (horloge dérivée non déclarée), CV0016 (entrées inutilisées du petit module d'essai).
- Cet essai prouve que le brochage est **légal**, pas que la carte fonctionne avec.

**Non fait** : aucun essai sur la carte.

## 10. SDRAM externe (repli seulement)

- Module Sipeed **TANG_SDRAM** (2 × 32 Mo, 16 bits), enfiché sur J13. Broches dans le cst officiel (banque 2, 3,3 V). Le contrôleur du dépôt officiel tourne à 133 MHz.
- Incompatible avec le module MiSTer SDRAM v3.0 (wiki).
- Intérêt : garder une SDRAM comme sur la Nano si la DDR3 posait problème. Occupe J13.

## 11. Liste de courses

| Objet | Nécessaire ? |
|---|---|
| Casque ou enceinte à prise 3,5 mm (ou haut-parleur 2 fils) | Oui, pour entendre le son, s'il n'y en a pas déjà |
| 4 fils fins et un des connecteurs USB-A déjà possédés | Oui, pour le second port |
| Câble HDMI et carte microSD | Ceux de l'IM-1 actuel conviennent en principe |
| Alimentation 12 V (prise DC5521), ou second câble USB-C | Seulement en cas de manque de courant |
| Module TANG_SDRAM | Non, repli |

## 12. Risques

| Risque | Gravité | Parade |
|---|---|---|
| Son déformé ou muet (format, PA_EN) | certain sans correction | § 5 |
| K14 mal géré → HDMI muet, ou conflit sur CEC | moyenne | lire la révision du Dock |
| SW4 sur DBG → USB muet et débogueur perturbé | moyenne | SW4 sur FPGA |
| SD prise par le BL616 | moyenne, NON VÉRIFIÉ | DIP n° 5 |
| Fils du port n° 2 inversés → 5 V sur une broche du FPGA | forte (puce détruite) | multimètre avant de souder |
| Boutons inversés → reset permanent | certain sans correction | inverser + tirage interne |
| Écriture flash incomplète | faible | SRAM pour développer, réessayer |
| Courant insuffisant par un seul USB-C | faible à moyenne | second USB-C ou 12 V |

## 13. Questions pour l'utilisateur

1. Quel numéro est imprimé sur le Dock (31002, 31004 ou 31005), et sur le petit module (30351, 30353 ou 30354) ?
2. Second port USB : souder 4 fils derrière l'USB-A, passer par J13, ou commencer avec un seul port ?
3. Son : casque/enceinte à prise jack, ou haut-parleurs à 2 fils ?
4. Le module 8 LED sur PMOD0 pour remplacer les 6 LED de l'IM-1 ?
5. Alimentation : USB-C du Mac seul, ou une alimentation 12 V est-elle disponible ?

## 14. Sources

- Sipeed, `dl.sipeed.com/TANG/Mega_138K_60K` : schémas Dock 31002 (rév. 1.2, 2024-10-30), 31004 (rév. 1.4, 2025-03-30), 31005 (rév. 1.4, 2025-02-08) ; SOM 30351, 30353, 30354 ; `08_Misc/tang_mega_138K_pins.cst` ; plans d'implantation 31002 et 31004 ; schéma PMOD_8XLED.
- Wiki : `en.wiki.sipeed.com/hardware/en/tang/tang-mega-138k/mega-138k` (v0.7), pages PMOD et débogueur.
- GitHub `sipeed/TangMega-138K-example` : `hdmi_colorbar`, `hdmi_svo`, `cam_dvi`, `audio_i2s`, `sd_card`, `pmod_led`, exemple USB HID (sous-module `sipeed_usb_hid_host_138k`) ; tickets n° 3 et 9.
- Gowin : UG986 (brochage), DS1104 (p. 10-11, 36), UG304.
- PT8211 V1.6 : `pjrc.com/store/pt8211.pdf`.
- openFPGALoader : `doc/boards.yml`, tickets n° 389, 544, 798, PR n° 623.
- Sources **secondaires** : NESTang, `vdalex/tangmega-138k-fpga-projects`, `fpga-aes`.
- Copies locales : `prototypes/1_carte/` (`dl/`, `wiki/`, `ex/`, `syn/`, `sim/`).
