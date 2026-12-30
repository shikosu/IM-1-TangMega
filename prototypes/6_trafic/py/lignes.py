# lignes.py : taille des lignes de cache avec les valeurs MESUREES de la DDR3 (latence 26 cycles de 10 ns, ligne changee 7 en lecture et 10 en ecriture, rafraichissement 28)
import balaye as b, subprocess, os
from concurrent.futures import ThreadPoolExecutor
def un(a):
    n,o=a; r=subprocess.run([b.B+'/w/sim_cs',f'{b.B}/w/bin/{n}.bin',*o.split(),'L=29','miss=7','missw=10','tref=28','scan=1'],capture_output=True,text=True).stdout.split(); return float(r[0]),float(r[1])
g={k:[n for n in v if os.path.exists(f'{b.B}/w/bin/{n}.bin')] for k,v in b.G.items()}; ref={k:sum(b.lit('sd1',n)['cyc'] for n in v) for k,v in g.items()}
print('%-40s'%'temps / SDRAM (taux de succes)',*['%14s'%k for k in g])
O=[('sans cache, ecritures groupees','kb=0')]+[(f'{kb} Kio, lignes de {lb} o'+(', rangee suiv.' if pf==2 else ''),f'kb={kb} lb={lb} pf={pf}') for kb in (16,32) for pf in (1,2) for lb in (32,64,128,256)]+[('16 Kio 4 voies, 128 o','kb=16 lb=128 ways=4'),('16 Kio 4 voies, 128 o, rangee suiv.','kb=16 lb=128 ways=4 pf=2'),('16 Kio 32 o, prechargement parfait','kb=16 lb=32 pf=4')]
with ThreadPoolExecutor(3) as ex:
    for nom,o in O:
        r={k:list(ex.map(un,[(n,o) for n in v])) for k,v in g.items()}
        print('%-40s'%nom,*['%7s (%2.0f %%)'%('%.3f'%(sum(x[0] for x in r[k])/ref[k]),100*sum(x[1] for x in r[k])/len(r[k])) for k in g],flush=True)
