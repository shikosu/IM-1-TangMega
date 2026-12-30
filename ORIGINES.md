# Origine des sources de `coeurs/`

`coeurs/` est une copie des sources de l'IM-1 (trois Tang Nano 20K), avec les mêmes chemins. C'est la **référence** : le code propre à la Tang Mega 138K va ailleurs, pour que `git diff` montre tout écart avec la machine d'origine.

| Quoi | Dépôt et branche | Commit |
|---|---|---|
| CPU, carte E/S, moniteurs, bancs, outils, exemples | IM-1, `main` | `d52ec27fefbe7ba55e0570ae223aee563310b259` |
| Carte graphique version 2 | IM-1, `carte-graphique` | `7137bbd6cb6d36e1e88d45a200e9f359410c62db` |
| `LINE_V` pour la version 2 | aucun commit : `IM-1-irchystem/build/v2_lignev/lignev_v2.patch` | SHA-256 `c88f76f657daf7996eca884cbb2fd7d8725449c9314260ff2fb494479eceb80a` |

Écarts volontaires avec ces sources :

- `gfx/run_gfx_tests.sh` : les 4 lignes qui lancent `test_anim_emu` (IM-1, 420b93b) sont remises, car le patch part d'une version plus ancienne.
- Pas copiés : `rapports/`, `appli/`, `archive/`, `README.md`, `es/impl/`, `gfx/gfx_top480.v`, et les projets, scripts de synthèse et contraintes de la Tang Nano 20K (`.gprj`, `.tcl`, `gw_build*`, `.cst`, `.sdc`).

Réglages de la machine réelle : `CPU_RAPIDE = 1` (0 par défaut), `CACHE_DONNEES = 1`, `CPU_VIDEO = 0`.

## Empreintes SHA-256

```
2817c1a6600e8536901ca3ce14cdafa291ad81208df88c296e78e0ae19f6015f  im1_ref.v
970225ec19840a3a61b87fb3cc09db7c02e2dc0789f8fcfdf5d33e5e9561b295  es/audio_es.v
d8385e083e3115f335b1ff9f8dfe6fd584a0d623bfe1253aaac6bca5911932e1  es/es_ref.v
8a55e966249d2c54958dabb84d5115168470d002b67ed7d37d5de253998cf4b4  es/usb_host_es.v
ffcb406d1312f145aea0d056887be400ea10d99584cee1d51643551ad70e92b9  es/usb_kbd_es.v
b368af93cee75ef5ff22f8ea024558d1aae6d8c70170e96357ec4328e0d7602d  gfx/geo_gfx.v
c0d8ff16ac020d0ca2e18711203632e378b55460ed73cec9b35a0afa740ffaba  gfx/gfx_ref.v
89ebdec58c2bd179ad33aa4062e8bd6203822542079ac121f4971cd453ca0ddd  gfx/moteur_gfx.v
8c57d6d6a15dbd30f81ca1e31a40c9f9c4553342648f8056f367841f3b7df891  gfx/sdram_gfx.v
d7aaa7abc53b57aebef641dda8fc2a8901a6803998c3a71008d5a5364236ed1f  gfx/tmds_gfx.v
917b4673979bf44e2566db535dc34321881cad11c20e84f8d861f481c2d641c0  gfx/tri_gfx.v
7c5a680adcd9ca4b2cbfe7a6a03e1a5c8ccce1f65a927b48abec7b884750d699  gfx/video_gfx.v
66cb63be9985e24d361b53e6adbddc580bd961602e97f4172030a38e4d6b955c  sdram/sdram_ctrl.v
8391fe36cfab99cc5de94ab549b856ed472fe93cad6399541fdc427fb63fcbda  sdram/sdram_model.v
df9af91f7b1616d59d5270756c8bdcd2428e48755da30b3ac4fd163b546df3c4  font_ref.hex
ad09f0e029d4325cb61eb2c1cb2c0a1e0aed637dd666a6efeda4663f4589fed7  monitor_ext.hex
da1945a0b0ae39da70e99c366ff61174b4d37a9d9d90413c2ca91c482f8bdfe6  monitor_ref.hex
cb3e0389ee05ad2d6e87566426403f79dc977dc2e084b08f22d99cc69070796a  monitor_uart.hex
```
