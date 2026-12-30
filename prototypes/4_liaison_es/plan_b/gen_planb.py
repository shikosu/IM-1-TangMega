m=open('mega_a.v').read()
m=m.replace("module im1_mega_a #(","module im1_mega_a #(\n    parameter ES_INTERNE  = 1,            // 1 : im1es_core dans la puce ; 0 : ancienne carte E/S au bout de 14 fils\n    parameter [15:0] MASQUE = 16'h0309, SUR = 16'h0101,   // UART (F04x) et son (F07x) : ceux de im1r_core",1)
m=m.replace("    output wire        halted\n);","""    // ---- bus vers une carte E/S externe (ES_INTERNE = 0) ; le tri-etat est au bord de la puce, dans le sommet ----
    output wire        x_clk, x_rst_n, x_we, x_req, x_ad_oe,
    output wire [7:0]  x_ad_o,
    input  wire [7:0]  x_ad_i,
    input  wire        x_ack, x_rdy_n,
    output wire        halted
);
    wire cu_tx, eu_tx, c_bclk, c_ws, c_din, c_pa, e_bclk, e_ws, e_din, e_pa;
    assign uart_tx = MASQUE[4] ? eu_tx : cu_tx;
    assign {i2s_bclk, i2s_ws, i2s_din, pa_en} = MASQUE[7] ? {e_bclk, e_ws, e_din, e_pa} : {c_bclk, c_ws, c_din, c_pa};""",1)
m=m.replace(".REMOTE_MASK(16'h0399), .REMOTE_SAFE(16'h0191)",".REMOTE_MASK(MASQUE), .REMOTE_SAFE(SUR)",1)
m=m.replace(".uart_tx(), .uart_rx(1'b1),",".uart_tx(cu_tx), .uart_rx(uart_rx),",1)
m=m.replace(".i2s_bclk(), .i2s_ws(), .i2s_din(), .pa_en(),",".i2s_bclk(c_bclk), .i2s_ws(c_ws), .i2s_din(c_din), .pa_en(c_pa),",1)
i=m.index("    // ---- coeur E/S (resets"); j=m.index("    // ---- coeur GPU ----"); es=m[i:j]
es=es.replace(".uart_tx(uart_tx), .uart_rx(uart_rx)",".uart_tx(eu_tx), .uart_rx(uart_rx)").replace(".i2s_bclk(i2s_bclk), .i2s_ws(i2s_ws), .i2s_din(i2s_din), .pa_en(pa_en)",".i2s_bclk(e_bclk), .i2s_ws(e_ws), .i2s_din(e_din), .pa_en(e_pa)")
m=m[:i]+"    generate if (ES_INTERNE) begin : g_es\n"+es+"""        assign x_clk = 1'b0; assign x_rst_n = 1'b0; assign x_we = 1'b0; assign x_req = 1'b0; assign x_ad_oe = 1'b0; assign x_ad_o = 8'h00;
    end else begin : g_ext
        assign x_clk = bus_clk; assign x_rst_n = rst_pix_n; assign x_we = bus_we; assign x_req = req_es;
        assign x_ad_oe = cpu_ad_oe; assign x_ad_o = cpu_ad_o;
        assign es_ad_o = x_ad_i; assign es_ad_oe = ~cpu_ad_oe & ~gfx_ad_oe; assign ack_es = x_ack; assign rdy_n_es = x_rdy_n;
        assign leds_es = 6'd0; assign eu_tx = 1'b1; assign {usb1_dp_o, usb1_dm_o, usb1_oe, usb2_dp_o, usb2_dm_o, usb2_oe} = 6'd0;
        assign {e_bclk, e_ws, e_din, e_pa} = 4'd0;
    end endgenerate
"""+m[j:]
open('planb/mega_planb.v','w').write(m)
t=open('tb_mega.v').read()
i=t.index("module mega_sys"); j=t.index("// ---- 1. gfx_link_sim"); s=t[i:j]
s=s.replace("#(.MONITOR_HEX(HEX),","#(.ES_INTERNE(`INTERNE), .MASQUE(`MASQ), .SUR(`MASQ & 16'h0191), .MONITOR_HEX(HEX),")
s=s.replace("        .halted(halted));","        .x_clk(x_clk), .x_rst_n(x_rst_n), .x_we(x_we), .x_req(x_req), .x_ad_oe(x_oe), .x_ad_o(x_o), .x_ad_i(p_ad), .x_ack(p_ack), .x_rdy_n(p_rdy_n),\n        .halted(halted));",1)
s=s.replace(".i2s_bclk(), .i2s_ws(), .i2s_din(), .pa_en(),",".i2s_bclk(bclk), .i2s_ws(ws), .i2s_din(din), .pa_en(pa),")
l=s.index("    im1_mega_a #(")
s=s[:l]+"""    localparam real D = `FIL; wire bclk, ws, din, pa;
    wire x_clk, x_rst_n, x_we, x_req, x_oe; wire [7:0] x_o;
    tri1 [7:0] p_ad, e_ad; tri0 p_ack; tri1 p_rdy_n;  // tirages du .cst : AD haut, ACK bas, RDY_N haut
    assign p_ad = x_oe ? x_o : 8'hzz;
    wire nano_tx;
`ifdef NANO
    reg ck27 = 0; always #18.5200 ck27 = ~ck27;      // quartz de l'ancienne carte E/S
    wire e_clk, e_rst_n, e_we, e_req, e_ack, e_rdy_n;
    assign #(D) e_clk = x_clk; assign #(D) e_rst_n = x_rst_n; assign #(D) e_we = x_we; assign #(D) e_req = x_req;
    wire [7:0] c_drv = x_oe ? x_o : 8'hzz; wire [7:0] c_loin; assign #(D) c_loin = c_drv; assign e_ad = c_loin;
    im1es_top #(.USB_MS_TICKS(MST), .USB_POLL_MS(2)) es (.clk27(ck27), .s1(1'b0), .s2(1'b0), .led_n(), .ws2812(), .bus_clk(e_clk), .bus_rst_n(e_rst_n), .bus_we(e_we),
        .bus_ad(e_ad), .bus_req(e_req), .bus_ack(e_ack), .bus_rdy_n(e_rdy_n), .uart_tx(nano_tx), .uart_rx(1'b1), .usb_dp(usb1_dp), .usb_dm(usb1_dm));
    wire [7:0] e_drv = es.u_core.ad_oe ? es.u_core.ad_o : 8'hzz; wire [7:0] e_loin; assign #(D) e_loin = e_drv; assign p_ad = e_loin;
    assign #(D) p_ack = e_ack; assign #(D) p_rdy_n = e_rdy_n;
    integer ncoll = 0; wire coll = (x_oe && e_loin !== 8'hzz) || (c_loin !== 8'hzz && es.u_core.ad_oe);
    always @(posedge coll) ncoll = ncoll + 1;
`else
    integer ncoll = 0;
`endif
"""+s[l:]
t=t[:i]+s+t[j:]
t=t.replace('if (s.m.n_multi != 0) begin','if (s.ncoll != 0) begin err = err + 1; $display("  ERREUR : %0d collisions sur AD aux broches", s.ncoll); end\n        if (s.m.n_multi != 0) begin',1)
open('planb/tb_planb.v','w').write(t)
u=open('tb_mega_mon.v').read().replace("s.m.u_es.enum_s","`ENUM").replace("tb_mega_mon","tb_planb_mon")
open('planb/tb_planb_mon.v','w').write(u)
