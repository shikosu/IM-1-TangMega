// =============================================================================
//  mega_a.v : ESSAI (recherche, pas un portage). Strategie (a) « trois cartes dans une puce ».
//  Les trois coeurs SANS primitive Gowin (im1r_core, im1es_core, im1gfx_core) relies par le bus de 8 bits d'origine,
//  AUCUN tri-etat interne : AD est un multiplexeur (repos = FF, comme les tirages du .cst).
//    BUS_INV = 1 : bus_clk = ~clk_sys (comme entre les cartes) ; 0 : bus_clk = clk_sys (tout sur le meme front).
//    RX_NEG  = 1 : le pont prend les reponses sur le front descendant ; 0 : sur le front montant.
// =============================================================================
`timescale 1ns/1ps
module im1_mega_a #(
    parameter ES_INTERNE  = 1,            // 1 : im1es_core dans la puce ; 0 : ancienne carte E/S au bout de 14 fils
    parameter [15:0] MASQUE = 16'h0309, SUR = 16'h0101,   // UART (F04x) et son (F07x) : ceux de im1r_core
    parameter MONITOR_HEX = "monitor_uart.hex",
    parameter EXT_HEX     = "monitor_ext.hex",
    parameter FONT_HEX    = "font_ref.hex",
    parameter BUS_INV     = 1,
    parameter RX_NEG      = 1,
    parameter VIDEO_720P  = 1,
    parameter SIM_PETIT   = 0,
    parameter SELFTEST_WORDS = 2_097_152,
    parameter USB_MS_TICKS = 48000,
    parameter USB_POLL_MS  = 10,
    parameter SDRAM_RD_EXTRA = 1
) (
    input  wire        clk_sys,          // 25,2 MHz : CPU, pont, carte E/S (registres, UART, son)
    input  wire        clk_core,         // 74,25 MHz : coeur du GPU et sa SDRAM
    input  wire        clk_vid,          // 74,25 MHz : balayage 720p
    input  wire        clk_usb,          // 48 MHz : hotes USB
    input  wire        lock,             // toutes les PLL verrouillees
    input  wire        btn_rst,          // 1 = reset du systeme (l'ancien S1 de la carte CPU)
    input  wire        btn_a, btn_b,     // S1 et S2 de l'ancienne carte E/S (lus en 0xF031)
    output wire [5:0]  leds_cpu, leds_es, leds_gfx,
    output wire        uart_tx,
    input  wire        uart_rx,
    output wire        sd_sck, sd_mosi, sd_cs,
    input  wire        sd_miso,
    input  wire        usb1_dp_i, usb1_dm_i, usb2_dp_i, usb2_dm_i,
    output wire        usb1_dp_o, usb1_dm_o, usb1_oe, usb2_dp_o, usb2_dm_o, usb2_oe,
    output wire        i2s_bclk, i2s_ws, i2s_din, pa_en,
    output wire [9:0]  tmds_r, tmds_g, tmds_b,
    // SDRAM de l'ancienne carte CPU (horloge puce : ~clk_sys)
    output wire        c_cke, c_cs_n, c_ras_n, c_cas_n, c_we_n,
    output wire [10:0] c_a,
    output wire [1:0]  c_ba,
    output wire [3:0]  c_dqm,
    input  wire [31:0] c_dq_i,
    output wire [31:0] c_dq_o,
    output wire        c_dq_oe,
    // SDRAM de l'ancienne carte graphique (horloge puce : ~clk_core)
    output wire        g_cke, g_cs_n, g_ras_n, g_cas_n, g_we_n,
    output wire [10:0] g_a,
    output wire [1:0]  g_ba,
    output wire [3:0]  g_dqm,
    input  wire [31:0] g_dq_i,
    output wire [31:0] g_dq_o,
    output wire        g_dq_oe,
    // ---- bus vers une carte E/S externe (ES_INTERNE = 0) ; le tri-etat est au bord de la puce, dans le sommet ----
    output wire        x_clk, x_rst_n, x_we, x_req, x_ad_oe,
    output wire [7:0]  x_ad_o,
    input  wire [7:0]  x_ad_i,
    input  wire        x_ack, x_rdy_n,
    output wire        halted
);
    wire cu_tx, eu_tx, c_bclk, c_ws, c_din, c_pa, e_bclk, e_ws, e_din, e_pa;
    assign uart_tx = MASQUE[4] ? eu_tx : cu_tx;
    assign {i2s_bclk, i2s_ws, i2s_din, pa_en} = MASQUE[7] ? {e_bclk, e_ws, e_din, e_pa} : {c_bclk, c_ws, c_din, c_pa};
    // ---- resets de la carte CPU (im1r_top) ----
    wire cpu_ok = lock & ~btn_rst;
    reg [1:0] rp_vid, rp_sys;
    always @(posedge clk_sys or negedge lock)   if (!lock)   rp_vid <= 2'b00; else rp_vid <= {rp_vid[0], 1'b1};
    always @(posedge clk_sys or negedge cpu_ok) if (!cpu_ok) rp_sys <= 2'b00; else rp_sys <= {rp_sys[0], 1'b1};
    wire rst_vid_n = rp_vid[1], rst_pix_n = rp_sys[1];

    // ---- le bus, sans tri-etat ----
    wire        bus_clk = BUS_INV ? ~clk_sys : clk_sys;
    wire        bus_we, req_es, req_gfx, ack_es, ack_gfx, rdy_n_es, rdy_n_gfx;
    wire [7:0]  cpu_ad_o, es_ad_o, gfx_ad_o;
    wire        cpu_ad_oe, es_ad_oe, gfx_ad_oe;
    wire [7:0]  bus_ad = cpu_ad_oe ? cpu_ad_o : es_ad_oe ? es_ad_o : gfx_ad_oe ? gfx_ad_o : 8'hFF;

    // ---- coeur CPU ----
    im1r_core #(.MONITOR_HEX(MONITOR_HEX), .EXT_HEX(EXT_HEX), .FONT_HEX(FONT_HEX), .LED_MODE(4),
                .REMOTE_MASK(MASQUE), .REMOTE_SAFE(SUR), .BUS_RX_NEG(RX_NEG),
                .GFX_MASK(16'h0C00), .GFX_MIRROR(3'b111), .GFX_WIN(1),
                .CPU_VIDEO(0), .CPU_RAPIDE(1), .CACHE_DONNEES(1), .SDRAM_RD_EXTRA(SDRAM_RD_EXTRA)) u_cpu (
        .clk_pix(clk_sys), .rst_pix_n(rst_pix_n), .rst_vid_n(rst_vid_n),
        .clk_usb(1'b0), .rst_usb_n(rst_pix_n), .btn_s2(btn_b), .leds(leds_cpu),
        .uart_tx(cu_tx), .uart_rx(uart_rx),
        .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_cs(sd_cs), .sd_miso(sd_miso),
        .usb_dp_i(1'b0), .usb_dm_i(1'b0), .usb_dp_o(), .usb_dm_o(), .usb_oe(),
        .tmds_r(), .tmds_g(), .tmds_b(), .i2s_bclk(c_bclk), .i2s_ws(c_ws), .i2s_din(c_din), .pa_en(c_pa),
        .sd_cke(c_cke), .sd_cs_n(c_cs_n), .sd_ras_n(c_ras_n), .sd_cas_n(c_cas_n), .sd_we_n(c_we_n),
        .sd_addr(c_a), .sd_ba(c_ba), .sd_dqm(c_dqm), .sd_dq_i(c_dq_i), .sd_dq_o(c_dq_o), .sd_dq_oe(c_dq_oe),
        .bus_req_es(req_es), .bus_we(bus_we), .bus_ad_o(cpu_ad_o), .bus_ad_oe(cpu_ad_oe), .bus_ad_i(bus_ad),
        .bus_ack_es(ack_es), .bus_rdy_n_es(rdy_n_es),
        .bus_req_gfx(req_gfx), .bus_ack_gfx(ack_gfx), .bus_rdy_n_gfx(rdy_n_gfx), .halted(halted)
    );

    generate if (ES_INTERNE) begin : g_es
    // ---- coeur E/S (resets de im1es_top) ----
    reg [1:0] rs, ru;
    reg [3:0] por = 4'd0;
    wire usb_ok = lock & rst_pix_n;
    always @(posedge bus_clk or negedge rst_pix_n) if (!rst_pix_n) rs <= 2'b00; else rs <= {rs[0], 1'b1};
    always @(posedge clk_usb or negedge usb_ok)    if (!usb_ok)    ru <= 2'b00; else ru <= {ru[0], 1'b1};
    always @(posedge bus_clk) if (!por[3]) por <= por + 4'd1;
    im1es_core #(.USB_MS_TICKS(USB_MS_TICKS), .USB_POLL_MS(USB_POLL_MS)) u_es (
        .clk(bus_clk), .rst_n(rs[1]), .clk27(clk_sys), .btn_s1(btn_a), .btn_s2(btn_b), .leds(leds_es),
        .req_i(req_es), .we_i(bus_we), .ad_i(bus_ad), .ad_o(es_ad_o), .ad_oe(es_ad_oe), .ack_o(ack_es), .rdy_n_o(rdy_n_es),
        .uart_tx(eu_tx), .uart_rx(uart_rx), .clk_usb(clk_usb), .rst_usb_n(ru[1]),
        .usb_dp_i(usb1_dp_i), .usb_dm_i(usb1_dm_i), .usb_dp_o(usb1_dp_o), .usb_dm_o(usb1_dm_o), .usb_oe(usb1_oe),
        .usb2_dp_i(usb2_dp_i), .usb2_dm_i(usb2_dm_i), .usb2_dp_o(usb2_dp_o), .usb2_dm_o(usb2_dm_o), .usb2_oe(usb2_oe),
        .rst_clk_n(por[3]), .i2s_bclk(e_bclk), .i2s_ws(e_ws), .i2s_din(e_din), .pa_en(e_pa)
    );

        assign x_clk = 1'b0; assign x_rst_n = 1'b0; assign x_we = 1'b0; assign x_req = 1'b0; assign x_ad_oe = 1'b0; assign x_ad_o = 8'h00;
    end else begin : g_ext
        assign x_clk = bus_clk; assign x_rst_n = rst_pix_n; assign x_we = bus_we; assign x_req = req_es;
        assign x_ad_oe = cpu_ad_oe; assign x_ad_o = cpu_ad_o;
        assign es_ad_o = x_ad_i; assign es_ad_oe = ~cpu_ad_oe & ~gfx_ad_oe; assign ack_es = x_ack; assign rdy_n_es = x_rdy_n;
        assign leds_es = 6'd0; assign eu_tx = 1'b1; assign {usb1_dp_o, usb1_dm_o, usb1_oe, usb2_dp_o, usb2_dm_o, usb2_oe} = 6'd0;
        assign {e_bclk, e_ws, e_din, e_pa} = 4'd0;
    end endgenerate
    // ---- coeur GPU ----
    im1gfx_core #(.VIDEO_720P(VIDEO_720P), .SIM_PETIT(SIM_PETIT), .FONT_HEX(FONT_HEX), .SELFTEST_WORDS(SELFTEST_WORDS)) u_gfx (
        .bus_clk(bus_clk), .bus_rst_n(rst_pix_n), .bus_req(req_gfx), .bus_we(bus_we),
        .bus_ad_i(bus_ad), .bus_ad_o(gfx_ad_o), .bus_ad_oe(gfx_ad_oe), .bus_ack(ack_gfx), .bus_rdy_n(rdy_n_gfx),
        .clk_core(clk_core), .clk_pix(clk_vid), .rst_loc_n(lock),
        .tmds_r(tmds_r), .tmds_g(tmds_g), .tmds_b(tmds_b), .dbg_rgb(), .dbg_de(), .dbg_hs(), .dbg_vs(),
        .sd_cke(g_cke), .sd_cs_n(g_cs_n), .sd_ras_n(g_ras_n), .sd_cas_n(g_cas_n), .sd_we_n(g_we_n),
        .sd_addr(g_a), .sd_ba(g_ba), .sd_dqm(g_dqm), .sd_dq_i(g_dq_i), .sd_dq_o(g_dq_o), .sd_dq_oe(g_dq_oe),
        .leds(leds_gfx), .pll_vid_lock(lock), .pll_core_lock(lock)
    );
`ifdef IM1_SIM
    integer n_multi = 0;                 // deux « cartes » qui conduisent AD ensemble : masque par le mux, compte ici
    always @(negedge clk_sys) if (rst_pix_n && (cpu_ad_oe + es_ad_oe + gfx_ad_oe > 1)) n_multi = n_multi + 1;
    always @(posedge clk_sys) if (rst_pix_n && (cpu_ad_oe + es_ad_oe + gfx_ad_oe > 1)) n_multi = n_multi + 1;
`endif
endmodule
