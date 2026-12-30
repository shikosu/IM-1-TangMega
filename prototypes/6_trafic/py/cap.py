# Capture de scenes reelles d'Irchystem dans l'emulateur (copie) : memoire de la carte graphique au debut + mots de GFX_CMD de N images.
import os, sys, time
import os.path; B = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IR = B + '/os/Irchystem'
os.environ['IM1_DIR'] = B + '/os/im1k_v2'; os.environ['IM1_CARTE'] = 'v2lv'; QUOI = sys.argv[1]; sys.argv = sys.argv[:1]; os.environ['IM1RAPIDE_LIB'] = B + '/w/lib_%s.dylib' % QUOI
sys.dont_write_bytecode = True
sys.path.insert(0, IR + '/tests/os'); sys.path.insert(0, B + '/os/im1k_v2/outils')
import numpy as np
import banc as BA
import carte as CA
import gfx_model as G
BA.BUILD = B + '/w/bancs'
O = IR + '/build/os/'
LEN = dict(G.LONGUEURS_LV); LEN.update(CA.V2_LONGUEURS)

def decode(m, i, fin):
    n = LEN.get(m[i] >> 8, 1)
    return n if i + n <= fin else 0

def prologue(log, fin, mem):
    """commandes d'etat qui remettent le moteur dans l'etat ou il est apres log[:fin] ; les listes de CALL sont suivies"""
    cib = {}; key = st = mat = vue = txt = tex = None; load = {}; vert = {}
    def suit(mots, a, b, prof):
        nonlocal key, st, mat, vue, txt, tex
        i = a
        while i < b:
            n = decode(mots, i, b)
            if not n: break
            c, p, w = mots[i] >> 8, mots[i] & 255, [int(x) for x in mots[i:i + n]]
            if c == 1: cib[p & 3] = w
            elif c == 6: key = w
            elif c == 9: st = w
            elif c == 0x11: mat = w
            elif c == 0x12: vue = w
            elif c == 0x0A: txt = w
            elif c == 0x1C: tex = w
            elif c == 0x15: load[(tuple(tex) if tex else None)] = w
            elif c in (0x13, 0x18): vert[p] = (mat, vue, w)
            elif c == 0x17 and not prof:
                base = ((w[1] & 0x3F) << 16) | w[2]; suit(mem[base:base + w[3]], 0, w[3], 1)
            i += n
        return i
    suit(log, 0, fin, 0)
    o = []
    for t, w in load.items(): o += (list(t) if t else []) + w
    m0 = v0 = None
    for k, (m, v, w) in vert.items():
        if v is not v0 and v: o += v; v0 = v
        if m is not m0 and m: o += m; m0 = m
        o += w
    for w in (vue, mat, tex, txt, key, st): o += w or []
    for w in cib.values(): o += w
    return o

def capture(b, nom, swaps=6, maxi=240, pendant=None):
    """de maintenant a `swaps` SWAP plus tard"""
    g = b.gfx; ev = []
    g.settle()
    log = g.cmd_log; pend = len(g.cmds); deb = len(log) - pend
    mem = np.frombuffer(g._flat, dtype=np.uint16).copy()
    ow, orr = g.win_write, g.win_read
    def ww(a, v): ev.append(('W', a)); return ow(a, v)
    def wr(a): ev.append(('R', a)); return orr(a)
    g.win_write, g.win_read = ww, wr
    c0 = b.cpu.cycles; d = g.display_state(b.cpu.cycles)[:5]
    n = 0
    for k in range(maxi):
        if pendant: pendant(k)
        b.images(1); log = g.cmd_log
        # compter les SWAP
        i = deb; n = 0; fin = deb
        while i < len(log):
            m = decode(log, i, len(log))
            if not m: break
            if log[i] >> 8 == 7:
                n += 1
                if n == swaps: fin = i + m; break
            i += m
        if n >= swaps: break
    if n < swaps: fin = i
    del g.win_write, g.win_read
    nimg = (b.cpu.cycles - c0) / BA.F
    corps = [int(x) for x in log[deb:fin]]
    pro = prologue(log, deb, mem)
    dd = f'{B}/w/scenes/{nom}'; os.makedirs(dd, exist_ok=True)
    w = pro + corps
    open(dd + '/cmds.hex', 'w').write('\n'.join('%04x' % x for x in w) + '\n')
    aff = (d[1] << 16) | d[2]
    open(dd + '/meta.hex', 'w').write('\n'.join('%08x' % v for v in [len(w), aff >> 1, d[3], d[4], (d[0] >> 2) & 1, len(pro)]) + '\n')
    m32 = np.empty(1 << 22, dtype='>u2'); m32[0::2] = mem[1::2]; m32[1::2] = mem[0::2]; m32.tofile(dd + '/mem.bin')
    # bilan par commande
    h = {}; i = 0
    while i < len(corps):
        m = decode(corps, i, len(corps)) or 1
        h[corps[i] >> 8] = h.get(corps[i] >> 8, 0) + 1; i += m
    msg = '%s : %d mots, prologue %d, %d SWAP en %.1f images de 1/60 s ; fenetre W %d R %d ; codes %s ; affichage %s' % (nom, len(corps), len(pro), n, nimg,
        sum(e[0] == 'W' for e in ev), sum(e[0] == 'R' for e in ev), {'%02X' % k: v for k, v in sorted(h.items())}, d)
    print(msg, flush=True); open(dd + '/info.txt', 'w').write(msg + '\n')
    # image pour controle
    from PIL import Image
    e = np.asarray(b.ecran()); Image.fromarray(np.stack([e >> 16 & 255, e >> 8 & 255, e & 255], -1).astype(np.uint8)).save(dd + '/ecran.png')

