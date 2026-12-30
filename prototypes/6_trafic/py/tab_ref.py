# tab_ref.py : tableau « reference » du rapport, en Markdown
from res import lit,B
L=[l.rstrip('\n').split('\t') for l in open(B+'/w/micro/liste.txt')]
f=lambda x,k: '–' if x is None else ('%.0f'%(x['cyc']/k) if x['cyc']/k>=1000 else '%.1f'%(x['cyc']/k)).replace('.',',')
print('| Opération | Calcul seul | SDRAM sans écran | **SDRAM + écran 720p** | Prototype + écran | Temps proto / SDRAM |\n|---|---|---|---|---|---|')
for n,k,u,p in L:
    k=int(k); a,b,c=lit('id0',n),lit('sd0',n),lit('sd1',n); d=lit('u30',n) or lit('t30',n)
    print('|',u,'|',f(a,k),'|',f(b,k),'| **'+f(c,k)+'** |',f(d,k),'|',('× %.2f'%(d['cyc']/c['cyc'])).replace('.',',') if d and c else '–','|')
