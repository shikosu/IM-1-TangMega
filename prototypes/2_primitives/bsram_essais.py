#!/usr/bin/env python3
"""Inference de memoires : le meme petit Verilog sur GW2AR-18C et GW5AST-138C. Lit le rapport (BSRAM) et le modele .vo que Gowin
ecrit avec -gen_verilog_sim_netlist 1 (WRITE_MODE, BIT_WIDTH)."""
import subprocess, pathlib, re, collections, sys
W=pathlib.Path(__file__).resolve().parent
GW='/private/tmp/claude-501/s/053969872706/scratchpad/outils/gw_build.sh'
H='module t(input clk, input clk2, input [%d:0] aa, input [%d:0] ab, input [%d:0] da, input [%d:0] db, input wa, input wb, output reg [%d:0] qa, output reg [%d:0] qb);\n reg [%d:0] m [0:%d];\n'
def h(A,D): return H%(A-1,A-1,D-1,D-1,D-1,D-1,D-1,(1<<A)-1)
T={
 # port A lecture seule, port B normal (comme im1r_ram, 32 K x 16)
 'ram32k_normal': h(15,16)+' always @(posedge clk) qa<=m[aa];\n always @(posedge clk) if(wb) m[ab]<=db; else qb<=m[ab];\nendmodule\n',
 # vrai double port, les deux en mode normal (comme im1r_dcache)
 'dpb_normal':    h(10,16)+' always @(posedge clk) if(wa) m[aa]<=da; else qa<=m[aa];\n always @(posedge clk) if(wb) m[ab]<=db; else qb<=m[ab];\nendmodule\n',
 # un seul port, ancienne valeur rendue pendant l ecriture (lecture avant ecriture)
 'sp_rbw':        h(10,16)+' always @(posedge clk) begin if(wa) m[aa]<=da; qa<=m[aa]; end\n always @(posedge clk) qb<=0;\nendmodule\n',
 # vrai double port, lecture avant ecriture sur les deux ports
 'dpb_rbw':       h(10,16)+' always @(posedge clk) begin if(wa) m[aa]<=da; qa<=m[aa]; end\n always @(posedge clk) begin if(wb) m[ab]<=db; qb<=m[ab]; end\nendmodule\n',
 # un seul port, nouvelle valeur (write-through)
 'sp_wt':         h(10,16)+' always @(posedge clk) begin if(wa) begin m[aa]<=da; qa<=da; end else qa<=m[aa]; end\n always @(posedge clk) qb<=0;\nendmodule\n',
 # semi double port, une horloge, 512 x 32 et 512 x 36 et 1024 x 18
 'sdp_512x32':    h(9,32)+' always @(posedge clk) begin if(wa) m[aa]<=da; qb<=m[ab]; end\n always @(posedge clk) qa<=0;\nendmodule\n',
 'sdp_512x36':    h(9,36)+' always @(posedge clk) begin if(wa) m[aa]<=da; qb<=m[ab]; end\n always @(posedge clk) qa<=0;\nendmodule\n',
 'sdp_1024x18':   h(10,18)+' always @(posedge clk) begin if(wa) m[aa]<=da; qb<=m[ab]; end\n always @(posedge clk) qa<=0;\nendmodule\n',
 'sdp_4096x16':   h(12,16)+' always @(posedge clk) begin if(wa) m[aa]<=da; qb<=m[ab]; end\n always @(posedge clk) qa<=0;\nendmodule\n',
 # deux horloges
 'sdp_2clk':      h(9,32)+' always @(posedge clk) if(wa) m[aa]<=da;\n always @(posedge clk2) qb<=m[ab];\n always @(posedge clk) qa<=0;\nendmodule\n',
 # vrai double port 512 x 32 (interdit : 16/18 bits au plus par port)
 'dpb_512x32':    h(9,32)+' always @(posedge clk) if(wa) m[aa]<=da; else qa<=m[aa];\n always @(posedge clk) if(wb) m[ab]<=db; else qb<=m[ab];\nendmodule\n',
}
DEV={'GW2AR':'set_device -device_version C GW2AR-LV18QN88C8/I7','GW5AST':'set_device -device_version C GW5AST-LV138PG484AC1/I0'}
for n in (sys.argv[1:] or T):
    for dv,sd in DEV.items():
        if n=='ram32k_normal' and False: continue
        d=W/'bsram_essais'/(n+'_'+dv); d.mkdir(exist_ok=True); (d/'t.v').write_text(T[n])
        # broches virtuelles : on enveloppe pour ne pas manquer d'E/S (registres a decalage)
        A,D=[int(x)+1 for x in re.search(r'\[(\d+):0\] aa.*?\[(\d+):0\] da',T[n]).groups()]
        top=f'''module sommet(input clk, input clk2, input si, output reg so);
 reg [{2*A+2*D+1}:0] e; wire [{D-1}:0] qa,qb; reg [{2*D-1}:0] s; reg [7:0] k;
 always @(posedge clk) begin e<={{e[{2*A+2*D}:0],si}}; k<=k+1; s<=(k==0)?{{qa,qb}}:{{s[{2*D-2}:0],1'b0}}; so<=s[{2*D-1}]; end
 t u(.clk(clk),.clk2(clk2),.aa(e[{A-1}:0]),.ab(e[{2*A-1}:{A}]),.da(e[{2*A+D-1}:{2*A}]),.db(e[{2*A+2*D-1}:{2*A+D}]),.wa(e[{2*A+2*D}]),.wb(e[{2*A+2*D+1}]),.qa(qa),.qb(qb));
endmodule
'''
        (d/'s.v').write_text(top)
        (d/'b.tcl').write_text(f'{sd}\nadd_file {d}/t.v\nadd_file {d}/s.v\nset_option -top_module sommet\nset_option -output_base_name t\nset_option -gen_verilog_sim_netlist 1\nset_option -print_all_synthesis_warning 1\nrun all\n')
        subprocess.run(['rm','-rf',str(d/'impl')])
        j=subprocess.run(['sh',GW,str(d/'b.tcl'),str(d)],capture_output=True,text=True).stdout; (d/'journal.txt').write_text(j)
        vo=next((d/'impl/pnr').glob('*.vo'),None) if (d/'impl/pnr').exists() else None
        r='REFUSE'
        if vo:
            t=vo.read_text(errors='replace'); c=collections.Counter()
            for m in re.finditer(r'\n\s*(SP|SPX9|SDPB|SDPX9B|DPB|DPX9B|pROM|pROMX9|SDP36KE)\s+(\S+)\s*\(',t):
                p=dict(re.findall(r'defparam\s+'+re.escape(m.group(2))+r'\s*\.(\w+)\s*=\s*([^;]+);',t)); c[(m.group(1),tuple((k,p[k]) for k in ('BIT_WIDTH','BIT_WIDTH_0','BIT_WIDTH_1','WRITE_MODE','WRITE_MODE0','WRITE_MODE1','READ_MODE0') if k in p))]+=1
            r=' ; '.join('%d %s %s'%(v,k[0],' '.join('%s=%s'%x for x in k[1])) for k,v in c.items())
            rp=(next((d/'impl/pnr').glob('*.rpt.txt'))).read_text(errors='replace'); L=re.search(r'Logic\s+\|\s*(\d+)',rp); r+='  [logique %s]'%(L.group(1) if L else '?')
        er=[l.strip()[:200] for l in j.splitlines() if 'ERROR' in l or ('WARN' in l and ('RAM' in l or 'rite' in l))]
        print('%-14s %-7s %s'%(n,dv,r)); [print('        ',e) for e in er[:4]]
