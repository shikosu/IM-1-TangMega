# Plans couleur et Z qui se chevauchent (zb = tb + ecart, en demi-mots) : l'ecriture double doit laisser la meme memoire que la SDRAM d'origine.
# Ecrit w/micro/ch_* (triangles de toutes tailles) et w/micro/et_* (triangles hauts et tres etroits : une ligne = un mot, files au plus vite).
# Ensuite : D="$(ls -d w/micro/ch_* w/micro/et_*)" ; ./lot.sh SDRAM sd "$D" ; GPU=../../mega/gfx ./lot.sh PROTO mg "$D" +maxc=6000000 ; ./compare.sh "ch_ et_" mg
import os, random
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'micro.py')).read().split('# ---- 2D ----')[0])
W, Hh, tb = 640, 200, SURF + 0x20000
nom = lambda p, e, s: '%s_%s%d_%s' % (p, 'm' if e < 0 else 'p', abs(e), s)
def prologue(e, st): return cible(0, tb, W, Hh) + cible(1, tb + e, W, Hh) + [H(6), 0] + state(st)
def sommet(r, x, y): return (int(16 * x), int(16 * y), r.randrange(1000, 60000), r.randrange(65536))
for e in (0, 1, 255, 256, 320, 640, 641, 1280, -256, -640, -1280):
    for st in (7, 6):                                       # avec et sans test de Z
        r = random.Random(100 + e + st); c = prologue(e, st)
        for i in range(60):
            k = r.choice((6, 20, 60)); cx, cy = r.uniform(k, W - k), r.uniform(k, Hh - k)
            c += tri2d(tuple(sommet(r, cx + r.uniform(-k, k), cy + r.uniform(-k, k)) for _ in range(3)))
        ecris(nom('ch', e, '%x' % st), EC, c, 60, 'chevauchement')
for e in (640, 1280, -640, 656):
    for l in (1, 3, 9):
        r = random.Random(e * 7 + l); c = prologue(e, 6)
        for i in range(80):
            x, y = r.uniform(20, 600), r.uniform(5, 40)
            c += tri2d((sommet(r, x, y), sommet(r, x + l, y + r.uniform(60, 140)), sommet(r, x - l * r.random(), y + r.uniform(60, 140))))
        ecris(nom('et', e, str(l)), EC, c, 80, 'etroit')
print(len(OUT), 'listes')
