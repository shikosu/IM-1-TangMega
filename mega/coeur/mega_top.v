// =============================================================================
//  mega_top : l'IM-1 sur la Tang Mega 138K Dock (31005, GW5AST-LV138PG484AC1/I0, version C)
// =============================================================================
//  Tout ce qui depend de la puce : PLL, IP DDR3, HDMI, tri-etats USB, broches. L'ordinateur est dans mega_coeur.v. A charger EN SRAM pendant la mise au point.
//
//  quartz 50 MHz ─┬─ u_pll    : 400 MHz   memoire DDR3 (l'IP rend 100 MHz, u)
//                 ├─ pll_core : 74,25     coeur du GPU
//                 ├─ pll_vid  : 371,25    serie HDMI ; / 5 = 74,25 (pixel)
//                 ├─ pll_bus  : 25,2      CPU, E/S, bus
//                 └─ pll_usb  : 48        hotes USB
//
//  Boutons du Dock : 0 (AA13) reset, 1 (AB13) S1, 2 (Y12) S2. PMOD0 (module PMOD-LEDx8) : les 6 LED de l'IM-1, puis « horloges stables » et « DDR3 prete ».
//  LED V13 : allumee = DDR3 prete et CPU en marche ; clignote = CPU arrete (HALT) ; eteinte = demarrage.
//  Son : prise jack (PT8211 + ampli, commande active a 0). USB : port 1 = USB-A soude (interrupteur SW4 sur FPGA), port 2 = J13 (broches 14 D+, 13 D-, avec 15 kohms vers la masse), plus tard.
// =============================================================================
module mega_top #(parameter integer SELFTEST_WORDS = 2_097_152, parameter integer USB_MS_TICKS = 48000, parameter integer REBOND = 17) (
    input  wire        clk50,                          // V22
    input  wire [2:0]  btn_n,                          // AA13, AB13, Y12, appuye = 0
    output wire        uart_tx,                        // U15, vers le Mac
    input  wire        uart_rx,                        // V14
    output wire        led_n,                          // V13, allumee a 0
    output wire [7:0]  pmod_led_n,                     // PMOD0, allumees a 0
    output wire        sd_clk, sd_cmd, sd_dat3,        // microSD en SPI : horloge, MOSI, CS (actif bas)
    input  wire        sd_dat0,                        //                  MISO
    output wire        hp_bck, hp_ws, hp_din, pa_en_n, // son
    inout  wire        usb1_dp, usb1_dm, usb2_dp, usb2_dm,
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
    // ---- reset de mise en marche : 1,3 ms ----
    reg [16:0] rc = 17'd0; reg rst50_n = 1'b0; always @(posedge clk50) begin if (!rc[16]) rc <= rc + 17'd1; rst50_n <= rc[16]; end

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
    wire clk_core, clk_ser, clk_pix, clk_bus, clk_usb, lk_core, lk_vid, lk_bus, lk_usb;
    essai_pll #(.IDIV(2), .MDIV(37), .MFRAC(1), .OD0(12), .OD0F(4)) pll_core (.clkin(clk50), .reset(~rst50_n), .clk0(clk_core), .lock(lk_core));      // 928,125 / 12,5
    essai_pll #(.IDIV(2), .MDIV(37), .MFRAC(1), .OD0(2),  .OD0F(4)) pll_vid  (.clkin(clk50), .reset(~rst50_n), .clk0(clk_ser),  .lock(lk_vid));       // 928,125 / 2,5
    essai_pll #(.IDIV(1), .MDIV(23), .MFRAC(5), .OD0(46), .OD0F(7)) pll_bus  (.clkin(clk50), .reset(~rst50_n), .clk0(clk_bus),  .lock(lk_bus));       // 1181,25 / 46,875
    essai_pll #(.IDIV(1), .MDIV(24), .MFRAC(0), .OD0(25), .OD0F(0)) pll_usb  (.clkin(clk50), .reset(~rst50_n), .clk0(clk_usb),  .lock(lk_usb));       // 1200 / 25
    CLKDIV u_clkdiv (.RESETN(lk_vid), .HCLKIN(clk_ser), .CLKOUT(clk_pix), .CALIB(1'b1));
    defparam u_clkdiv.DIV_MODE = "5";
    wire u, ddr_rst, calib;
    wire ok_n = rst50_n & lk_mem & lk_core & lk_vid & lk_bus & lk_usb & ~ddr_rst;

    // ---- l'ordinateur ----
    wire [5:0] leds; wire halted, ddr_ok, sd_cs, pa_en; wire [9:0] qr, qg, qb;
    wire p1, m1, o1, p2, m2, o2; assign usb1_dp = o1 ? p1 : 1'bz; assign usb1_dm = o1 ? m1 : 1'bz; assign usb2_dp = o2 ? p2 : 1'bz; assign usb2_dm = o2 ? m2 : 1'bz;
    wire cmd_ready, wr_data_rdy, cmd_en, wr_data_en, rd_data_valid; wire [2:0] cmd; wire [28:0] addr; wire [255:0] wr_data, rd_data; wire [31:0] wr_data_mask;
    assign sd_dat3 = ~sd_cs; assign pa_en_n = ~pa_en;
    mega_coeur #(.SELFTEST_WORDS(SELFTEST_WORDS), .USB_MS_TICKS(USB_MS_TICKS), .REBOND(REBOND)) u_im1 (
        .clk_sys(clk_bus), .clk_core(clk_core), .clk_vid(clk_pix), .clk_usb(clk_usb), .ok_n(ok_n), .btn_rst(~btn_n[0]), .btn_a(~btn_n[1]), .btn_b(~btn_n[2]),
        .leds(leds), .leds_cpu(), .leds_gfx(), .halted(halted), .ddr_ok(ddr_ok), .uart_tx(uart_tx), .uart_rx(uart_rx),
        .sd_sck(sd_clk), .sd_mosi(sd_cmd), .sd_cs(sd_cs), .sd_miso(sd_dat0),
        .usb1_dp_i(usb1_dp), .usb1_dm_i(usb1_dm), .usb2_dp_i(usb2_dp), .usb2_dm_i(usb2_dm), .usb1_dp_o(p1), .usb1_dm_o(m1), .usb1_oe(o1), .usb2_dp_o(p2), .usb2_dm_o(m2), .usb2_oe(o2),
        .i2s_bclk(hp_bck), .i2s_ws(hp_ws), .i2s_din(hp_din), .pa_en(pa_en), .tmds_r(qr), .tmds_g(qg), .tmds_b(qb),
        .uclk(u), .calib(calib), .cmd_ready(cmd_ready), .wr_data_rdy(wr_data_rdy), .cmd(cmd), .cmd_en(cmd_en), .addr(addr), .wr_data(wr_data), .wr_data_en(wr_data_en),
        .wr_data_mask(wr_data_mask), .rd_data(rd_data), .rd_data_valid(rd_data_valid));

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

    // ---- LED ----
    reg [23:0] cl = 24'd0; always @(posedge clk_bus) cl <= cl + 24'd1;
    assign led_n = ~(ddr_ok & (~halted | cl[23]));
    assign pmod_led_n = ~{ddr_ok, ok_n, leds};
endmodule
