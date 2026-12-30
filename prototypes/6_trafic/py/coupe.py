# coupe.py : garde les k premieres images (SWAP) d'une scene -> w/sc/<nom>
import sys, os
import os.path; B = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0,B+'/os/im1k_v2/outils'); sys.dont_write_bytecode=True
import gfx_model as G
LEN=dict(G.LONGUEURS_LV); LEN.update({0x0A:5,0x0B:1,0x17:4,0x18:7,0x19:2,0x1C:2})
for a in sys.argv[1:]:
    n,k=a.split(':'); k=int(k); d=f'{B}/w/scenes/{n}'; o=f'{B}/w/sc/{n}'; os.makedirs(o,exist_ok=True)
    w=[int(x,16) for x in open(d+'/cmds.hex')]; m=[int(x,16) for x in open(d+'/meta.hex')]
    i=m[5]; s=0
    # on commence apres le premier SWAP (image entiere)
    deb=None
    while i<len(w):
        c=w[i]>>8; L=LEN.get(c,1); i+=L
        if c==7:
            s+=1
            if deb is None: deb=i
            if s==k+1: break
    w=w[:i]; m[0]=len(w); m[5]=deb
    open(o+'/cmds.hex','w').write('\n'.join('%04x'%x for x in w)+'\n'); open(o+'/meta.hex','w').write('\n'.join('%08x'%x for x in m)+'\n')
    if os.path.lexists(o+'/mem.bin'): os.remove(o+'/mem.bin')
    os.symlink(d+'/mem.bin',o+'/mem.bin'); print(n,'images',s-1,'mots',i-deb,'prologue',deb)
