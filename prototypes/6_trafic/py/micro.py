# Listes de commandes « une operation repetee », pour mesurer le cout de chaque operation. Ecrit w/micro/<nom>/{cmds,meta}.hex et w/micro/liste.txt (nom, n, unite, pixels)
import sys, os, random, math
import os.path; B = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.environ.get('OUTILS', B + '/../../coeurs/outils')); sys.dont_write_bytecode = True
import gfx_model as G
H = lambda c, p=0: (c << 8) | p
u = lambda v: v & 0xFFFF
E0, E1 = 0, 0x0E1000                      # ecrans A et B d'Irchystem (1280 x 720)
SURF = 0x202100                           # zone des fenetres
def cible(sel, a, w, h): return [H(1, sel), a >> 16, a & 0xFFFF, w, h]
def clear(p, c=0x4518, z=0): return [H(2, p), c, z]
def fill(x, y, w, h, c): return [H(3), u(x), u(y), w, h, c]
def line(x0, y0, x1, y1, c): return [H(4), u(x0), u(y0), u(x1), u(y1), c]
def blit(sx, sy, w, h, dx, dy, p=0): return [H(5, p), u(sx), u(sy), w, h, u(dx), u(dy)]
def state(v): return [H(9), v]
def key(v): return [H(6), v]
def tri2d(v): return G.tri_2d_mots(*v)
def tritex(v): return G.tri_tex_mots(*v)
OUT = []
def ecris(nom, pro, corps, n, unite, pix=0, x2=0, aff=E0, dw=1280, dh=720, mem=None):
    d = f'{B}/w/micro/{nom}'; os.makedirs(d, exist_ok=True)
    w = pro + corps
    open(d + '/cmds.hex', 'w').write('\n'.join('%04x' % (v & 0xFFFF) for v in w) + '\n')
    open(d + '/meta.hex', 'w').write('\n'.join('%08x' % v for v in [len(w), aff >> 1, dw, dh, x2, len(pro)]) + '\n')
    OUT.append(f'{nom}\t{n}\t{unite}\t{pix}')
