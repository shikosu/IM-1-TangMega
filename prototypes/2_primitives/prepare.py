#!/usr/bin/env python3
"""Copie les sources (lecture seule) dans src_cpu/, src_es/, src_gfx/ et remplace SEULEMENT les rPLL / CLKDIV du GW2AR
par pll_mega (primitive PLL de la GW5AST-138). Rien d'autre n'est change. Usage : python3 prepare.py"""
import re, shutil, pathlib
W=pathlib.Path(__file__).resolve().parent
CPU=pathlib.Path('/Users/shikosu/Documents/IM-1'); GFX=pathlib.Path('/Users/shikosu/Documents/IM-1-gfx')
def coupe(t, inst, neuf):
    """remplace l'instance rPLL <inst> et ses defparam (jusqu'a DEVICE) par <neuf>"""
    m=re.search(r'rPLL %s \(.*?defparam %s\.DEVICE = "GW2AR-18C";'%(inst,inst), t, re.S)
    assert m, inst
    return t[:m.start()]+neuf+t[m.end():]
def arora5(t):
    """OSER10 et CLKDIV de la GW5A n'ont plus les parametres GSREN / LSREN (EX3816, EX3907 sinon)"""
    t=t.replace('OSER10 #(.GSREN("false"), .LSREN("true")) u_ser','OSER10 u_ser')
    return re.sub(r'\n *defparam u_clkdiv\.GSREN = "false";','',t)
# ---- (a) carte CPU, comme outils/gw_build_cpu.sh 0 (CPU_VIDEO = 0) et 1
d=W/'src_cpu'; d.mkdir(exist_ok=True)
t=(CPU/'im1_ref.v').read_text()
i=t.index('// ---------------- PLL #1 : 126 MHz')
tete,t=t[:i],t[i:]
t=coupe(t,'pll_tmds','''// ESSAI GW5AST-138 : 50 MHz x 23,625 = VCO 1181,25 MHz ; /9,375 = 126 MHz (exact), puis CLKDIV /5 = 25,2 MHz
    pll_mega #(.IDIV(1), .FBDIV(1), .MDIV(23), .MFRAC(5), .OD0(9), .OD0F(3), .EN1("FALSE")) pll_tmds (
        .clkin(clk27), .reset(1'b0), .clk0(clk_ser), .clk1(), .clk2(), .clk3(), .lock(lock1));''')
t=arora5(t)
(d/'im1_ref_vid1.v').write_text(tete+t)
(d/'im1_ref_vid0.v').write_text('`define IM1R_NO_HDMI\n'+tete+t)                      # ancien coeur im1r_cpu
(d/'im1_ref_rapide.v').write_text('`define IM1R_NO_HDMI\n`define IM1R_CPU_RAPIDE\n'+tete+t)   # le reglage d'Irchystem : im1r_cpu_rapide, 2 caches
shutil.copy(CPU/'monitor_ext.hex',d); shutil.copy(CPU/'font_ref.hex',d); shutil.copy(CPU/'monitor_uart.hex',d/'monitor_ref.hex')
# ---- (b) carte E/S
d=W/'src_es'; d.mkdir(exist_ok=True)
t=(CPU/'es/es_ref.v').read_text()
t=coupe(t,'pll_usb','''// ESSAI GW5AST-138 : 50 MHz x 24 = VCO 1200 MHz ; /25 = 48 MHz (exact)
    pll_mega #(.IDIV(1), .FBDIV(1), .MDIV(24), .MFRAC(0), .OD0(25), .EN1("FALSE")) pll_usb (
        .clkin(clk27), .reset(1'b0), .clk0(clk_usb), .clk1(), .clk2(), .clk3(), .lock(lock2));''')
(d/'es_ref.v').write_text(t)
for f in ('usb_host_es.v','audio_es.v'): shutil.copy(CPU/'es'/f,d)
# ---- (c) carte graphique v2 (depot IM-1-gfx) et v1 + LINE_V (IM-1/gfx, main), sources dans <d>/gfx, police a cote
for nom,src in (('src_gfx',GFX),('src_gfx1',CPU)):
    d=W/nom/'gfx'; d.mkdir(parents=True,exist_ok=True)
    for f in ('video_gfx.v','tmds_gfx.v','sdram_gfx.v','moteur_gfx.v','tri_gfx.v','geo_gfx.v'): shutil.copy(src/'gfx'/f,d)
    shutil.copy(src/'font_ref.hex',W/nom)
    t=(src/'gfx/gfx_ref.v').read_text()
    t=coupe(t,'pll_core','''// ESSAI GW5AST-138 : 25 MHz x 37,125 = VCO 928,125 MHz ; /12,5 = 74,25 MHz (exact)
    pll_mega #(.IDIV(2), .FBDIV(1), .MDIV(37), .MFRAC(1), .OD0(12), .OD0F(4), .EN1("FALSE")) pll_core (
        .clkin(clk27), .reset(s1), .clk0(clk_core), .clk1(), .clk2(), .clk3(), .lock(lock_core));''')
    t=coupe(t,'pll_vid','''// ESSAI GW5AST-138 : 25 MHz x 37,125 = VCO 928,125 MHz ; /2,5 = 371,25 MHz (exact) ; CLKDIV garde pour clk_pix
    pll_mega #(.IDIV(2), .FBDIV(1), .MDIV(37), .MFRAC(1), .OD0(2), .OD0F(4), .EN1("FALSE")) pll_vid (
        .clkin(clk27), .reset(s1), .clk0(clk_ser), .clk1(), .clk2(), .clk3(), .lock(lock_vid));''')
    (d/'gfx_ref.v').write_text(arora5(t))
# ---- (d) variante de (c) v2 avec ELVDS_OBUF (sortie HDMI des exemples hdmi_colorbar / hdmi_svo de Sipeed)
d=W/'src_gfx_elvds'; shutil.rmtree(d,ignore_errors=True); shutil.copytree(W/'src_gfx',d)
p=d/'gfx/gfx_ref.v'; p.write_text(p.read_text().replace('TLVDS_OBUF','ELVDS_OBUF'))
