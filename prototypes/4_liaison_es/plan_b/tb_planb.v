`timescale 1ns/1ps
// Bancs du sommet unique (essai). TB_INV / TB_NEG : reglage de l'horloge du bus interne.
`ifndef TB_INV
 `define TB_INV 1
`endif
`ifndef TB_NEG
 `define TB_NEG 1
`endif
`ifndef TB_NAME
 `define TB_NAME "inv+neg"
`endif
module puce_cpu (input clk, input cke, cs_n, ras_n, cas_n, we_n, input [3:0] dqm, input [1:0] ba, input [10:0] a, input [31:0] dq_o, input dq_oe, output [31:0] dq_i);
    wire [31:0] dq; assign dq = dq_oe ? dq_o : 32'bz; assign dq_i = dq;
    em638325_model chip (.clk(~clk), .cke(cke), .cs_n(cs_n), .ras_n(ras_n), .cas_n(cas_n), .we_n(we_n), .dqm(dqm), .ba(ba), .a(a), .dq(dq));
endmodule
module puce_gfx (input clk, input cke, cs_n, ras_n, cas_n, we_n, input [3:0] dqm, input [1:0] ba, input [10:0] a, input [31:0] dq_o, input dq_oe, output reg [31:0] dq_i);
    wire chip_clk; assign #(1.0) chip_clk = ~clk;
    reg c_cke = 1, c_cs_n = 1, c_ras_n = 1, c_cas_n = 1, c_we_n = 1; reg [10:0] c_a = 0; reg [1:0] c_ba = 0; reg [3:0] c_dqm = 4'hF; reg [31:0] c_dq = 32'hz;
    always @(cke) c_cke <= #(1.0) cke;   always @(cs_n) c_cs_n <= #(1.0) cs_n; always @(ras_n) c_ras_n <= #(1.0) ras_n;
    always @(cas_n) c_cas_n <= #(1.0) cas_n; always @(we_n) c_we_n <= #(1.0) we_n; always @(a) c_a <= #(1.0) a; always @(ba) c_ba <= #(1.0) ba;
    always @(dqm) c_dqm <= #(1.0) dqm; always @(dq_oe or dq_o) c_dq <= #(1.0) (dq_oe ? dq_o : 32'hz);
    tri [31:0] dq; assign dq = c_dq; always @(dq) dq_i <= #(1.0) dq;
    em638325_rafale m (.clk(chip_clk), .cke(c_cke), .cs_n(c_cs_n), .ras_n(c_ras_n), .cas_n(c_cas_n), .we_n(c_we_n), .dqm(c_dqm), .ba(c_ba), .a(c_a), .dq(dq));
