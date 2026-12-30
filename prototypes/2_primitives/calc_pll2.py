#!/usr/bin/env python3
"""Reglages PLL depuis 50 MHz avec les bornes que l'OUTIL applique a la GW5AST-LV138PG484AC1/I0 version C
(messages PA2078 : PFD 19-81,25 MHz ; PA1019 : VCO 650-1300 MHz). ODIV0 a une fraction /8 ; MDIV aussi."""
from fractions import Fraction as F
V={}
for i in (1,2):
    for fb in range(1,65):
        for m8 in range(16,1025):
            v=F(50,i)*fb*F(m8,8)
            if 650<=v<=1300:
                c=(m8%8!=0,i,fb,m8)
                if v not in V or c<V[v]: V[v]=c
def cherche(t,n=4):
    t=F(t); ent=[];fra=[]
    for v,c in V.items():
        q=v/t
        for o in {int(q),int(q)+1}:
            if 1<=o<=128: ent.append((abs(v/o/t-1),c,v,F(o)))
        for o in {F(int(q*8),8),F(int(q*8)+1,8)}:
            if 1<=o<=128 and o.denominator>1: fra.append((abs(v/o/t-1),c,v,o))
    ent.sort();fra.sort()
    for nom,l in (('ODIV entier (n''importe quelle sortie)',ent),('ODIV0 fractionnaire (CLKOUT0 seulement)',fra)):
        print('  '+nom)
        for e,(fr,i,fb,m8),v,o in l[:n]:
            f=v/o; print('    IDIV=%d PFD=%g FBDIV=%d MDIV=%g VCO=%.4f ODIV=%g -> %.6f MHz (%+.1f ppm)'%(i,50/i,fb,m8/8,float(v),float(o),float(f),float((f/t-1)*10**6)))
for t in ('371.25','74.25','126','25.2','25.175','48','24.75','148.5','50.4'):
    print('==== cible',t); cherche(t)
print('==== un seul VCO pour plusieurs horloges (ODIV entiers, tolerance 0,3 % video, exact USB 48)')
for v,(fr,i,fb,m8) in sorted(V.items()):
    if (v/48).denominator==1 and v/48<=128: print('  VCO %.3f (IDIV=%d MDIV=%g FBDIV=%d) : 48 = /%d ; sorties utiles :'%(float(v),i,m8/8,fb,v/48),', '.join('%.4g=/%d'%(float(v/o),o) for o in range(2,60) if (v/o) in map(F,(25,30,50,60,75,100,120,125,150,200)) or abs(v/o/F('25.2')-1)<F(3,1000) or abs(v/o/F('74.25')-1)<F(3,1000) or abs(v/o/F('371.25')-1)<F(3,1000)))
