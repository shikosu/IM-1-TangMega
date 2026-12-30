import os, sys, time
W = os.path.dirname(os.path.abspath(__file__))
os.environ['IM1_DIR'] = W + '/im1k_v2'; os.environ['IM1_CARTE'] = 'v2lv'
sys.path.insert(0, W + '/Irchystem/tests/os'); sys.dont_write_bytecode = True
import banc as BA
O = W + '/Irchystem/build/os/'
def essai(miss, hz, apps, nom):
    fic = {a + '.IRX': O + a + '.IRX' for a in ('BUREAUX','HORLOGE','TERMINAL','VAGUE','LUNE')}
    fic['TERMINAL.BK2'] = O + 'TERMINAL.BK2'
    BA.BUILD = W + '/sortie'
    b = BA.Banc(O + 'IRCHYS.IMX', fic, apps, nom=nom)
    c = b.cpu; c.cache_miss = miss
    # hz : fréquence du CPU, l'image reste à 60 Hz seulement si l'émulateur suit (420 000 cycles en dur) : ici 25,2 MHz seulement
    b.demarrer(); b.images(400)
    n0, t0, i0 = len(b.gfx.cmd_log), c.cycles, c.instr
    b.images(180)
    log = b.gfx.cmd_log[n0:]
    import carte as CA
    sw = sum(1 for d in CA.decoder(log) if d[1] == 7)
    dt = (c.cycles - t0) / 25.2e6
    return sw / dt, len(log) / dt, (c.instr - i0) / (c.cycles - t0)
if __name__ == '__main__':
    m = int(sys.argv[1]); quoi = sys.argv[2]
    L = {'LV': ['Vague=VAGUE.IRX','Lune=LUNE.IRX'], 'V': ['Vague=VAGUE.IRX'], 'TOUT': None}[quoi]
    d = open(O + 'DEMARRE.TXT', encoding='latin-1').read().split('\n') if L is None else None
    demarre = [x.strip() for x in d if x.strip()] if L is None else L
    t = time.time(); r = essai(m, 0, demarre, 'b%d%s' % (m, quoi))
    print('%-5s ligne absente %3d cycles : %5.1f SWAP/s, %7.0f mots GFX_CMD/s, %.3f instr/cycle  (%.0f s)' % (quoi, m, *r, time.time() - t))
