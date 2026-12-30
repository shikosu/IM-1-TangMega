#!/usr/bin/env python3
"""Génère ddt_textes.vh : les textes que ddt_test.v envoie sur le port série.

{d:champ} décimal, {v:champ} décimal avec un chiffre après la virgule, {x:champ} hexadécimal (8 chiffres).
"""
import pathlib, re

CHAMPS = dict(err=0, debit=1, lmin=2, lmoy=3, lmax=4, fmoy=5, passage=6, total=7, calib=8, filb=9, filh=10, cap=11,
              dq=12, adr=13, att=14, lu=15, vol=16, sec=17, envol=18, essai=19)
FMT = dict(d=0, v=1, x=2)
L = 37
NOMS = {1: "Fils d'adresse", 2: "Ecriture suivie, motif A", 3: "Lecture suivie, motif A",
        4: "Ecriture suivie, motif inverse", 5: "Lecture suivie, motif inverse",
        6: "Ecriture suivie, commutation max", 7: "Lecture suivie, commutation max", 10: "Masques d'octets",
        12: "Latence, meme ligne", 13: "Latence, autre ligne, meme banque", 14: "Latence, adresse au hasard",
        15: "Latence juste apres une ecriture", 16: "Groupe isole de  64 octets", 17: "Groupe isole de 128 octets",
        18: "Groupe isole de 256 octets", 19: "Debit au hasard, par  32 octets", 20: "Debit au hasard, par  64 octets",
        21: "Debit au hasard, par 128 octets", 22: "Debit au hasard, par 256 octets", 23: "Ecriture au hasard, par 32 octets",
        24: "Hasard, 1 ecriture / 1 lecture", 25: "Relecture apres ces ecritures", 26: "Ecrire puis relire aussitot",
        28: "Retention, attente de 10 s"}
T = {
 "TITRE": "\r\n\r\n=== IM-1 TangMega : test DDR3 maison, v1 ===\r\n1 cycle = 10 ns (100 MHz), 1 commande = 32 octets\r\n"
          "Calibration reussie {d:calib} us apres la mise en marche\r\n",
 "ADR": " : fautes basse {x:filb} haute {x:filh}, capacite vue {d:cap} Mo\r\n",
 "LEC": " : {d:debit} Mo/s, {d:err} erreurs, {d:vol} lectures en vol au plus\r\n",
 "ECR": " : {d:debit} Mo/s\r\n",
 "LAT": " : min {d:lmin}, moyenne {v:lmoy}, max {d:lmax} cycles, {d:err} erreurs\r\n",
 "GRP": " : debut {v:lmoy}, fin {v:fmoy} cycles en moyenne, {d:err} erreurs\r\n",
 "ERR": " : {d:err} erreurs\r\n",
 "BIL": "== Passage {d:passage} fini : {d:total} erreurs au total, {d:sec} s ==\r\n\r\n",
 "DETAIL": "   !! paquet {x:adr} : lu {x:lu}, attendu {x:att}, fils DQ faux {x:dq}\r\n",
 "BLOQUE": "\r\n!! BLOQUE a l'essai {d:essai} : l'IP ne repond plus comme prevu, {d:envol} lectures en vol. Test arrete.\r\n",
}

def octets(s):
    out, i = [], 0
    for m in re.finditer(r"\{([dvx]):(\w+)\}", s):
        out += list(s[i:m.start()].encode("ascii")); i = m.end()
        out.append(0x80 | FMT[m[1]] << 5 | CHAMPS[m[2]])
    out += list(s[i:].encode("ascii"))
    assert all(0 < b < 256 for b in out)
    return out + [0]

rom, l = [], ["// Fichier GENERE par gen_textes.py : ne pas modifier a la main."]
for k, s in T.items():
    l.append(f"localparam [10:0] TX_{k} = 11'd{len(rom)};"); rom += octets(s)
l.append("function [10:0] tx_nom; input [4:0] n; case (n)")
vide = len(rom); rom.append(0)
for n, s in NOMS.items():
    l.append(f"    5'd{n}: tx_nom = 11'd{len(rom)};"); rom += octets(s.ljust(L - 2))
l += [f"    default: tx_nom = 11'd{vide};", "endcase endfunction", "function [7:0] texte; input [10:0] a; case (a)"]
assert len(rom) <= 2048, len(rom)
for a in range(0, len(rom), 8):
    l.append("    " + " ".join(f"11'd{a+j}: texte = 8'h{b:02X};" for j, b in enumerate(rom[a:a+8])))
l += ["    default: texte = 8'h00;", "endcase endfunction", ""]
pathlib.Path(__file__).with_name("ddt_textes.vh").write_text("\n".join(l))
print(len(rom), "octets de texte")
