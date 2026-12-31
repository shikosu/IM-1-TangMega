// =============================================================================
//  mega_coeur : l'IM-1 entier dans une puce (Tang Mega 138K), sans aucune primitive Gowin : se simule avec Icarus.
// =============================================================================
//  Portage identique vu du logiciel : memes adresses, memes registres. Les trois coeurs sont ceux des trois Tang Nano, relies par le meme bus de 8 bits, devenu interne
//  (strategie (a), rapports/4_liaison_es.md). Repris de prototypes/4_liaison_es/mega_a.v.
//
//      im1r_core (CPU, UART, son, microSD) ──┐ bus 8 bits ┌── im1es_core (clavier, souris, cle USB, LED, boutons)
//          25,2 MHz                          └────────────┴── im1gfx_core (GPU, HDMI 720p ; 74,25 MHz)
//          │ im1m_pont_cpu (cache 64 Ko)                       │ im1gfx_memc (cache 16 Ko), im1m_pont_gpu
//          └──────────────── im1m_arb (100 MHz) ───────────────┘──> interface utilisateur de l'IP DDR3 (16 Mo : 8 pour le CPU, 8 pour le GPU)
//
//  - bus : AD est un multiplexeur, aucun tri-etat interne ; bus_clk = clk_sys, sans inversion (l'inversion servait aux fils entre cartes).
//  - REMOTE_MASK = 0309 : clavier, LED/boutons, USB et essai du lien sur im1es_core ; UART et son sur im1r_core (decision du 30/12/2026).
//  - resets : ok_n (horloges stables) remet tout a zero ; le bouton ne remet a zero que le CPU, les E/S et le bus du GPU, comme sur les cartes. Les chemins vers la DDR3
//    ne sont jamais coupes par le bouton : une lecture partie revient toujours.
//  - entrees asynchrones (boutons, UART, SD, USB) : synchronisees ici pour les boutons, dans les coeurs pour les autres.
// =============================================================================
`timescale 1ns/1ps
module mega_coeur #(
    parameter MONITOR_HEX = "monitor_uart.hex", parameter EXT_HEX = "monitor_ext.hex", parameter FONT_HEX = "font_ref.hex",
    parameter integer SIM_PETIT = 0, parameter integer SELFTEST_WORDS = 2_097_152, parameter integer USB_MS_TICKS = 48000, parameter integer USB_POLL_MS = 10,
    parameter integer UART_CPB = 219, parameter integer REBOND = 17      // bouton de reset : 2^REBOND cycles stables (5 ms)
) (
    input  wire         clk_sys, clk_core, clk_vid, clk_usb,             // 25,2 ; 74,25 ; 74,25 (pixel) ; 48 MHz
    input  wire         ok_n,                                            // 1 = toutes les horloges sont stables
    input  wire         btn_rst, btn_a, btn_b,                           // 1 = appuye (asynchrones) : reset, S1, S2 (0xF031)
    output wire [5:0]   leds,                                            // les 6 LED de la carte E/S (registre 0xF030 ou etat)
    output wire [5:0]   leds_cpu, leds_gfx,
    output wire         halted, ddr_ok,
    output wire         uart_tx,
    input  wire         uart_rx,
    output wire         sd_sck, sd_mosi, sd_cs,                          // sd_cs = 1 : carte choisie (a inverser au sommet)
    input  wire         sd_miso,
    input  wire         usb1_dp_i, usb1_dm_i, usb2_dp_i, usb2_dm_i,
    output wire         usb1_dp_o, usb1_dm_o, usb1_oe, usb2_dp_o, usb2_dm_o, usb2_oe,
    output wire         i2s_bclk, i2s_ws, i2s_din, pa_en,                // format PT8211 ; pa_en = 1 : son en marche (a inverser au sommet)
    output wire [9:0]   tmds_r, tmds_g, tmds_b,
    // ---- interface utilisateur de l'IP DDR3 ----
    input  wire         uclk, calib,
    input  wire         cmd_ready, wr_data_rdy,
    output wire [2:0]   cmd,
    output wire         cmd_en,
    output wire [28:0]  addr,
    output wire [255:0] wr_data,
    output wire         wr_data_en,
    output wire [31:0]  wr_data_mask,
    input  wire [255:0] rd_data,
    input  wire         rd_data_valid
);
    // ---- resets ----
    reg [1:0] rs_sys, rs_u, rs_usb; reg [2:0] cal_s, cal_c, cal_u;
    always @(posedge clk_sys or negedge ok_n)  if (!ok_n) rs_sys <= 2'b00; else rs_sys <= {rs_sys[0], 1'b1};
    always @(posedge uclk or negedge ok_n)     if (!ok_n) rs_u   <= 2'b00; else rs_u   <= {rs_u[0], 1'b1};
    always @(posedge clk_sys or negedge ok_n)  if (!ok_n) cal_s  <= 3'd0;  else cal_s  <= {cal_s[1:0], calib};
    always @(posedge clk_core or negedge ok_n) if (!ok_n) cal_c  <= 3'd0;  else cal_c  <= {cal_c[1:0], calib};
    always @(posedge uclk or negedge ok_n)     if (!ok_n) cal_u  <= 3'd0;  else cal_u  <= {cal_u[1:0], calib};
    wire      rst_n = rs_sys[1];                                         // mise en marche, sur clk_sys
    assign    ddr_ok = cal_s[2];
    // bouton : appui et relachement filtres ; cpu_n monte et descend toujours sur clk_sys
    reg [2:0] bs; reg [REBOND:0] bc; reg cpu_n; reg [1:0] ba, bb;
    always @(posedge clk_sys or negedge rst_n) if (!rst_n) begin bs <= 3'd0; bc <= 0; cpu_n <= 1'b0; ba <= 2'd0; bb <= 2'd0; end
        else begin bs <= {bs[1:0], btn_rst}; ba <= {ba[0], btn_a}; bb <= {bb[0], btn_b};
            if (bs[2] == ~cpu_n) bc <= 0; else if (bc[REBOND]) begin cpu_n <= ~bs[2]; bc <= 0; end else bc <= bc + 1'b1; end
    always @(posedge clk_usb or negedge cpu_n) if (!cpu_n) rs_usb <= 2'b00; else rs_usb <= {rs_usb[0], 1'b1};

    // ---- le bus ----
    wire        bus_we, req_es, req_gfx, ack_es, ack_gfx, rdy_n_es, rdy_n_gfx, cpu_ad_oe, es_ad_oe, gfx_ad_oe;
    wire [7:0]  cpu_ad_o, es_ad_o, gfx_ad_o;
    wire [7:0]  bus_ad = cpu_ad_oe ? cpu_ad_o : es_ad_oe ? es_ad_o : gfx_ad_oe ? gfx_ad_o : 8'hFF;

    // ---- CPU ----
    wire         cv, cw, gv, gw; wire [17:0] ca, ga; wire [255:0] cd, gd, prd; wire [31:0] cm, gm; wire [1:0] pre, prv;
    im1r_core #(.MONITOR_HEX(MONITOR_HEX), .EXT_HEX(EXT_HEX), .FONT_HEX(FONT_HEX), .LED_MODE(4), .UART_CPB(UART_CPB),
                .REMOTE_MASK(16'h0309), .REMOTE_SAFE(16'h0101), .BUS_RX_NEG(0), .GFX_MASK(16'h0C00), .GFX_MIRROR(3'b111), .GFX_WIN(1),
                .CPU_VIDEO(0), .CPU_RAPIDE(1), .CACHE_DONNEES(1)) u_cpu (
        .clk_pix(clk_sys), .rst_pix_n(cpu_n), .rst_vid_n(rst_n), .clk_usb(1'b0), .rst_usb_n(cpu_n), .btn_s2(bb[1]), .leds(leds_cpu),
        .uart_tx(uart_tx), .uart_rx(uart_rx), .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_cs(sd_cs), .sd_miso(sd_miso),
        .usb_dp_i(1'b0), .usb_dm_i(1'b0), .usb_dp_o(), .usb_dm_o(), .usb_oe(), .tmds_r(), .tmds_g(), .tmds_b(),
        .i2s_bclk(i2s_bclk), .i2s_ws(i2s_ws), .i2s_din(i2s_din), .pa_en(pa_en),
        .sd_cke(), .sd_cs_n(), .sd_ras_n(), .sd_cas_n(), .sd_we_n(), .sd_addr(), .sd_ba(), .sd_dqm(), .sd_dq_i(32'd0), .sd_dq_o(), .sd_dq_oe(),
        .bus_req_es(req_es), .bus_we(bus_we), .bus_ad_o(cpu_ad_o), .bus_ad_oe(cpu_ad_oe), .bus_ad_i(bus_ad), .bus_ack_es(ack_es), .bus_rdy_n_es(rdy_n_es),
        .bus_req_gfx(req_gfx), .bus_ack_gfx(ack_gfx), .bus_rdy_n_gfx(rdy_n_gfx),
        .mem_rst_n(rst_n), .mem_calib(cal_s[2]), .mem_uclk(uclk), .mem_urst_n(rs_u[1]), .mem_v(cv), .mem_we(cw), .mem_a(ca), .mem_d(cd), .mem_m(cm), .mem_re(pre[0]), .mem_rv(prv[0]), .mem_rd(prd),
        .halted(halted));

    // ---- E/S ----
    im1es_core #(.USB_MS_TICKS(USB_MS_TICKS), .USB_POLL_MS(USB_POLL_MS), .UART_CPB(UART_CPB)) u_es (
        .clk(clk_sys), .rst_n(cpu_n), .clk27(clk_sys), .btn_s1(ba[1]), .btn_s2(bb[1]), .leds(leds),
        .req_i(req_es), .we_i(bus_we), .ad_i(bus_ad), .ad_o(es_ad_o), .ad_oe(es_ad_oe), .ack_o(ack_es), .rdy_n_o(rdy_n_es),
        .uart_tx(), .uart_rx(1'b1), .clk_usb(clk_usb), .rst_usb_n(rs_usb[1]),
        .usb_dp_i(usb1_dp_i), .usb_dm_i(usb1_dm_i), .usb_dp_o(usb1_dp_o), .usb_dm_o(usb1_dm_o), .usb_oe(usb1_oe),
        .usb2_dp_i(usb2_dp_i), .usb2_dm_i(usb2_dm_i), .usb2_dp_o(usb2_dp_o), .usb2_dm_o(usb2_dm_o), .usb2_oe(usb2_oe),
        .rst_clk_n(rst_n), .i2s_bclk(), .i2s_ws(), .i2s_din(), .pa_en());

    // ---- GPU ----
    wire m_rst_n, mv, mw, mr, rv, rr; wire [17:0] ma; wire [255:0] md, rd; wire [15:0] mm;
    im1gfx_core #(.VIDEO_720P(1), .SIM_PETIT(SIM_PETIT), .CORE_HZ(74_250_000), .FONT_HEX(FONT_HEX), .SELFTEST_WORDS(SELFTEST_WORDS)) u_gfx (
        .bus_clk(clk_sys), .bus_rst_n(cpu_n), .bus_req(req_gfx), .bus_we(bus_we), .bus_ad_i(bus_ad), .bus_ad_o(gfx_ad_o), .bus_ad_oe(gfx_ad_oe), .bus_ack(ack_gfx), .bus_rdy_n(rdy_n_gfx),
        .clk_core(clk_core), .clk_pix(clk_vid), .rst_loc_n(ok_n), .tmds_r(tmds_r), .tmds_g(tmds_g), .tmds_b(tmds_b), .dbg_rgb(), .dbg_de(), .dbg_hs(), .dbg_vs(),
        .sd_cke(), .sd_cs_n(), .sd_ras_n(), .sd_cas_n(), .sd_we_n(), .sd_addr(), .sd_ba(), .sd_dqm(), .sd_dq_i(32'd0), .sd_dq_o(), .sd_dq_oe(),
        .leds(leds_gfx), .pll_vid_lock(ok_n), .pll_core_lock(ok_n),
        .mem_pret(cal_c[2]), .mem_rst_n(m_rst_n), .mem_v(mv), .mem_we(mw), .mem_a(ma), .mem_d(md), .mem_m(mm), .mem_r(mr), .mem_rv(rv), .mem_rd(rd), .mem_rr(rr));

    // ---- memoire commune ----
    im1m_pont_gpu u_pont (.clk(clk_core), .rst_n(m_rst_n), .m_v(mv), .m_we(mw), .m_a(ma), .m_d(md), .m_m(mm), .m_r(mr), .r_v(rv), .r_d(rd), .r_r(rr),
        .uclk(uclk), .urst_n(rs_u[1]), .q_v(gv), .q_we(gw), .q_a(ga), .q_d(gd), .q_m(gm), .q_re(pre[1]), .p_rv(prv[1]), .p_rd(prd));
    im1m_arb u_arb (.uclk(uclk), .urst_n(rs_u[1]), .pret(cal_u[2]), .p_v({gv, cv}), .p_we({gw, cw}), .p_a({1'b1, ga, 1'b0, ca}), .p_d({gd, cd}), .p_m({gm, cm}), .p_re(pre), .p_rv(prv), .p_rd(prd),
        .cmd_ready(cmd_ready), .wr_data_rdy(wr_data_rdy), .cmd(cmd), .cmd_en(cmd_en), .addr(addr), .wr_data(wr_data), .wr_data_en(wr_data_en), .wr_data_mask(wr_data_mask),
        .rd_data(rd_data), .rd_data_valid(rd_data_valid));
`ifdef IM1_SIM
    integer n_multi = 0;                                                 // deux coeurs qui conduisent AD ensemble : masque par le multiplexeur, compte ici
    always @(negedge clk_sys) if (cpu_n && (cpu_ad_oe + es_ad_oe + gfx_ad_oe > 1)) n_multi = n_multi + 1;
`endif
endmodule
