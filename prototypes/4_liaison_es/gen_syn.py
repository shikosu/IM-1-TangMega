import pathlib,subprocess,sys
W=pathlib.Path(__file__).resolve().parent; A=W.parent/'essai_a'
GW='/private/tmp/claude-501/s/053969872706/scratchpad/outils/gw_build.sh'
def top(mod_params):
    return '''// habillage de SYNTHESE (mesure de ressources et de timing seulement : horloges prises sur des broches, aucun brochage)
module syn_mega (input clk_sys, clk_core, clk_vid, clk_usb, lock, btn_rst, btn_a, btn_b, uart_rx, sd_miso, output uart_tx, sd_sck, sd_mosi, sd_cs,
    output [2:0] led, inout usb1_dp, usb1_dm, usb2_dp, usb2_dm, output i2s_bclk, i2s_ws, i2s_din, pa_en, output reg [2:0] tm,
    output c_cke, c_cs_n, c_ras_n, c_cas_n, c_we_n, output [10:0] c_a, output [1:0] c_ba, output [3:0] c_dqm, inout [31:0] c_dq,
    output g_cke, g_cs_n, g_ras_n, g_cas_n, g_we_n, output [10:0] g_a, output [1:0] g_ba, output [3:0] g_dqm, inout [31:0] g_dq);
    wire [31:0] co, go; wire coe, goe, o1, o2, p1, m1, p2, m2; wire [9:0] r, g, b; wire [5:0] l0, l1, l2; wire h;
    assign c_dq = coe ? co : 32'bz; assign g_dq = goe ? go : 32'bz;
    assign usb1_dp = o1 ? p1 : 1'bz; assign usb1_dm = o1 ? m1 : 1'bz; assign usb2_dp = o2 ? p2 : 1'bz; assign usb2_dm = o2 ? m2 : 1'bz;
    reg [9:0] r1, g1, b1; always @(posedge clk_vid) begin r1 <= r; g1 <= g; b1 <= b; tm <= {^r1, ^g1, ^b1}; end
    assign led = {^l0 ^ h, ^l1, ^l2};
    im1_mega_a #('''+mod_params+''') u (.clk_sys(clk_sys), .clk_core(clk_core), .clk_vid(clk_vid), .clk_usb(clk_usb), .lock(lock), .btn_rst(btn_rst), .btn_a(btn_a), .btn_b(btn_b),
        .leds_cpu(l0), .leds_es(l1), .leds_gfx(l2), .uart_tx(uart_tx), .uart_rx(uart_rx), .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_cs(sd_cs), .sd_miso(sd_miso),
        .usb1_dp_i(usb1_dp), .usb1_dm_i(usb1_dm), .usb2_dp_i(usb2_dp), .usb2_dm_i(usb2_dm), .usb1_dp_o(p1), .usb1_dm_o(m1), .usb1_oe(o1), .usb2_dp_o(p2), .usb2_dm_o(m2), .usb2_oe(o2),
        .i2s_bclk(i2s_bclk), .i2s_ws(i2s_ws), .i2s_din(i2s_din), .pa_en(pa_en), .tmds_r(r), .tmds_g(g), .tmds_b(b),
        .c_cke(c_cke), .c_cs_n(c_cs_n), .c_ras_n(c_ras_n), .c_cas_n(c_cas_n), .c_we_n(c_we_n), .c_a(c_a), .c_ba(c_ba), .c_dqm(c_dqm), .c_dq_i(c_dq), .c_dq_o(co), .c_dq_oe(coe),
        .g_cke(g_cke), .g_cs_n(g_cs_n), .g_ras_n(g_ras_n), .g_cas_n(g_cas_n), .g_we_n(g_we_n), .g_a(g_a), .g_ba(g_ba), .g_dqm(g_dqm), .g_dq_i(g_dq), .g_dq_o(go), .g_dq_oe(goe), .halted(h));
endmodule
'''
SDC='''create_clock -name clk_sys -period 39.683 [get_ports {clk_sys}]
create_clock -name clk_core -period 13.468 [get_ports {clk_core}]
create_clock -name clk_vid -period 13.468 [get_ports {clk_vid}]
create_clock -name clk_usb -period 20.833 [get_ports {clk_usb}]
set_clock_groups -asynchronous -group [get_clocks {clk_sys}] -group [get_clocks {clk_core}] -group [get_clocks {clk_vid}] -group [get_clocks {clk_usb}]
'''
HEX=f'.MONITOR_HEX("{A}/monitor_uart.hex"), .EXT_HEX("{A}/monitor_ext.hex"), .FONT_HEX("{A}/font_ref.hex")'
G=[A/'gfx'/f'{x}_gfx.v' for x in ('video','tmds','sdram','moteur','tri','geo')]; E=[A/'es/usb_host_es.v',A/'es/audio_es.v']
fa=[A/'mega_a.v',A/'im1_ref.v',A/'es/es_ref.v',A/'gfx/gfx_ref.v']+E+G
fb=[A/'b/mega_b.v',A/'b/pont_direct.v',A/'b/im1_ref.v',A/'b/es_ref.v',A/'b/gfx_ref.v']+E+G
V={'a_inv':(fa,'.BUS_INV(1), .RX_NEG(1), '),'a_dir':(fa,'.BUS_INV(0), .RX_NEG(0), '),'b':(fb,'.BUS_INV(0), .RX_NEG(0), ')}
for n in sys.argv[1:]:
    f,p=V[n]; d=W/n; d.mkdir(exist_ok=True); s=d/'src'; s.mkdir(exist_ok=True)
    (d/'syn_mega.v').write_text(top(p+HEX)); (d/'c.sdc').write_text(SDC)
    fs=[]
    for x in f:
        t=x.read_text().replace('`GARDE','1'); y=s/x.name; y.write_text(t); fs.append(y)
    t='set_device -device_version C GW5AST-LV138PG484AC1/I0\n'+''.join(f'add_file {x}\n' for x in fs)+f'add_file {d}/syn_mega.v\nadd_file {d}/c.sdc\n'
    t+='set_option -top_module syn_mega\nset_option -verilog_std v2001\nset_option -output_base_name e\nset_option -gen_text_timing_rpt 1\nset_option -use_sspi_as_gpio 1\nset_option -use_cpu_as_gpio 1\nset_option -place_option 1\nset_option -route_option 1\nrun all\n'
    (d/'b.tcl').write_text(t)
    with open(d/'journal.txt','w') as j: subprocess.run(['sh',GW,str(d/'b.tcl'),str(d)],stdout=j,stderr=subprocess.STDOUT)
    print(n,'fini')