endmodule
module mega_sys #(parameter HEX = "monitor_uart.hex", parameter MST = 300) (
    output uart_tx, inout usb1_dp, usb1_dm, output clk, output halted);
    reg ck = 0, clk_core = 0, clk_vid = 0, clk_usb = 0, lock = 0;
    assign clk = ck;
    always #19.8413 ck = ~ck;
    always #6.7340 clk_core = ~clk_core;
    initial begin #2.1; forever #6.7340 clk_vid = ~clk_vid; end
    always #10.41667 clk_usb = ~clk_usb;
    initial #1000 lock = 1;
    wire c_cke, c_cs_n, c_ras_n, c_cas_n, c_we_n, c_oe, g_cke, g_cs_n, g_ras_n, g_cas_n, g_we_n, g_oe;
    wire [10:0] c_a, g_a; wire [1:0] c_ba, g_ba; wire [3:0] c_dqm, g_dqm; wire [31:0] c_i, c_o, g_i, g_o;
    wire dp_o, dm_o, oe;
    assign usb1_dp = oe ? dp_o : 1'bz; assign usb1_dm = oe ? dm_o : 1'bz;
    assign (weak0, highz1) usb1_dp = 1'b0; assign (weak0, highz1) usb1_dm = 1'b0;
    localparam real D = `FIL; wire bclk, ws, din, pa;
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
    im1_mega_a #(.ES_INTERNE(`INTERNE), .MASQUE(`MASQ), .SUR(`MASQ & 16'h0191), .MONITOR_HEX(HEX), .BUS_INV(`TB_INV), .RX_NEG(`TB_NEG), .SIM_PETIT(1), .SELFTEST_WORDS(64), .USB_MS_TICKS(MST), .USB_POLL_MS(2), .SDRAM_RD_EXTRA(0)) m (
        .clk_sys(ck), .clk_core(clk_core), .clk_vid(clk_vid), .clk_usb(clk_usb), .lock(lock), .btn_rst(1'b0), .btn_a(1'b0), .btn_b(1'b0),
        .leds_cpu(), .leds_es(), .leds_gfx(), .uart_tx(uart_tx), .uart_rx(1'b1), .sd_sck(), .sd_mosi(), .sd_cs(), .sd_miso(1'b1),
        .usb1_dp_i(usb1_dp), .usb1_dm_i(usb1_dm), .usb1_dp_o(dp_o), .usb1_dm_o(dm_o), .usb1_oe(oe),
        .usb2_dp_i(1'b0), .usb2_dm_i(1'b0), .usb2_dp_o(), .usb2_dm_o(), .usb2_oe(),
        .i2s_bclk(bclk), .i2s_ws(ws), .i2s_din(din), .pa_en(pa), .tmds_r(), .tmds_g(), .tmds_b(),
        .c_cke(c_cke), .c_cs_n(c_cs_n), .c_ras_n(c_ras_n), .c_cas_n(c_cas_n), .c_we_n(c_we_n), .c_a(c_a), .c_ba(c_ba), .c_dqm(c_dqm), .c_dq_i(c_i), .c_dq_o(c_o), .c_dq_oe(c_oe),
        .g_cke(g_cke), .g_cs_n(g_cs_n), .g_ras_n(g_ras_n), .g_cas_n(g_cas_n), .g_we_n(g_we_n), .g_a(g_a), .g_ba(g_ba), .g_dqm(g_dqm), .g_dq_i(g_i), .g_dq_o(g_o), .g_dq_oe(g_oe),
        .x_clk(x_clk), .x_rst_n(x_rst_n), .x_we(x_we), .x_req(x_req), .x_ad_oe(x_oe), .x_ad_o(x_o), .x_ad_i(p_ad), .x_ack(p_ack), .x_rdy_n(p_rdy_n),
        .halted(halted));
    puce_cpu pc (.clk(ck), .cke(c_cke), .cs_n(c_cs_n), .ras_n(c_ras_n), .cas_n(c_cas_n), .we_n(c_we_n), .dqm(c_dqm), .ba(c_ba), .a(c_a), .dq_o(c_o), .dq_oe(c_oe), .dq_i(c_i));
    puce_gfx pg (.clk(clk_core), .cke(g_cke), .cs_n(g_cs_n), .ras_n(g_ras_n), .cas_n(g_cas_n), .we_n(g_we_n), .dqm(g_dqm), .ba(g_ba), .a(g_a), .dq_o(g_o), .dq_oe(g_oe), .dq_i(g_i));
endmodule

// ---- 1. gfx_link_sim.asm : memes valeurs attendues que tb_glink_sys ----
module tb_mega_glink;
    wire tx, dp, dm, clk, halted;
    mega_sys #(.HEX("build/gfx_link_prog.hex")) s (.uart_tx(tx), .usb1_dp(dp), .usb1_dm(dm), .clk(clk), .halted(halted));
    integer err = 0;
    task chk(input [15:0] a, input [15:0] exp, input [15:0] mask, input [8*48-1:0] what);
        if ((s.m.u_cpu.u_ram.mem[a] & mask) !== (exp & mask)) begin err = err + 1; $display("  ERREUR %0s (%h) : %h, attendu %h", what, a, s.m.u_cpu.u_ram.mem[a], exp); end
    endtask
    initial begin
        #2000 wait (halted === 1'b1);
        chk(16'h0F80, 16'h0005, 16'hFFFF, "LINK_STAT"); chk(16'h0F81, 16'h6F01, 16'hFFFF, "GFX_ID"); chk(16'h0F82, 16'h0021, 16'hFFFF, "GFX_STAT");
        chk(16'h0F83, 0, 16'hFFFF, "err GFX_TEST"); chk(16'h0F84, 0, 16'hFFFF, "err LINK_TEST"); chk(16'h0F85, 16'hE501, 16'hFFFF, "LINK_ID");
        chk(16'h0F86, 16'hA5CE, 16'hFFFF, "GFX_TEST rafale"); chk(16'h0F87, 16'h02B7, 16'h03FF, "GWIN_BANK"); chk(16'h0F88, 16'h000A, 16'h000F, "GFX_DISP");
        chk(16'h0F89, 0, 16'hFFFF, "GFX_ERR"); chk(16'h0F8A, 223, 16'hFFFF, "GFX_CNT"); chk(16'h0F8B, 202, 16'hFFFF, "LINK_CNT"); chk(16'h0F8C, 0, 16'hFFFF, "LINK_ERR");
        chk(16'h0F8D, 16'h0005, 16'hFFFF, "LINK_STAT fin"); chk(16'h0F8E, 16'hD0E5, 16'hFFFF, "fin"); chk(16'h0F90, 0, 16'hFFFF, "mots faux fenetre"); chk(16'h0F91, 16'h6AAA + 63, 16'hFFFF, "dernier mot");
        if (s.ncoll != 0) begin err = err + 1; $display("  ERREUR : %0d collisions sur AD aux broches", s.ncoll); end
        if (s.m.n_multi != 0) begin err = err + 1; $display("  ERREUR : %0d instants avec deux conducteurs de AD", s.m.n_multi); end
        if (err == 0) $display("OK tb_mega_glink [%0s] : %0d us", `TB_NAME, $time / 1000); else $display("ECHEC tb_mega_glink [%0s] : %0d erreur(s)", `TB_NAME, err);
        $finish;
    end
    initial begin #30_000_000; $display("ECHEC tb_mega_glink [%0s] : pas de HALT, pc=%h", `TB_NAME, s.m.u_cpu.u_cpu.pc); $finish; end
endmodule

// ---- 2. cout de chaque acces, en cycles de clk_sys ----
module tb_mega_cout;
    wire tx, dp, dm, clk, halted;
    mega_sys #(.HEX("build/cout.hex")) s (.uart_tx(tx), .usb1_dp(dp), .usb1_dm(dm), .clk(clk), .halted(halted));
    integer cyc = 0, t [0:15], n = 0;
    always @(posedge clk) begin
        cyc = cyc + 1;
        if (s.m.u_cpu.d_we && s.m.u_cpu.d_addr[15:4] == 12'h0F0) begin t[s.m.u_cpu.d_addr[3:0]] = cyc; n = n + 1; end
    end
    task aff(input integer k, input integer nb, input [8*46-1:0] what);
        $display("  %0s : %0d acces, %0d cycles, %0.2f par acces", what, nb, t[k]-t[k-1]-1, (t[k]-t[k-1]-1.0)/nb);
    endtask
    initial begin
        #2000 wait (halted === 1'b1);
        $display("[%0s]", `TB_NAME);
        aff(1,16,"LW RAM"); aff(2,16,"LW registre E/S"); aff(3,16,"SW registre E/S"); aff(4,16,"LW GFX_TEST (domaine bus)");
        aff(5,16,"LW GFX_STAT (domaine coeur)"); aff(6,8,"SW GPU, 8 postees"); aff(7,1,"vidange FIFO + 1 LW"); aff(8,64,"SW GPU, 64 de suite");
        aff(9,1,"vidange + 1 LW"); aff(10,16,"LW fenetre 0xE000"); aff(11,64,"SW fenetre 0xE000"); aff(12,1,"vidange + 1 LW");
        if (n == 13) $display("OK tb_mega_cout"); else $display("ECHEC tb_mega_cout : %0d marqueurs", n);
        $finish;
    end
    initial begin #30_000_000; $display("ECHEC tb_mega_cout : pas de HALT, pc=%h", s.m.u_cpu.u_cpu.pc); $finish; end
endmodule