def bureau(demarre, extra=()):
    fic = {a + '.IRX': O + a + '.IRX' for a in ('BUREAUX', 'HORLOGE', 'TERMINAL', 'VAGUE', 'LUNE')}
    fic['TERMINAL.BK2'] = O + 'TERMINAL.BK2'
    for n, p in extra: fic[n] = p
    return BA.Banc(O + 'IRCHYS.IMX', fic, demarre, nom='cap%d' % os.getpid())

def main(q):
    if q == 'bureau':
        b = bureau(['Bureaux=BUREAUX.IRX', 'Horloge=HORLOGE.IRX', 'Terminal=TERMINAL.IRX', 'Vague=VAGUE.IRX', 'Lune=LUNE.IRX'])
        b.demarrer(); b.images(400); capture(b, 'bureau5', 8)
        b.taper('aide\n'); b.images(2); capture(b, 'terminal', 8, 60)
        # glisser la fenetre du dessus : le pointeur est au centre ; on prend la barre d'une fenetre
        b.bouger(-(640 - 300), -(360 - 50)); b.images(3); b.bouton(1)
        capture(b, 'glisse', 8, 60, lambda k: b.souris(9, 5, 1))
    elif q == 'lune':
        b = bureau(['Vague=VAGUE.IRX', 'Lune=LUNE.IRX']); b.demarrer(); b.images(400); capture(b, 'vague_lune', 10)
    elif q == 'glisse':
        b = bureau(['Bureaux=BUREAUX.IRX', 'Horloge=HORLOGE.IRX', 'Terminal=TERMINAL.IRX', 'Vague=VAGUE.IRX', 'Lune=LUNE.IRX']); b.demarrer(); b.images(400)
        b.bouger(-150, -212); b.images(3); b.bouton(1); b.images(3)
        for k in range(12): b.souris(9, 5, 1); b.images(1)
        capture(b, 'glisse', 8, 60, lambda k: b.souris(9, 5, 1))
    elif q == 'demos':
        X = '/Users/shikosu/Documents/IM-1-irchystem/build/v2_lignev/lignev/exemples/'
        for nom, f in (('demo_v2', 'GFX_V2.IMX'), ('demo_tex', 'GFX_TEX.IMX'), ('demo_cube', 'GFX_CUBE.IMX')):
            b = BA.Banc(O + 'IRCHYS.IMX', {f: X + f}, [], nom='cap' + nom); print(b.demarrer('RUN ' + f), flush=True)
            for k in range(60):
                b.images(10); n = sum(1 for x in b.gfx.cmd_log if x in (0x700, 0x701))
                if n >= 40: break
            capture(b, nom, 3, 60)
    elif q == 'modele':
        sys.path.insert(0, IR + '/tests/modele'); os.makedirs(IR + '/build/modele/sortie', exist_ok=True)
        import mesure as M
        for nom, t in (('modele_piece', open(IR + '/build/modele/PIECE.OBJ', encoding='latin-1').read()), ('modele_sphere', M.obj(*M.sphere(16, 15)))):
            s = M.M('mes_' + nom, {'A.OBJ': t}); s.touche(M.ENTREE); s.b.images(60)
            s.b.touche(M.ESPACE); s.b.images(100); capture(s.b, nom, 6)
    elif q == 'voir':
        sys.path.insert(0, IR + '/tests/voir'); V = '/Users/shikosu/Documents/Irchystem/build/voir/'
        import banc_voir as W
        W.SORTIE = BA.BUILD = B + '/w/bancs'; W.PROG = V + 'VOIR.IRX'
        for nom, f in (('voir_perso', 'PERSO.V3D'), ('voir_persol', 'PERSOL.V3D'), ('voir_origine', 'ORIGINE.V3D')):
            e = W.Ecran(nom, {f: V + f}); print(e.noms()); e.touche(W.ENTREE); print(e.attend('triangles', 200), e.bandeau())
            b = e.b; e.tape(' ', 90); print(e.bandeau()); capture(b, nom, 3 if 'orig' in nom else 4, 120); b.images(120); print(e.bandeau())
if __name__ == '__main__':
    t = time.time(); main(QUOI); print('%.0f s' % (time.time() - t))
