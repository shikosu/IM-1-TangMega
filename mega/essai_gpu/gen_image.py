#!/usr/bin/env python3
"""Programme de l'essai GPU + DDR3 : l'image dessinee par le vrai GPU et la somme attendue, calculee par le modele de reference coeurs/outils/gfx_model.py.

  gen_image.py <dossier> [--sim]     ecrit <dossier>/essai_prog.hex (et essai_image.png : ce que l'ecran doit montrer)
  --sim : somme sur 3 banques seulement au lieu de 225 (la relecture complete serait trop longue a simuler)

Une instruction = 36 bits {op, a, d}, executee par essai_seq.v :
  0 W ecrire d en a             1 T attendre (lu(a) & d) == d      2 Z attendre (lu(a) & d) == 0     3 E auto-test : erreur si lu(a) & d
  4 S sommer d banques de 4 096 mots a partir de la banque a       5 C comparer la somme a {a, d}    6 J aller a l'instruction a
  7 V registre a different de d : compte une erreur                8 L (lu(a) & d) != 0 : compte une ligne en retard
"""
import math, os, sys
ICI = os.path.dirname(os.path.abspath(__file__)); sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(ICI, '..', '..', 'coeurs', 'outils'))
import numpy as np
import gfx_model as G
W, T, Z, E, S, C, J, V, L = range(9)
CMD, STAT, BANK, DISP, BH, BL, DW, DH, CERR, LOST = 0xF0A3, 0xF0A1, 0xF0A8, 0xF0A9, 0xF0AA, 0xF0AB, 0xF0AC, 0xF0AD, 0xF0B2, 0xF0B3
LARG, HAUT, NB = 1280, 720, 225                                  # 1280 x 720 = 225 banques de 4 096 mots
A, B, PZ = 0x000000, 0x1C2000, 0x0E1000                          # deux images (affichee / dessinee), un plan Z
u = lambda v: v & 0xFFFF
H = lambda c, p=0: (c << 8) | p
cible = lambda sel, a, w, h: [H(1, sel), a >> 16, a & 0xFFFF, w, h]
fill = lambda x, y, w, h, c: [H(3), u(x), u(y), w, h, c]
line = lambda x0, y0, x1, y1, c: [H(4), u(x0), u(y0), u(x1), u(y1), c]
blit = lambda sx, sy, w, h, dx, dy, p=0: [H(5, p), u(sx), u(sy), w, h, u(dx), u(dy)]
state = lambda v: [H(9), v]
rgb = lambda r, g, b: ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)

def tore(cx, cy, R, r, nu, nv, incl):
    """Tore eclaire dessine par le moteur 3D : SET_VIEW, SET_MATRIX, nu nv sommets (256 au plus), 2 nu nv triangles avec Z et degrade."""
    c, s = math.cos(incl), math.sin(incl); q = lambda v: int(round(16384 * v))
    m = [G.set_view_mots(16 * cx, 16 * cy, 600, 300, 1), G.set_matrix_mots([16384, 0, 0, 0, q(c), q(-s), 0, q(s), q(c)], (0, 0, 600))]
    for i in range(nu):
        for j in range(nv):
            a, b = 2 * math.pi * i / nu, 2 * math.pi * j / nv
            n = (math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b)); p = ((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b))
            ny, nz = n[1] * c - n[2] * s, n[1] * s + n[2] * c; l = max(0.12, 0.35 * n[0] - 0.45 * ny - 0.82 * nz)
            m.append(G.vertex_mots(i * nv + j, *(int(round(v)) for v in p), rgb(min(255, int(255 * l)), min(255, int(170 * l)), min(255, int(60 + 90 * l)))))
    for i in range(nu):
        for j in range(nv):
            q4 = [(i + x) % nu * nv + (j + y) % nv for x, y in ((0, 0), (1, 0), (1, 1), (0, 1))]
            m += [G.tri_mots(q4[0], q4[1], q4[2]), G.tri_mots(q4[0], q4[2], q4[3])]
    return m

