#!/usr/bin/env python3
"""syn.py <nom> : lance UNE synthese + placement-routage sur GW5AST-LV138PG484AC1/I0 (device_version C) et resume les rapports.
Les essais sont decrits dans ESSAIS. Resultats : runs/<nom>/ (build.tcl, contraintes.sdc, journal.txt, impl/...)."""
import sys, subprocess, pathlib, re, time
W=pathlib.Path(__file__).resolve().parent
GW='/private/tmp/claude-501/s/053969872706/scratchpad/outils/gw_build.sh'
COM=[W/'commun/pll_mega.v', W/'commun/pll_init.v']
def mhz(f): return 1000.0/f
def sdc_cpu(f): return f"""create_clock -name clk50 -period 20 [get_ports {{clk27}}]
create_clock -name clk_pix -period {mhz(f):.4f} [get_pins {{u_clkdiv/CLKOUT}}]
set_clock_groups -asynchronous -group [get_clocks {{clk50}}] -group [get_clocks {{clk_pix}}]
"""
def sdc_cpu1(f): return f"""create_clock -name clk50 -period 20 [get_ports {{clk27}}]
create_clock -name clk_pix -period {mhz(f):.4f} [get_pins {{u_clkdiv/CLKOUT}}]
create_clock -name clk_ser -period {mhz(f*5):.4f} [get_pins {{pll_tmds/u_pll/CLKOUT0}}]
set_clock_groups -asynchronous -group [get_clocks {{clk50}}] -group [get_clocks {{clk_pix clk_ser}}]
"""
def sdc_es(fb,fu): return f"""create_clock -name clk50 -period 20 [get_ports {{clk27}}]
create_clock -name bus_clk -period {mhz(fb):.4f} [get_ports {{bus_clk}}]
create_clock -name clk_usb -period {mhz(fu):.4f} [get_pins {{pll_usb/u_pll/CLKOUT0}}]
set_clock_groups -asynchronous -group [get_clocks {{clk50}}] -group [get_clocks {{bus_clk}}] -group [get_clocks {{clk_usb}}]
"""
def sdc_gfx(fc,fp,fb): return f"""create_clock -name clk50 -period 20 [get_ports {{clk27}}]
create_clock -name bus_clk -period {mhz(fb):.4f} [get_ports {{bus_clk}}]
create_clock -name clk_core -period {mhz(fc):.4f} [get_pins {{pll_core/u_pll/CLKOUT0}}]
create_clock -name clk_ser -period {mhz(fp*5):.4f} [get_pins {{pll_vid/u_pll/CLKOUT0}}]
create_clock -name clk_pix -period {mhz(fp):.4f} [get_pins {{u_clkdiv/CLKOUT}}]
set_clock_groups -asynchronous -group [get_clocks {{clk50}}] -group [get_clocks {{bus_clk}}] -group [get_clocks {{clk_core}}] -group [get_clocks {{clk_ser clk_pix}}]
"""
def sdc_trio(fcpu,fusb,fp,fc): return f"""create_clock -name clk50 -period 20 [get_ports {{clk50}}]
create_clock -name clk_cpu -period {mhz(fcpu):.4f} [get_pins {{pll_cpu/u_pll/CLKOUT0}}]
create_clock -name clk_usb -period {mhz(fusb):.4f} [get_pins {{pll_usb/u_pll/CLKOUT0}}]
create_clock -name clk_ser -period {mhz(fp*5):.4f} [get_pins {{pll_vid/u_pll/CLKOUT0}}]
create_clock -name clk_pix -period {mhz(fp):.4f} [get_pins {{u_clkdiv/CLKOUT}}]
create_clock -name clk_core -period {mhz(fc):.4f} [get_pins {{pll_core/u_pll/CLKOUT0}}]
set_clock_groups -asynchronous -group [get_clocks {{clk50}}] -group [get_clocks {{clk_cpu}}] -group [get_clocks {{clk_usb}}] -group [get_clocks {{clk_ser clk_pix}}] -group [get_clocks {{clk_core}}]
"""
def gfx(d): return [W/d/'gfx'/f for f in ('gfx_ref.v','video_gfx.v','tmds_gfx.v','sdram_gfx.v','moteur_gfx.v','tri_gfx.v','geo_gfx.v')]
CPU0=[W/'src_cpu/im1_ref_vid0.v']; CPUR=[W/'src_cpu/im1_ref_rapide.v']; CPU1=[W/'src_cpu/im1_ref_vid1.v']
ES=[W/'src_es'/f for f in ('es_ref.v','usb_host_es.v','audio_es.v')]
P1='set_option -place_option 1\nset_option -route_option 1\n'
P2='set_option -place_option 2\nset_option -route_option 1\n'
P0='set_option -place_option 0\nset_option -route_option 0\n'
P3='set_option -place_option 3\nset_option -route_option 1\n'
P4='set_option -place_option 4\nset_option -route_option 1\n'
TRIO=[W/'trio/trio_top.v']+CPUR+ES+gfx('src_gfx')
ESSAIS={
 'trio':         (TRIO,'trio_top',sdc_trio(25.2,48,74.25,74.25),P1,W/'commun/hdmi_tlvds_trio.cst'),
 'trio_p2':      (TRIO,'trio_top',sdc_trio(25.2,48,74.25,74.25),P2,W/'commun/hdmi_tlvds_trio.cst'),
 'gfx_74hdmi_p3':(gfx('src_gfx'),'im1gfx_top',sdc_gfx(74.25,74.25,25.2),P3,W/'commun/hdmi_tlvds.cst'),
 'gfx_74elvds':(gfx('src_gfx_elvds'),'im1gfx_top',sdc_gfx(74.25,74.25,25.2),P2,W/'commun/hdmi_elvds.cst'),
 'gfx_74hdmi_p2':(gfx('src_gfx'),'im1gfx_top',sdc_gfx(74.25,74.25,25.2),P2,W/'commun/hdmi_tlvds.cst'),
 'trio_p3':      (TRIO,'trio_top',sdc_trio(25.2,48,74.25,74.25),P3,W/'commun/hdmi_tlvds_trio.cst'),
 'trio_p4':      (TRIO,'trio_top',sdc_trio(25.2,48,74.25,74.25),P4,W/'commun/hdmi_tlvds_trio.cst'),
 'trio_p2r':     (TRIO,'trio_top',sdc_trio(25.2,48,74.25,74.25),P2+'set_option -replicate_resources 1\n',W/'commun/hdmi_tlvds_trio.cst'),
 'cpur_50p3':    (CPUR,'im1r_top',sdc_cpu(50.4),P3),
 'cpur_54p3':    (CPUR,'im1r_top',sdc_cpu(54),P3),
 'gfx_74hdmi':   (gfx('src_gfx'),'im1gfx_top',sdc_gfx(74.25,74.25,25.2),P1,W/'commun/hdmi_tlvds.cst'),
 'cpur_25':      (CPUR,'im1r_top',sdc_cpu(25.2),P1),
 'cpur_50':      (CPUR,'im1r_top',sdc_cpu(50.4),P1),
 'cpur_60':      (CPUR,'im1r_top',sdc_cpu(60),P1),
 'cpur_75':      (CPUR,'im1r_top',sdc_cpu(75),P1),
 'cpur_60p0':    (CPUR,'im1r_top',sdc_cpu(60),P0),
 'cpur_60p2':    (CPUR,'im1r_top',sdc_cpu(60),P2),
 'cpur_60p3':    (CPUR,'im1r_top',sdc_cpu(60),P3),
 'cpur_60p4':    (CPUR,'im1r_top',sdc_cpu(60),P4),
 'gfx_90p0':     (gfx('src_gfx'),'im1gfx_top',sdc_gfx(90,74.25,50.4),P0),
 'gfx_90p1':     (gfx('src_gfx'),'im1gfx_top',sdc_gfx(90,74.25,50.4),P1),
 'gfx_90p2':     (gfx('src_gfx'),'im1gfx_top',sdc_gfx(90,74.25,50.4),P2),
 'gfx_90p3':     (gfx('src_gfx'),'im1gfx_top',sdc_gfx(90,74.25,50.4),P3),
 'gfx_90p4':     (gfx('src_gfx'),'im1gfx_top',sdc_gfx(90,74.25,50.4),P4),
 'cpu_vid0_25':  (CPU0,'im1r_top',sdc_cpu(25.2),P1),
 'cpu_vid0_50':  (CPU0,'im1r_top',sdc_cpu(50.4),P1),
 'cpu_vid0_75':  (CPU0,'im1r_top',sdc_cpu(75),P1),
 'cpu_vid0_100': (CPU0,'im1r_top',sdc_cpu(100),P1),
 'cpu_vid0_75p2':(CPU0,'im1r_top',sdc_cpu(75),P2),
 'cpu_vid1_25':  (CPU1,'im1r_top',sdc_cpu1(25.2),P1),
 'es_25':        (ES,'im1es_top',sdc_es(25.2,48),P1),
 'es_100':       (ES,'im1es_top',sdc_es(100,60),P1),
 'gfx_74':       (gfx('src_gfx'),'im1gfx_top',sdc_gfx(74.25,74.25,25.2),P1),
 'gfx_100':      (gfx('src_gfx'),'im1gfx_top',sdc_gfx(100,74.25,50.4),P1),
 'gfx_125':      (gfx('src_gfx'),'im1gfx_top',sdc_gfx(125,74.25,50.4),P1),
 'gfx_148':      (gfx('src_gfx'),'im1gfx_top',sdc_gfx(148.5,74.25,50.4),P1),
 'gfx_125p2':    (gfx('src_gfx'),'im1gfx_top',sdc_gfx(125,74.25,50.4),P2),
 'gfx1_74':      (gfx('src_gfx1'),'im1gfx_top',sdc_gfx(74.25,74.25,25.2),P1),
}
def lance(n):
    fs,top,sdc,opt=ESSAIS[n][:4]; cst=ESSAIS[n][4] if len(ESSAIS[n])>4 else None
    d=W/'runs'/n; d.mkdir(parents=True,exist_ok=True)
    (d/'contraintes.sdc').write_text(sdc)
    t='set_device -device_version C GW5AST-LV138PG484AC1/I0\n'
    for f in list(fs)+COM: t+=f'add_file {f}\n'
    t+=f'add_file {d}/contraintes.sdc\n'
    if cst: t+=f'add_file {cst}\n'
    t+=f'set_option -top_module {top}\nset_option -verilog_std v2001\nset_option -output_base_name e\n'
    t+='set_option -gen_text_timing_rpt 1\nset_option -use_sspi_as_gpio 1\nset_option -use_cpu_as_gpio 1\n'+opt+'run all\n'
    (d/'build.tcl').write_text(t)
    t0=time.time()
    with open(d/'journal.txt','w') as j: subprocess.run(['sh',GW,str(d/'build.tcl'),str(d)],stdout=j,stderr=subprocess.STDOUT)
    print(n,'%.0f s'%(time.time()-t0)); resume(n)
    for x in ('e.pr','e.fs','e.bin','e.binx'):
        f=d/'impl/pnr'/x
        if f.exists(): f.unlink()   # 200 Mo par essai : bitstream et base de placement non gardes
def resume(n):
    d=W/'runs'/n; r=d/'impl/pnr/e.rpt.txt'
    if not r.exists():
        print('  PAS DE RAPPORT :'); print(''.join('  '+l for l in open(d/'journal.txt') if 'ERROR' in l)[:3000]); return
    t=r.read_text(errors='replace')
    i=t.find('3. Resource Usage Summary'); j=t.find('4. I/O Bank Usage'); print(t[i:j])
    i=t.find('5. Clock Resource Usage'); j=t.find('6. Global Clock'); print(t[i:j])
    tr=d/'impl/pnr/e.tr'; s=tr.read_text(errors='replace')
    i=s.rfind('2.3 Max Frequency Summary'); j=s.rfind('3. Timing Details'); print(s[i:j])
    i=s.rfind('3.1.1 Setup Paths Table'); print('\n'.join(l[:230] for l in s[i:i+3500].splitlines()[:12]))
    w={}
    for l in open(d/'journal.txt'):
        m=re.match(r'WARN\s+\((\w+)\)',l)
        if m: w[m.group(1)]=w.get(m.group(1),0)+1
    print('avertissements :',w)
if __name__=='__main__':
    for n in sys.argv[1:]:
        if n.startswith('='): resume(n[1:])
        else: lance(n)
