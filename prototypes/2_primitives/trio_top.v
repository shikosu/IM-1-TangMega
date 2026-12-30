// trio_top.v : sommet d'ESSAI qui met les TROIS coeurs (im1r_core, im1es_core, im1gfx_core) dans une seule GW5AST-138.
// But : mesurer l'occupation et les horloges ensemble, PAS un portage. Le bus 8 bits d'origine est garde, sans broches :
// les tri-etats deviennent des multiplexeurs (priorite a celui qui parle). Les deux SDRAM restent des ports (broches
// quelconques) pour garder leur logique vivante.
module trio_top (
    input  wire        clk50,                       // V22
    input  wire        s1, s2,
    output wire [5:0]  led_cpu, led_es, led_gfx,
    output wire        uart_tx, es_uart_tx, input wire uart_rx, es_uart_rx,
    output wire        sd_clk, sd_cmd, sd_cs_n, input wire sd_dat0,
    inout  wire        usb_dp, usb_dm, usb2_dp, usb2_dm,
    output wire        hp_bck, hp_ws, hp_din, pa_en,
    output wire        tmds_clk_p, tmds_clk_n, output wire [2:0] tmds_d_p, tmds_d_n,
    output wire        a_clk, a_cke, a_cs_n, a_ras_n, a_cas_n, a_we_n, output wire [10:0] a_addr, output wire [1:0] a_ba,
    output wire [3:0]  a_dqm, inout wire [31:0] a_dq,
    output wire        g_clk, g_cke, g_cs_n, g_ras_n, g_cas_n, g_we_n, output wire [10:0] g_addr, output wire [1:0] g_ba,
    output wire [3:0]  g_dqm, inout wire [31:0] g_dq
);
    // ---- horloges : 25,2 (1181,25 / 46,875), 48 (1200 / 25), 371,25 (928,125 / 2,5) + CLKDIV 74,25, coeur 74,25 (928,125 / 12,5)
    wire clk_cpu, lk0, clk_usb, lk1, clk_ser, lk2, clk_core, lk3, clk_pix;
    pll_mega #(.IDIV(1), .MDIV(23), .MFRAC(5), .OD0(46), .OD0F(7), .EN1("FALSE")) pll_cpu  (.clkin(clk50), .reset(1'b0), .clk0(clk_cpu),  .clk1(), .clk2(), .clk3(), .lock(lk0));
    pll_mega #(.IDIV(1), .MDIV(24), .MFRAC(0), .OD0(25), .EN1("FALSE"))           pll_usb  (.clkin(clk50), .reset(1'b0), .clk0(clk_usb),  .clk1(), .clk2(), .clk3(), .lock(lk1));
    pll_mega #(.IDIV(2), .MDIV(37), .MFRAC(1), .OD0(2),  .OD0F(4), .EN1("FALSE")) pll_vid  (.clkin(clk50), .reset(1'b0), .clk0(clk_ser),  .clk1(), .clk2(), .clk3(), .lock(lk2));
    pll_mega #(.IDIV(2), .MDIV(37), .MFRAC(1), .OD0(12), .OD0F(4), .EN1("FALSE")) pll_core (.clkin(clk50), .reset(1'b0), .clk0(clk_core), .clk1(), .clk2(), .clk3(), .lock(lk3));
    CLKDIV u_clkdiv (.RESETN(lk2), .HCLKIN(clk_ser), .CLKOUT(clk_pix), .CALIB(1'b1));
    defparam u_clkdiv.DIV_MODE = "5";
    // ---- resets
    wire cpu_ok = lk0 & ~s1;
    reg [1:0] rv, rp, re, ru; reg [3:0] por = 4'd0;
    wire bus_clk = ~clk_cpu;                        // comme les cartes : les filles echantillonnent au milieu du bit
    always @(posedge clk_cpu or negedge lk0)    if (!lk0) rv <= 0; else rv <= {rv[0], 1'b1};
    always @(posedge clk_cpu or negedge cpu_ok) if (!cpu_ok) rp <= 0; else rp <= {rp[0], 1'b1};
    always @(posedge bus_clk or negedge rp[1])  if (!rp[1]) re <= 0; else re <= {re[0], 1'b1};
    wire usb_ok = lk1 & rp[1];
    always @(posedge clk_usb or negedge usb_ok) if (!usb_ok) ru <= 0; else ru <= {ru[0], 1'b1};
    always @(posedge bus_clk) if (!por[3]) por <= por + 4'd1;
    // ---- bus interne
    wire [7:0] c_o, e_o, g_o; wire c_oe, e_oe, g_oe, we, rq_e, ak_e, rn_e, rq_g, ak_g, rn_g;
    wire [7:0] ad = c_oe ? c_o : e_oe ? e_o : g_oe ? g_o : 8'hFF;
    // ---- CPU (reglage d'Irchystem : coeur rapide, 2 caches, pas de video locale)
    wire sdcs; wire [31:0] a_o, g_do; wire a_oe, g_doe; wire [31:0] a_i = a_dq; wire [31:0] g_i = g_dq;
    im1r_core #(.MONITOR_HEX("monitor_ref.hex"), .EXT_HEX("monitor_ext.hex"), .FONT_HEX("font_ref.hex"), .LED_MODE(4),
                .REMOTE_MASK(16'h0399), .REMOTE_SAFE(16'h0191), .BUS_RX_NEG(1), .GFX_MASK(16'h0C00), .GFX_MIRROR(3'b111), .GFX_WIN(1),
                .CPU_VIDEO(0), .CPU_RAPIDE(1), .CACHE_DONNEES(1)) u_cpu (
        .clk_pix(clk_cpu), .rst_pix_n(rp[1]), .rst_vid_n(rv[1]), .clk_usb(1'b0), .rst_usb_n(rp[1]),
        .btn_s2(s2), .leds(led_cpu), .uart_tx(uart_tx), .uart_rx(uart_rx), .sd_sck(sd_clk), .sd_mosi(sd_cmd), .sd_cs(sdcs), .sd_miso(sd_dat0),
        .usb_dp_i(1'b0), .usb_dm_i(1'b0), .usb_dp_o(), .usb_dm_o(), .usb_oe(), .tmds_r(), .tmds_g(), .tmds_b(),
        .i2s_bclk(), .i2s_ws(), .i2s_din(), .pa_en(),
        .sd_cke(a_cke), .sd_cs_n(a_cs_n), .sd_ras_n(a_ras_n), .sd_cas_n(a_cas_n), .sd_we_n(a_we_n), .sd_addr(a_addr), .sd_ba(a_ba), .sd_dqm(a_dqm),
        .sd_dq_i(a_i), .sd_dq_o(a_o), .sd_dq_oe(a_oe),
        .bus_req_es(rq_e), .bus_we(we), .bus_ad_o(c_o), .bus_ad_oe(c_oe), .bus_ad_i(ad), .bus_ack_es(ak_e), .bus_rdy_n_es(rn_e),
        .bus_req_gfx(rq_g), .bus_ack_gfx(ak_g), .bus_rdy_n_gfx(rn_g), .halted());
    assign sd_cs_n = ~sdcs; assign a_dq = a_oe ? a_o : 32'bz; assign a_clk = ~clk_cpu;
    // ---- E/S
    wire dp, dm, uo, dp2, dm2, uo2;
    im1es_core #(.LED_MODE(0)) u_es (
        .clk(bus_clk), .rst_n(re[1]), .clk27(clk50), .btn_s1(s1), .btn_s2(s2), .leds(led_es),
        .req_i(rq_e), .we_i(we), .ad_i(ad), .ad_o(e_o), .ad_oe(e_oe), .ack_o(ak_e), .rdy_n_o(rn_e), .uart_tx(es_uart_tx), .uart_rx(es_uart_rx),
        .clk_usb(clk_usb), .rst_usb_n(ru[1]),
        .usb_dp_i(usb_dp), .usb_dm_i(usb_dm), .usb_dp_o(dp), .usb_dm_o(dm), .usb_oe(uo),
        .usb2_dp_i(usb2_dp), .usb2_dm_i(usb2_dm), .usb2_dp_o(dp2), .usb2_dm_o(dm2), .usb2_oe(uo2),
        .rst_clk_n(por[3]), .i2s_bclk(hp_bck), .i2s_ws(hp_ws), .i2s_din(hp_din), .pa_en(pa_en));
    assign usb_dp = uo ? dp : 1'bz; assign usb_dm = uo ? dm : 1'bz; assign usb2_dp = uo2 ? dp2 : 1'bz; assign usb2_dm = uo2 ? dm2 : 1'bz;
    // ---- GPU
    wire rl = lk2 & lk3 & ~s1; wire [9:0] qr, qg, qb;
    im1gfx_core #(.VIDEO_720P(1), .CORE_HZ(74_250_000), .FONT_HEX("../font_ref.hex"), .SDCAL_INIT(3'b100), .SELFTEST_WORDS(2_097_152)) u_gfx (
        .bus_clk(bus_clk), .bus_rst_n(rp[1]), .bus_req(rq_g), .bus_we(we), .bus_ad_i(ad), .bus_ad_o(g_o), .bus_ad_oe(g_oe), .bus_ack(ak_g), .bus_rdy_n(rn_g),
        .clk_core(clk_core), .clk_pix(clk_pix), .rst_loc_n(rl), .tmds_r(qr), .tmds_g(qg), .tmds_b(qb), .dbg_rgb(), .dbg_de(), .dbg_hs(), .dbg_vs(),
        .sd_cke(g_cke), .sd_cs_n(g_cs_n), .sd_ras_n(g_ras_n), .sd_cas_n(g_cas_n), .sd_we_n(g_we_n), .sd_addr(g_addr), .sd_ba(g_ba), .sd_dqm(g_dqm),
        .sd_dq_i(g_i), .sd_dq_o(g_do), .sd_dq_oe(g_doe), .leds(led_gfx), .pll_vid_lock(lk2), .pll_core_lock(lk3));
    assign g_dq = g_doe ? g_do : 32'bz; assign g_clk = ~clk_core;
    wire rs_ser; im1gfx_rsync u_rs (.clk(clk_pix), .arst_n(rl), .rst_n(rs_ser));
    wire [39:0] sy = {10'b1111100000, qr, qg, qb}; wire [3:0] sr;
    genvar i;
    generate for (i = 0; i < 4; i = i + 1) begin : g_l
        OSER10 u (.Q(sr[i]), .D0(sy[i*10]), .D1(sy[i*10+1]), .D2(sy[i*10+2]), .D3(sy[i*10+3]), .D4(sy[i*10+4]), .D5(sy[i*10+5]),
                  .D6(sy[i*10+6]), .D7(sy[i*10+7]), .D8(sy[i*10+8]), .D9(sy[i*10+9]), .PCLK(clk_pix), .FCLK(clk_ser), .RESET(~rs_ser));
    end endgenerate
    TLVDS_OBUF o0 (.I(sr[0]), .O(tmds_d_p[0]), .OB(tmds_d_n[0])); TLVDS_OBUF o1 (.I(sr[1]), .O(tmds_d_p[1]), .OB(tmds_d_n[1]));
    TLVDS_OBUF o2 (.I(sr[2]), .O(tmds_d_p[2]), .OB(tmds_d_n[2])); TLVDS_OBUF o3 (.I(sr[3]), .O(tmds_clk_p),  .OB(tmds_clk_n));
endmodule
