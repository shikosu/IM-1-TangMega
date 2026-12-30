import sys,os,re
import os.path; B = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def lit(e,n):
    try: t=open(f'{B}/w/res/{e}/{n}.txt').read()
    except OSError: return None
    m=re.search(r'^CYC (.*)$',t,re.M)
    if not m: return None
    v=m.group(1).split(); d={'cyc':int(v[0])}
    for k,x in zip(v[1::2],v[2::2]): d[k]=int(x)
    d['g']={int(a):(int(b),int(c)) for a,b,c in re.findall(r'GENRE (\d+) rafales (\d+) mots (\d+)',t)}
    h=re.search(r'HASH (\w+)',t); d['h']=h and h.group(1)
    f=re.search(r'FENETRE ecr n (\d+) moy (\d+) max (\d+) ; lect n (\d+) moy (\d+) max (\d+) ; h (\w+)',t); d['f']=f and f.groups()
    return d
if __name__=='__main__':
    L=[l.rstrip('\n').split('\t') for l in open(B+'/w/micro/liste.txt')]
    es=sys.argv[1:]
    print('%-44s'%'operation', *['%10s'%e for e in es])
    for n,k,u,p in L:
        k=int(k); r=[lit(e,n) for e in es]
        hs={x['h'] for x in r if x and x['h']}
        print('%-44s'%u, *['%10s'%('%.1f'%(x['cyc']/k) if x else '-') for x in r], ' ', *(['%.2f'%(x['cyc']/r[0]['cyc']) if x and r[0] else '-' for x in r[1:]]), '' if len(hs)<2 else 'IMAGE DIFFERENTE', 'late %s'%[x['late'] for x in r if x] if any(x and x['late'] for x in r) else '')