def image(base):
    """Liste de commandes (chacune entiere) qui dessine l'image a l'adresse base."""
    c = [cible(0, base, LARG, HAUT), cible(1, PZ, LARG, HAUT), cible(2, base, LARG, HAUT), [H(2, 3), rgb(10, 14, 34), 0]]
    for i in range(32): c.append(fill(40 + 37 * i, 640, 37, 40, rgb(8 * i, 255 - 8 * i, 128)))                    # degrade
    for i in range(24): c.append(line(40, 600, 40 + 25 * i, 560, rgb(60, 60 + 8 * i, 120)))                       # eventail
    c += [state(0x07)] + tore(330, 330, 170, 62, 20, 12, 1.0) + tore(520, 330, 160, 55, 20, 10, -0.9)                         # deux tores entrelaces : test de Z
    c += [state(0x2F)] + [G.tri_2d_mots((16 * x, 16 * 120, 65000, 0x07FF), (16 * (x + 170), 16 * 500, 65000, 0xF81F), (16 * (x - 90), 16 * 520, 65000, 0xFFE0)) for x in (820, 940)]
    c += [state(0x03), G.texte_mots(40, 30, 'IM-1 sur Tang Mega 138K : GPU + cache + DDR3', 0xFFFF, 0, True)]
    c.append(G.texte_mots(40, 54, 'Image dessinee par le GPU, relue par le bus et comparee au modele', rgb(150, 200, 255), 0, True))
    c.append(blit(40, 30, 540, 48, 660, 560))                                                                     # texte recopie
    c.append(blit(300, 200, 260, 200, 980, 90, 2))                                                                # copie transparente
    c.append(blit(980, 90, 200, 150, 1040, 130))                                                                  # meme surface, recouvrement
    return c

def main():
    d = sys.argv[1]; sim = '--sim' in sys.argv; os.makedirs(d, exist_ok=True)
    banques = (90, 3) if sim else (0, NB)
    prog = [(T, STAT, 0x0001), (W, DISP, 2), (T, STAT, 0x0100), (E, STAT, 0x0200), (W, DW, LARG), (W, DH, HAUT)]
    boucle = len(prog); sommes = []
    for base in (A, B):
        mem = np.zeros(1 << 22, dtype=np.uint16)
        m = G.Moteur(mem, tri_2d=True, geo=True, tex=True, transp=True, v2=True, ligne_v=True); cmds = image(base)
        m.execute([w for c in cmds for w in c]); assert m.compteurs['cerr'] == 0 and not m.pendant
        n = 1000
        for c in cmds:
            if n + len(c) > 1000: prog.append((T, STAT, 0x0004)); n = 0                 # FIFO de commandes vide : 1 024 mots libres
            prog += [(W, CMD, u(w)) for w in c]; n += len(c)
        prog.append((Z, STAT, 0x0002))                                                  # moteur au repos
        b0 = (base >> 12) + banques[0]; s = 0
        for w in mem[b0 << 12:(b0 + banques[1]) << 12].tolist(): s = (((s << 1) | (s >> 31)) + w) & 0xFFFFFFFF
        sommes.append(s)
        prog += [(S, b0, banques[1]), (C, s >> 16, s & 0xFFFF), (V, CERR, 0), (V, LOST, 0),
                 (W, BH, base >> 16), (W, BL, base & 0xFFFF), (L, STAT, 0x0800), (W, DISP, 1), (Z, STAT, 0x0008)]       # montrer cette image
        im = mem[base:base + LARG * HAUT].reshape(HAUT, LARG)
    prog.append((J, boucle, 0))
    assert sommes[0] == sommes[1], 'les deux images devraient etre egales'
    assert len(prog) <= 16384, len(prog)
    open(os.path.join(d, 'essai_prog.hex'), 'w').write('\n'.join('%x%04x%04x' % p for p in prog) + '\n')
    G.write_png(os.path.join(d, 'essai_image.png'), [[G.f16_rgb(int(p)) for p in l] for l in im])
    print('%d instructions, somme attendue %08X, %d banques' % (len(prog), sommes[0], banques[1]))
main()
