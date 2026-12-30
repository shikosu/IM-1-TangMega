# trace.py : trace texte du banc -> binaire pour sim_cs, et statistiques de trafic
import sys, struct, collections, json
NOMS={0:'tri Z lu',1:'tri couleur lue',2:'tri couleur ecrite',3:'tri Z ecrit',4:'CLEAR couleur',5:'CLEAR Z',6:'FILL_RECT/ligne horiz.',7:'GLYPH',8:'LINE',9:'BLIT source lue',10:'BLIT dest. lue',11:'BLIT ecrit',12:'LOAD_TEX',13:'liste CALL',15:'autre'}
def lit(f):
    R=[]; tb=zb=tw=0; deb=None; fin=0; att=collections.deque(); H=[]
    for l in open(f):
        c=l[0]
        if c=='M':
            q=att[0]; q['m'].append(int(l[1:])); 
            if len(q['m'])==q['len']: att.popleft()
        elif c=='H':
            p=l.split(); H.append((int(p[1]),p[2])); tb,zb,tw=int(p[3]),int(p[4]),int(p[5]); deb=deb if deb is not None else int(p[1])
        elif c=='F': fin=int(l.split()[1])
        else:
            p=l.split(); ip=int(p[0])
            if ip!=2: continue
            q=dict(dem=int(p[1]),ack=int(p[2]),we=int(p[3]),addr=int(p[4],16),len=int(p[5]),genre=int(p[6]),tb=tb,zb=zb,tw=tw,m=[]); R.append(q)
            if q['we']: att.append(q)
    return R,deb,fin,H
def ecrit(R,deb,fin,o):
    with open(o,'wb') as f:
        f.write(struct.pack('3i',len(R),deb,fin))
        for q in R:
            m=bytes(q['m'][:64]); m+=bytes(64-len(m))
            f.write(struct.pack('iiiIihhIII64s',q['dem'],q['ack'],q['ack']+q['len']-1,q['addr'],q['len'],q['we'],q['genre'],q['tb'],q['zb'],q['tw'],m))
if __name__=='__main__':
    import os.path; B = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    for a in sys.argv[1:]:
        R,deb,fin,H=lit(a+'/trace.txt'); n=a.rstrip('/').split('/')[-1]; ecrit(R,deb,fin,f'{B}/w/bin/{n}.bin')
        T=collections.Counter(); K=collections.Counter(); Lg=collections.defaultdict(collections.Counter); px=collections.Counter()
        for q in R:
            g=q['genre']; T[g]+=q['len']; K[g]+=1; Lg[g][q['len']]+=1
            if q['we']: px[g]+=sum((not x&1)+(not x&2) for x in q['m'])
        tot=sum(T.values()); print(f'== {n} : {len(R)} rafales, {tot} mots de 32 bits, {fin-deb} cycles (ideal), {len(H)} commandes')
        for g,w in T.most_common():
            lg=sorted(Lg[g].elements()); print(f'   {NOMS[g]:24s} {K[g]:7d} rafales  {w:8d} mots ({100*w/tot:4.1f} %)  longueur med {lg[len(lg)//2]:3d} moy {w/K[g]:5.1f}   utile {100*px[g]/2/w if px[g] else 100:5.1f} %')
