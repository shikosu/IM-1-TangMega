# Banc d'attaque du cache GPU (`memc_gfx.v` + `ecr_diff.v`)

4 clients aléatoires → `im1gfx_memc` → retenue de `m_r` → `im1gfx_ecrd` → retenue → `ddr_modele`, comparés à un modèle
de référence (lectures 1 à 3, balayage, mémoire finale, copie dans le cache, invariants internes, chien de garde).

```sh
./attaque.sh 1 24                         # graines 1 à 24 sur mega/gfx (environ 1 min)
GPU=/autre/dossier ./attaque.sh 1 24      # autre version (memc_gfx.v, ecr_diff.v, sim/ddr_modele.v)
./attaque.sh 1 1 +dirige=1                # écriture double puis écriture sur le 2e plan
./attaque.sh 1 1 +dirige=2 +latl=600      # indice pendant l'effacement des étiquettes
LSV=4 ./attaque.sh 200 12                 # petit cache : plus d'évictions
python3 mutants.py                        # 22 fautes volontaires : le banc doit les voir (environ 1 à 2 min)
```

| Option | Défaut | Effet |
|---|---|---|
| `+cycles=N` | 40000 | durée du trafic |
| `+stop=N` | 3 | arrêt après N fautes |
| `+reset=0`, `+abandon=0` | 1 | pas de reset du cache / pas d'abandon d'un client (reset du bus) |
| `+reel=1` | 0 | fenêtre du CPU : 1 mot, un accès à la fois |
| `+ordre_d2=1` | 0 | autorise et vise les écritures sur un 2e plan pas encore vidé (**échoue** sur be76b25) |
| `+h_tot=1` | 0 | indices avant `init_done`, étiquettes à 0 au départ (**échoue** sur be76b25) |
| `+coll=1` | 0 | collision BSRAM avec écriture = faute (sinon simple `AVERT`) |
| `+trace=adresse` | – | suit un mot |

Par défaut le stimulus **évite** les deux fautes connues, pour pouvoir en chercher d'autres. Un `OK` par défaut ne
veut donc pas dire qu'elles sont corrigées : rejouer `+dirige=1`, `+dirige=2`, `+ordre_d2=1`, `+h_tot=1`.

Profondeurs des files : une seule ligne `localparam` en tête de `tb_attaque.v`. Accès par la hiérarchie au cache :
`wqn vqn on vfn sfn smn t0 t1 dm b_re b_a ar_we ar_a repos`.

Modèle : l'ordre des écritures et des lectures 1 à 3 est celui des `c_ack` ; le délai entre `c_ack` et les `c_wreq` est
libre, y compris après l'acquittement suivant.

Non couvert : vrais clients (`tri_gfx`, `moteur_gfx`), comportement matériel des BSRAM, IP DDR3 réelle, `OQ`,
`HINTS=0`, `FILL=0`, rafales qui dépassent l'adresse maximale.
