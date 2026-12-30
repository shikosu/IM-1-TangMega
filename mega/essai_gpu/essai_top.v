// =============================================================================
//  essai_top : essai du GPU de portage sur la vraie DDR3 (Tang Mega 138K Dock 31005, GW5AST-LV138PG484AC1/I0, version C)
// =============================================================================
//  Ce n'est PAS l'IM-1 : a charger en SRAM (jamais en flash). Il n'y a pas de CPU : un petit sequenceur (essai_seq) le remplace sur le bus.
//
//   essai_seq ─ im1r_gbridge ─ bus 8 bits ─ GPU complet (cache compris) ─ im1m_pont_gpu ┐
//     25,2 MHz                                  74,25 MHz                               ├─ im1m_arb ─ IP DDR3 Gowin ─ 2 puces, 32 bits
//                                               └─ HDMI 720p          essai_cpu ────────┘   100 MHz
//
//  Horloges, toutes tirees du quartz de 50 MHz : memoire 400 (IP : 100), coeur 74,25, serie 371,25 (pixel : / 5 = 74,25), bus 25,2 MHz.
//  UART (U15, 115 200 bauds) : une ligne par seconde. PMOD0 : 6 LED du GPU, puis « horloges stables » et « DDR3 prete ». Bouton 0 (AA13) : recommencer.
//  LED V13 : eteinte = demarrage ; clignote = tout est juste ; fixe = une erreur a ete vue.
// =============================================================================
module essai_top #(
    parameter integer SELFTEST_WORDS = 2_097_152, parameter integer PERIODE_UART = 25_200_000, parameter integer CPU_LN = 10
) (
    input  wire        clk50,                          // V22
    input  wire        btn_n,                          // AA13, appuye = 0
    output wire        uart_tx,                        // U15
    output wire        led_n,                          // V13, allumee a 0
    output wire [7:0]  pmod_led_n,                     // PMOD0, allumees a 0 (sens du module non verifie : s'il est inverse, les LED le sont aussi)
    output wire        hdmi_dir,                       // K14 = 1 : HDMI en sortie (Dock 31005 seulement)
    output wire [2:0]  tmds_d_p, tmds_d_n,
    output wire        tmds_clk_p, tmds_clk_n,
    output wire [14:0] ddr_addr,
    output wire [2:0]  ddr_bank,
    output wire        ddr_cs, ddr_ras, ddr_cas, ddr_we, ddr_ck, ddr_ck_n, ddr_cke, ddr_odt, ddr_reset_n,
    output wire [3:0]  ddr_dm,
    inout  wire [31:0] ddr_dq,
    inout  wire [3:0]  ddr_dqs, ddr_dqs_n
);
    assign hdmi_dir = 1'b1;
    // ---- reset : 1,3 ms apres la mise en marche ou le relachement du bouton ----
    reg [2:0] b = 3'b000; reg [16:0] rc = 17'd0; reg rst50_n = 1'b0;
    always @(posedge clk50) begin b <= {b[1:0], btn_n}; if (!b[2]) rc <= 17'd0; else if (!rc[16]) rc <= rc + 17'd1; rst50_n <= rc[16]; end

    // ---- PLL de la memoire : 50 x 16 = 800 MHz, / 2 sur la sortie 2 (imposee par l'IP). Meme instance que mega/test_ddr3 (emplacement fixe par le .cst) ----
    wire memory_clk, lk_mem, pll_stop, pll_brut, pll_rst; wire [5:0] icpsel; wire [2:0] lpfres;
    PLL_INIT #(.CLK_PERIOD(20), .MULTI_FAC(16)) u_pll_init (
        .CLKIN(clk50), .I_RST(~rst50_n), .PLLLOCK(pll_brut), .O_RST(pll_rst), .ICPSEL(icpsel), .LPFRES(lpfres), .O_LOCK(lk_mem));
    PLL #(
        .FCLKIN("50"), .IDIV_SEL(1), .FBDIV_SEL(1), .MDIV_SEL(16), .MDIV_FRAC_SEL(0), .ODIV2_SEL(2),
        .CLKOUT0_EN("FALSE"), .CLKOUT1_EN("FALSE"), .CLKOUT2_EN("TRUE"), .CLKOUT3_EN("FALSE"),
        .CLKFB_SEL("INTERNAL"), .DYN_ICP_SEL("TRUE"), .DYN_LPF_SEL("TRUE"), .LPF_CAP(2'b00)
    ) u_pll (
        .CLKIN(clk50), .CLKFB(1'b0), .RESET(pll_rst), .PLLPWD(1'b0), .RESET_I(1'b0), .RESET_O(1'b0),
        .CLKOUT0(), .CLKOUT1(), .CLKOUT2(memory_clk), .CLKOUT3(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6(), .CLKFBOUT(), .LOCK(pll_brut),
        .FBDSEL(6'd0), .IDSEL(6'd0), .MDSEL(7'd0), .MDSEL_FRAC(3'd0), .ODSEL0(7'd0), .ODSEL0_FRAC(3'd0),
        .ODSEL1(7'd0), .ODSEL2(7'd0), .ODSEL3(7'd0), .ODSEL4(7'd0), .ODSEL5(7'd0), .ODSEL6(7'd0),
        .DT0(4'd0), .DT1(4'd0), .DT2(4'd0), .DT3(4'd0), .ICPSEL(icpsel), .LPFRES(lpfres), .LPFCAP(2'b00),
        .PSSEL(3'd0), .PSDIR(1'b0), .PSPULSE(1'b0),
        .ENCLK0(1'b1), .ENCLK1(1'b1), .ENCLK2(pll_stop), .ENCLK3(1'b1), .ENCLK4(1'b1), .ENCLK5(1'b1), .ENCLK6(1'b1),
        .SSCPOL(1'b0), .SSCON(1'b0), .SSCMDSEL(7'd0), .SSCMDSEL_FRAC(3'd0));
    // ---- autres horloges (rapports/2_primitives.md § 2.2) ----
    wire clk_core, clk_ser, clk_pix, clk_bus, lk_core, lk_vid, lk_bus;
    essai_pll #(.IDIV(2), .MDIV(37), .MFRAC(1), .OD0(12), .OD0F(4)) pll_core (.clkin(clk50), .reset(~rst50_n), .clk0(clk_core), .lock(lk_core));      // 928,125 / 12,5
    essai_pll #(.IDIV(2), .MDIV(37), .MFRAC(1), .OD0(2),  .OD0F(4)) pll_vid  (.clkin(clk50), .reset(~rst50_n), .clk0(clk_ser),  .lock(lk_vid));       // 928,125 / 2,5
    essai_pll #(.IDIV(1), .MDIV(23), .MFRAC(5), .OD0(46), .OD0F(7)) pll_bus  (.clkin(clk50), .reset(~rst50_n), .clk0(clk_bus),  .lock(lk_bus));       // 1181,25 / 46,875
    CLKDIV u_clkdiv (.RESETN(lk_vid), .HCLKIN(clk_ser), .CLKOUT(clk_pix), .CALIB(1'b1));
    defparam u_clkdiv.DIV_MODE = "5";

    // ---- un seul reset pour tout ce qui parle a la memoire : asynchrone, relache dans chaque horloge ----
    wire u, ddr_rst, calib;
    wire ok_n = rst50_n & lk_mem & lk_core & lk_vid & lk_bus & ~ddr_rst;
    reg [1:0] r_u, r_b; always @(posedge u or negedge ok_n) if (!ok_n) r_u <= 2'b00; else r_u <= {r_u[0], 1'b1};
    always @(posedge clk_bus or negedge ok_n) if (!ok_n) r_b <= 2'b00; else r_b <= {r_b[0], 1'b1};
    reg [2:0] cal_c, cal_u; always @(posedge clk_core or negedge ok_n) if (!ok_n) cal_c <= 3'd0; else cal_c <= {cal_c[1:0], calib};
    always @(posedge u or negedge ok_n) if (!ok_n) cal_u <= 3'd0; else cal_u <= {cal_u[1:0], calib};

    // ---- maitre du bus ----
    wire s_rd, s_wr, stall, rfail, bloque; wire [15:0] s_a, s_d, s_q, n_ok, n_faux; wire [1:0] autotest; wire [7:0] n_reg, n_tard, n_lien; wire [31:0] somme;
    essai_seq u_seq (.clk(clk_bus), .rst_n(r_b[1]), .start_rd(s_rd), .start_wr(s_wr), .addr(s_a), .wdata(s_d), .stall(stall), .rdata(s_q), .rfail(rfail),
        .autotest(autotest), .n_ok(n_ok), .n_faux(n_faux), .n_reg(n_reg), .n_tard(n_tard), .n_lien(n_lien), .somme(somme), .bloque(bloque));
    wire b_req, b_we, b_ack, b_rdy_n, b_oe, g_oe; wire [7:0] b_o, g_o; wire [7:0] ad = b_oe ? b_o : g_oe ? g_o : 8'hFF;
    im1r_gbridge #(.RX_NEG(1)) u_pontbus (.clk(clk_bus), .rst_n(r_b[1]), .start_rd(s_rd), .start_wr(s_wr), .addr(s_a), .wdata(s_d), .stall(stall), .rdata(s_q), .rfail(rfail),
        .stat(), .stat_clr(1'b0), .bus_free(1'b1), .on_bus(), .req_o(b_req), .we_o(b_we), .ad_o(b_o), .ad_oe(b_oe), .ad_i(ad), .ack_i(b_ack), .rdy_n_i(b_rdy_n));

    // ---- GPU ----
    wire m_rst_n, mv, mw, mr, rv, rr; wire [17:0] ma; wire [255:0] md, rd; wire [15:0] mm; wire [9:0] qr, qg, qb; wire [5:0] leds;
    im1gfx_core #(.VIDEO_720P(1), .CORE_HZ(74_250_000), .FONT_HEX("font_ref.hex"), .SELFTEST_WORDS(SELFTEST_WORDS)) u_gpu (
        .bus_clk(~clk_bus), .bus_rst_n(r_b[1]), .bus_req(b_req), .bus_we(b_we), .bus_ad_i(ad), .bus_ad_o(g_o), .bus_ad_oe(g_oe), .bus_ack(b_ack), .bus_rdy_n(b_rdy_n),
        .clk_core(clk_core), .clk_pix(clk_pix), .rst_loc_n(ok_n), .tmds_r(qr), .tmds_g(qg), .tmds_b(qb), .dbg_rgb(), .dbg_de(), .dbg_hs(), .dbg_vs(),
        .sd_cke(), .sd_cs_n(), .sd_ras_n(), .sd_cas_n(), .sd_we_n(), .sd_addr(), .sd_ba(), .sd_dqm(), .sd_dq_i(32'd0), .sd_dq_o(), .sd_dq_oe(),
        .leds(leds), .pll_vid_lock(lk_vid), .pll_core_lock(lk_core),
        .mem_pret(cal_c[2]), .mem_rst_n(m_rst_n), .mem_v(mv), .mem_we(mw), .mem_a(ma), .mem_d(md), .mem_m(mm), .mem_r(mr), .mem_rv(rv), .mem_rd(rd), .mem_rr(rr));

    // ---- pont, charge du CPU, arbitre, IP ----
    wire gv, gw, cv, cw; wire [17:0] ga, ca; wire [255:0] gd, cd, prd; wire [31:0] gm; wire [1:0] pre, prv; wire [31:0] n_lu; wire [15:0] c_faux;
    im1m_pont_gpu u_pont (.clk(clk_core), .rst_n(m_rst_n), .m_v(mv), .m_we(mw), .m_a(ma), .m_d(md), .m_m(mm), .m_r(mr), .r_v(rv), .r_d(rd), .r_r(rr),
        .uclk(u), .urst_n(r_u[1]), .q_v(gv), .q_we(gw), .q_a(ga), .q_d(gd), .q_m(gm), .q_re(pre[1]), .p_rv(prv[1]), .p_rd(prd));
    essai_cpu #(.LN(CPU_LN)) u_cpu (.clk(u), .rst_n(r_u[1]), .p_v(cv), .p_we(cw), .p_a(ca), .p_d(cd), .p_re(pre[0]), .p_rv(prv[0]), .p_rd(prd), .n_lu(n_lu), .n_faux(c_faux));
    wire cmd_ready, wr_data_rdy, cmd_en, wr_data_en, rd_data_valid; wire [2:0] cmd; wire [28:0] addr; wire [255:0] wr_data, rd_data; wire [31:0] wr_data_mask;
    im1m_arb u_arb (.uclk(u), .urst_n(r_u[1]), .pret(cal_u[2]), .p_v({gv, cv}), .p_we({gw, cw}), .p_a({1'b1, ga, 1'b0, ca}), .p_d({gd, cd}), .p_m({gm, 32'd0}), .p_re(pre), .p_rv(prv), .p_rd(prd),
        .cmd_ready(cmd_ready), .wr_data_rdy(wr_data_rdy), .cmd(cmd), .cmd_en(cmd_en), .addr(addr), .wr_data(wr_data), .wr_data_en(wr_data_en), .wr_data_mask(wr_data_mask),
        .rd_data(rd_data), .rd_data_valid(rd_data_valid));
    DDR3_Memory_Interface_Top u_ddr3 (
        .memory_clk(memory_clk), .pll_stop(pll_stop), .clk(clk50), .rst_n(rst50_n), .pll_lock(lk_mem),
        .cmd_ready(cmd_ready), .cmd(cmd), .cmd_en(cmd_en), .addr(addr),
        .wr_data_rdy(wr_data_rdy), .wr_data(wr_data), .wr_data_en(wr_data_en), .wr_data_end(wr_data_en), .wr_data_mask(wr_data_mask),
        .rd_data(rd_data), .rd_data_valid(rd_data_valid), .rd_data_end(),
        .sr_req(1'b0), .ref_req(1'b0), .sr_ack(), .ref_ack(), .burst(1'b0),
        .init_calib_complete(calib), .clk_out(u), .ddr_rst(ddr_rst),
        .O_ddr_addr(ddr_addr), .O_ddr_ba(ddr_bank), .O_ddr_cs_n(ddr_cs), .O_ddr_ras_n(ddr_ras), .O_ddr_cas_n(ddr_cas),
        .O_ddr_we_n(ddr_we), .O_ddr_clk(ddr_ck), .O_ddr_clk_n(ddr_ck_n), .O_ddr_cke(ddr_cke), .O_ddr_odt(ddr_odt),
        .O_ddr_reset_n(ddr_reset_n), .O_ddr_dqm(ddr_dm), .IO_ddr_dq(ddr_dq), .IO_ddr_dqs(ddr_dqs), .IO_ddr_dqs_n(ddr_dqs_n));

    // ---- HDMI ----
    reg [1:0] r_p; always @(posedge clk_pix or negedge ok_n) if (!ok_n) r_p <= 2'b00; else r_p <= {r_p[0], 1'b1};
    wire [39:0] sy = {10'b1111100000, qr, qg, qb}; wire [3:0] sr;                    // [3] horloge, [2] rouge, [1] vert, [0] bleu ; D0 part en premier
    genvar g; generate for (g = 0; g < 4; g = g + 1) begin : voie
        OSER10 u_ser (.Q(sr[g]), .D0(sy[g*10]), .D1(sy[g*10+1]), .D2(sy[g*10+2]), .D3(sy[g*10+3]), .D4(sy[g*10+4]), .D5(sy[g*10+5]), .D6(sy[g*10+6]), .D7(sy[g*10+7]),
            .D8(sy[g*10+8]), .D9(sy[g*10+9]), .PCLK(clk_pix), .FCLK(clk_ser), .RESET(~r_p[1]));
    end endgenerate
    ELVDS_OBUF u_o0 (.I(sr[0]), .O(tmds_d_p[0]), .OB(tmds_d_n[0])); ELVDS_OBUF u_o1 (.I(sr[1]), .O(tmds_d_p[1]), .OB(tmds_d_n[1]));
    ELVDS_OBUF u_o2 (.I(sr[2]), .O(tmds_d_p[2]), .OB(tmds_d_n[2])); ELVDS_OBUF u_oc (.I(sr[3]), .O(tmds_clk_p),  .OB(tmds_clk_n));

    // ---- compteurs de la charge du CPU, lus depuis le bus : photo sur demande (bascule aller, bascule retour) ----
    reg dem, rep; reg [2:0] dem_u, rep_b; reg [47:0] ph_u, ph_b;
    always @(posedge u or negedge ok_n) if (!ok_n) begin dem_u <= 3'd0; rep <= 1'b0; ph_u <= 48'd0; end
        else begin dem_u <= {dem_u[1:0], dem}; if (dem_u[2] != rep) begin ph_u <= {c_faux, n_lu}; rep <= dem_u[2]; end end
    always @(posedge clk_bus or negedge ok_n) if (!ok_n) begin rep_b <= 3'd0; dem <= 1'b0; ph_b <= 48'd0; end
        else begin rep_b <= {rep_b[1:0], rep}; if (rep_b[2] == dem) begin ph_b <= ph_u; dem <= ~dem; end end
    wire faute = autotest[1] | (|n_faux) | (|n_reg) | (|n_tard) | (|n_lien) | (|ph_b[47:32]) | bloque;
    // ---- etat sur l'UART (quartets de val, du plus faible au plus fort) ----
    localparam integer N = 102;
    localparam [8*N-1:0] TXT = {"GPU+DDR3 autotest=", 8'h80, " images justes=", 8'h84, 8'h83, 8'h82, 8'h81, " fausses=", 8'h88, 8'h87, 8'h86, 8'h85,
        " tard=", 8'h8A, 8'h89, " bus=", 8'h8C, 8'h8B, 8'h8E, 8'h8D, " cpu=", 8'h96, 8'h95, 8'h94, 8'h93, 8'h92, 8'h91, 8'h90, 8'h8F, " faux=", 8'h9A, 8'h99, 8'h98, 8'h97, " bloque=", 8'h9B, 8'h0D, 8'h0A};
    essai_uart #(.PERIODE(PERIODE_UART), .N(N), .TXT(TXT)) u_uart (.clk(clk_bus), .rst_n(r_b[1]), .tx(uart_tx),
        .val({16'd0, 3'd0, bloque, ph_b[47:32], ph_b[31:0], n_lien, n_reg, n_tard, n_faux, n_ok, 2'd0, autotest}));
    // ---- LED ----
    reg [24:0] cl = 25'd0; reg [1:0] f50; reg [2:0] c50; always @(posedge clk50) begin cl <= cl + 25'd1; f50 <= {f50[0], faute}; c50 <= {c50[1:0], calib & rst50_n}; end
    assign led_n = ~(c50[2] & (f50[1] | cl[24]));
    assign pmod_led_n = ~{c50[2], lk_mem & lk_core & lk_vid & lk_bus, leds};
endmodule
