#!/usr/bin/env python3
"""Simule ddt_test dans des cas sains et avec 15 pannes : chaque panne doit être vue, au bon endroit.

Usage : python3 sim/essais.py [-j N] [nom...]
"""
import concurrent.futures as cf, pathlib, re, subprocess, sys
ICI = pathlib.Path(__file__).resolve().parent
RAC, BLD = ICI.parent, ICI.parent / "build"
def ligne(t, debut): return next((l for l in t.splitlines() if l.startswith(debut)), "")
def err(t, debut):
    m = re.search(r"(\d+) erreurs", ligne(t, debut)); return int(m[1]) if m else -1
def fin(t, k):
    m = re.search(rf"\b{k}=(\d+)", ligne(t, "FIN ")); return int(m[1]) if m else -1
def sain(cap):
    return lambda t: (fin(t, "erreurs") == 0 and fin(t, "bloque") == 0 and fin(t, "mesures_fausses") == 0 and fin(t, "mesures_ok") >= 28
                      and f"capacite vue {cap} Mo" in t)
def fils(b, h): return lambda t: f"fautes basse {b:08X} haute {h:08X}" in t and fin(t, "erreurs") > 0
def dq(m): return lambda t: f"fils DQ faux {m:08X}" in t and err(t, "Lecture suivie, motif") > 0
CAS = {
 "sain, rapide":            (dict(LAT=10, FERME=0, BLOC=0), sain(1024)),
 "sain, lent et bloquant":  (dict(LAT=55, FERME=12, BLOC=45), sain(1024)),
 "sain, deux passages":     (dict(PASSES=2), lambda t: fin(t, "erreurs") == 0 and "Passage 2 fini" in t and fin(t, "mesures_fausses") == 0),
 "puces de 2 Gbit":         (dict(PETIT=3), sain(512)),
 "une puce de 2 Gbit":      (dict(PETIT=1), sain(768)),
 "1 DQ13 colle":            (dict(FAUTE=1), dq(0x2000)),
 "2 ligne A5 coupee":       (dict(FAUTE=2), fils(0x8000, 0x8000)),
 "3 BA1 coupee, puce haute": (dict(FAUTE=3), fils(0, 0x100)),
 "4 masques ignores":       (dict(FAUTE=4), lambda t: err(t, "Masques") > 1000 and err(t, "Lecture suivie, motif A") == 0),
 "5 un masque faux":        (dict(FAUTE=5), lambda t: err(t, "Masques") > 0 and err(t, "Lecture suivie, motif A") == 0),
 "6 ecritures perdues":     (dict(FAUTE=6), lambda t: fin(t, "erreurs") > 0),
 "7 un bit, une fois":      (dict(FAUTE=7), lambda t: fin(t, "erreurs") == 1 and "fils DQ faux 00000010" in t),
 "8 reponse perdue":        (dict(FAUTE=8), lambda t: "!! BLOQUE" in t and fin(t, "bloque") == 1),
 "9 lecture trop tot":      (dict(FAUTE=9), lambda t: err(t, "Ecrire puis") > 1000 and err(t, "Lecture suivie, motif A") == 0),
 "10 retention":            (dict(FAUTE=10), lambda t: err(t, "Retention") == 1 and fin(t, "erreurs") == 1),
 "11 A3-A4 court-circuit":  (dict(FAUTE=11), fils(0x6000, 0x6000)),
 "12 deux DQ couples":      (dict(FAUTE=12), dq(0x100)),
 "13 mauvaise colonne":     (dict(FAUTE=13), lambda t: fin(t, "erreurs") > 0),
 "14 reponse en trop":      (dict(FAUTE=14), lambda t: fin(t, "bloque") == 1 and fin(t, "parasite") == 1),
 "15 reponses echangees":   (dict(FAUTE=15), lambda t: fin(t, "erreurs") >= 2),
}
def un(nom):
    p, ok = CAS[nom]; f = BLD / ("s_" + re.sub(r"\W+", "_", nom))
    subprocess.run(["iverilog", "-g2005-sv", "-I", str(RAC), "-o", f"{f}.vvp"] + [f"-Ptb_ddt.{k}={v}" for k, v in p.items()]
                   + [str(ICI / "tb_ddt.v"), str(ICI / "modele_ip.v"), str(RAC / "ddt_test.v")], check=True)
    t = subprocess.run(["nice", "vvp", "-n", f"{f}.vvp"], capture_output=True, text=True).stdout
    pathlib.Path(f"{f}.log").write_text(t)
    return nom, bool(ok(t)) and fin(t, "violations") == 0, ligne(t, "FIN ")
if __name__ == "__main__":
    a = sys.argv[1:]; n = 4
    if a[:1] == ["-j"]: n = int(a[1]); a = a[2:]
    BLD.mkdir(exist_ok=True); mal = 0
    with cf.ThreadPoolExecutor(n) as ex:
        for f in cf.as_completed([ex.submit(un, c) for c in (a or CAS)]):
            nom, ok, l = f.result(); mal += not ok
            print(f"{'OK   ' if ok else 'ECHEC'} {nom:26s} {l}", flush=True)
    print(f"{len(a or CAS)} cas, {mal} echec(s)"); sys.exit(mal != 0)
