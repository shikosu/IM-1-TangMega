# balaye.py : options de hierarchie memoire sur les traces reelles (sim_cs). Temps total en cycles de 74,25 MHz, balayage 720p actif.
import subprocess,sys,os
from concurrent.futures import ThreadPoolExecutor
import os.path; B = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0,B+'/py'); from res import lit
G={'demos 3D':['demo_v2','demo_tex','demo_cube'],'bureau':['bureau5','vague_lune','terminal','glisse'],'modeleur':['modele_piece','modele_sphere'],'voir (3D Z)':['voir_perso'],
   'maillage Z':['maille_zgour'],'tri Z isoles':['tri_zgour_10','tri_zgour_100','tri_zgour_1000'],'BLIT 16x16':['blit_16x16']}
O=[('0 regroupement des ecritures seul (0 Kio)','kb=0 fill=0'),('0b + ecriture constante large','kb=0 fill=1'),
 ('1 cache 4 Kio','kb=4'),('1 cache 8 Kio','kb=8'),('1 cache 16 Kio (2 voies, 32 o)','kb=16'),('1 cache 32 Kio','kb=32'),('1 cache 64 Kio','kb=64'),
 ('2 16 Kio, 1 voie','kb=16 ways=1'),('2 16 Kio, 4 voies','kb=16 ways=4'),('3 16 Kio, lignes de 64 o','kb=16 lb=64'),
 ('4 separes : couleur 8 + Z 8','kb=8 kbz=8'),('5 16 Kio + indice travee suivante','kb=16 pf=3'),('5 16 Kio + rangee suivante','kb=16 pf=2'),('5 16 Kio + prechargement parfait','kb=16 pf=4'),
 ('6 16 Kio, tuiles 4x4','kb=16 tuile=1'),('6 16 Kio, tuiles 8x2','kb=16 tuile=2'),('7 16 Kio + plan Z en BSRAM','kb=16 zbsram=1'),('8 16 Kio + effacement rapide','kb=16 efface=1'),
 ('9 128 bits par paquet, 16 Kio','kb=16 bw=16'),('10 16 Kio, sans ecriture constante','kb=16 fill=0')]
def un(a): 
    n,o,L=a; r=subprocess.run([B+'/w/sim_cs',f'{B}/w/bin/{n}.bin',*o.split(),f'L={L}','miss=%s'%os.environ.get('MISS','12'),'tref=35','scan=1'],capture_output=True,text=True).stdout.split(); return float(r[0]),float(r[1])
if __name__=='__main__':
    L=sys.argv[1]; g={k:[n for n in v if os.path.exists(f'{B}/w/bin/{n}.bin')] for k,v in G.items()}; g={k:v for k,v in g.items() if v}
    print('L = %s cycles ; temps / SDRAM actuelle (balayage actif) ; (taux de succes)'%L); print('%-42s'%'', *['%15s'%k for k in g])
    ref={k:sum((lit('sd1',n) or {'cyc':0})['cyc'] for n in v) for k,v in g.items()}
    with ThreadPoolExecutor(4) as ex:
        for nom,o in O:
            r={k:list(ex.map(un,[(n,o,L) for n in v])) for k,v in g.items()}
            print('%-42s'%nom, *['%8s (%2.0f %%)'%('%.3f'%(sum(x[0] for x in r[k])/ref[k]) if ref[k] else '-', 100*sum(x[1] for x in r[k])/len(r[k])) for k in g])
