import sys; from res import lit
N=['bureau5','vague_lune','terminal','glisse','modele_piece','modele_sphere','voir_perso','demo_v2','demo_tex','demo_cube','maille_zgour','maille_fine','maille_ztex','tri_zgour_10','tri_zgour_100','tri_zgour_30000','tri_ztexm_100','tri_ztexm_1000','tri_gourm_100','blit_16x16','blit_200x150','blit_transp_200x150','fill_1x100','line_vert']
E=sys.argv[1:]; print('%-20s'%'', *['%16s'%e for e in E])
for n in N:
    r=[lit(e,n) for e in E]; h={x['h'] for x in r if x and x['h']}
    print('%-20s'%n,*['%16s'%('%d (%.2f)'%(x['cyc'],x['cyc']/r[0]['cyc']) if x and r[0] else '-') for x in r],'IMAGE DIFF' if len(h)>1 else 'image ok','RETARD' if any(x and x['late'] for x in r) else '')