R = random.Random(5)
EC = cible(0, E1, 1280, 720)
# ---- 2D ----
ecris('clear_ecran', EC, clear(1), 1, 'CLEAR 1280x720', 921600)
ecris('clear_cz_640x480', cible(0, SURF, 640, 480) + cible(1, SURF + 0x50000, 640, 480), clear(3), 1, 'CLEAR couleur+Z 640x480', 614400)
ecris('fill_640x480', EC, fill(100, 100, 640, 480, 0x1234), 1, 'FILL 640x480', 307200)
ecris('fill_100x100', EC, sum([fill(R.randrange(1100), R.randrange(600), 100, 100, i) for i in range(20)], []), 20, 'FILL 100x100', 10000)
ecris('fill_20x20', EC, sum([fill(R.randrange(1200), R.randrange(700), 20, 20, i) for i in range(200)], []), 200, 'FILL 20x20', 400)
ecris('fill_1x100', EC, sum([fill(R.randrange(1200), R.randrange(600), 1, 100, i) for i in range(60)], []), 60, 'FILL 1x100 (trait vertical)', 100)
src = cible(2, SURF, 640, 480)
ecris('blit_640x480', EC + src, blit(0, 0, 640, 480, 200, 100), 1, 'BLIT 640x480 aligne', 307200)
ecris('blit_640x480_dec', EC + src, blit(0, 0, 640, 480, 201, 100), 1, 'BLIT 640x480 decale', 307200)
ecris('blit_200x150', EC + src, sum([blit(R.randrange(400), R.randrange(300), 200, 150, R.randrange(1000), R.randrange(500)) for i in range(8)], []), 8, 'BLIT 200x150', 30000)
ecris('blit_16x16', EC + src, sum([blit(16 * (i % 40), 16 * (i // 40), 16, 16, R.randrange(1200), R.randrange(700)) for i in range(200)], []), 200, 'BLIT 16x16', 256)
ecris('blit_cle_12x17', EC + cible(2, 0x202000, 12, 17) + key(0xF81F), sum([blit(0, 0, 12, 17, R.randrange(1200), R.randrange(700), 1) for i in range(200)], []), 200, 'BLIT cle 12x17 (pointeur)', 204)
ecris('blit_defile', cible(0, SURF, 640, 480) + src, blit(0, 16, 640, 464, 0, 0), 1, 'BLIT defilement 640x464 (meme surface)', 640 * 464)
ecris('blit_transp_200x150', EC + src, sum([blit(R.randrange(400), R.randrange(300), 200, 150, R.randrange(1000), R.randrange(500), 2) for i in range(6)], []), 6, 'BLIT transparent 200x150', 30000)
ecris('line_oblique', EC, sum([line(100, 100 + 7 * i, 399, 140 + 7 * i, i) for i in range(40)], []), 40, 'LINE oblique 300x40', 300)
ecris('line_45', EC, sum([line(100 + 9 * i, 100, 299 + 9 * i, 299, i) for i in range(40)], []), 40, 'LINE 45 degres 200 px', 200)
ecris('line_vert', EC, sum([line(100 + 9 * i, 100, 100 + 9 * i, 299, i) for i in range(40)], []), 40, 'LINE verticale 200 px', 200)
ecris('line_horiz', EC, sum([line(100, 100 + i, 399, 100 + i, i) for i in range(80)], []), 80, 'LINE horizontale 300 px', 300)
ecris('line_courte', EC, sum([line(x, y, x + R.randrange(-20, 21), y + R.randrange(-20, 21), i) for i in range(300) for x, y in [(R.randrange(50, 1200), R.randrange(50, 650))]], []), 300, 'LINE courte (|dx|,|dy| <= 20)', 0)
# LINE_V : grille de sommets
pts = G.set_view_mots(16 * 640, 16 * 360, 256, 256, 1) + G.set_matrix_mots([16384, 0, 0, 0, 16384, 0, 0, 0, 16384], (0, 0, 256))
for n in range(256): pts += G.vertex_mots(n, (n % 16) * 30 - 240 + (n // 16) * 3, 200 - (n // 16) * 20 - (n % 16) * 4, 0, 0x07E0)
ecris('line_v', EC + pts, sum([G.line_v_mots(n, n + 1, n + 16) for n in range(240) if n % 16 != 15], []), 225, 'LINE_V (2 traits ~30 et ~20 px)', 50)
ecris('glyph', EC, sum([G.texte_mots(64, 100 + 16 * l, ''.join(chr(R.randrange(33, 126)) for _ in range(80))) for l in range(5)], []), 400, 'GLYPH opaque (80 car. par SET_TEXT)', 128)
ecris('glyph_t', EC, sum([G.texte_mots(64, 100 + 16 * l, ''.join(chr(R.randrange(33, 126)) for _ in range(80)), transparent=True) for l in range(5)], []), 400, 'GLYPH transparent', 45)
# ---- triangles : fenetre 640 x 480, plan Z a part (comme le modeleur) ----
ZB = SURF + 0x50000
base3 = cible(0, SURF, 640, 480) + cible(1, ZB, 640, 480) + clear(3, 0, 0)
def tris(aire, n, tex):
    c = math.sqrt(2 * aire); out = []; r = random.Random(9)
    for i in range(n):
        a = r.random() * 6.28; k = c / 1.316
        cx, cy = r.uniform(k, 640 - k), r.uniform(k, 480 - k); v = []
        for j in range(3):
            x = cx + k * 0.877 * math.cos(a + j * 2.094) ; y = cy + k * 0.877 * math.sin(a + j * 2.094)
            z = 1000 + 100 * i % 60000 if n < 500 else r.randrange(1000, 60000)
            t = (int(16 * x), int(16 * y), min(65535, 2000 + r.randrange(60000)), r.randrange(65536))
            v.append(t + ((r.randrange(64) * 256, r.randrange(64) * 256) if tex else ()))
        out.append(v)
    return out
MODES = [('plat', 0x0000, 0), ('gour', 0x0004, 0), ('zgour', 0x0007, 0), ('ztex', 0x0013, 1), ('ztexm', 0x0033, 1), ('gourm', 0x0024, 0)]
LT = cible(0, 0x3E0000, 64, 64) + clear(1, 0x7BEF) + [H(0x15, 0x0F), 0x3E, 0]
for aire, n in ((10, 400), (100, 300), (1000, 60), (30000, 4)):
    for m, st, tex in MODES:
        t = tris(aire, n, tex)
        ecris(f'tri_{m}_{aire}', (LT if tex else []) + base3 + state(st), sum([tritex(v) if tex else tri2d(v) for v in t], []), n, f'triangle {m} {aire} px', aire)
# maillage : surface de 40 x 30 x 2 triangles voisins (cas d'un objet 3D), Z + Gouraud
def maille(nx, ny, w, h, tex, amp=20):
    P = [[(int(16 * (30 + i * w / nx)), int(16 * (30 + j * h / ny + amp * math.sin(i * .5))), int(30000 + 8000 * math.sin(i * .7) * math.cos(j * .6)), R.randrange(65536), (i * 512) & 0x3FFF, (j * 512) & 0x3FFF) for i in range(nx + 1)] for j in range(ny + 1)]
    o = []
    for j in range(ny):
        for i in range(nx):
            a, b, c, d = P[j][i], P[j][i + 1], P[j + 1][i], P[j + 1][i + 1]
            for t in ((a, b, c), (b, d, c)): o += (tritex([v for v in t]) if tex else tri2d([v[:4] for v in t]))
    return o
ecris('maille_zgour', base3 + state(7), maille(40, 30, 560, 380, 0), 2400, 'maillage 2 400 triangles voisins Z+Gouraud', 89)
ecris('maille_ztex', LT + base3 + state(0x13), maille(40, 30, 560, 380, 1), 2400, 'maillage 2 400 triangles voisins Z+texture', 89)
ecris('maille_fine', base3 + state(7), maille(50, 30, 280, 190, 0, 8), 3000, 'maillage 3 000 triangles de 18 px Z+Gouraud', 18)
ecris('loadtex', EC, [H(0x15, 0x0F), 0x3E, 0] * 6, 6, 'LOAD_TEX 64x64', 4096)
open(B + '/w/micro/liste.txt', 'w').write('\n'.join(OUT) + '\n')
print(len(OUT), 'mesures')
