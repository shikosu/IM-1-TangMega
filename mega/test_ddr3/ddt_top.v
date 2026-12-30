// =============================================================================
//  ddt_top.v : sommet du bitstream de test DDR3 (Tang Mega 138K Dock, GW5AST-LV138PG484AC1/I0, version C)
// =============================================================================
//  Ce n'est PAS l'IM-1 : un projet à part, à charger en SRAM (jamais en flash). Il disparaît à l'extinction.
//
//    quartz 50 MHz ──► PLL (VCO 800 MHz) ──► memory_clk 400 MHz ──► IP DDR3 Gowin ──► 2 puces, bus de 32 bits
//                                                                      │ clk_out = 100 MHz
//                                                                      └──► ddt_test ──► UART (U15) ──► Mac
//
//  Bouton 0 du Dock (AA13) = recommencer. LED V13 : éteinte = calibration en cours ; clignote = essais sans
//  erreur ; allumée fixe = une erreur a été vue ou la DDR3 ne répond plus.
//  Tant que la calibration n'est pas finie, une ligne part chaque seconde sur l'UART (domaine 50 MHz) : un port
//  série totalement muet veut donc dire que l'on n'écoute pas le bon port, ou que la puce n'est pas chargée.
// =============================================================================
module ddt_top (
    input  wire        clk50,                          // V22
    input  wire        btn_n,                          // AA13, appuyé = 0
    output wire        uart_tx,                        // U15
    output wire        led_n,                          // V13, allumée à 0
    output wire [14:0] ddr_addr,
    output wire [2:0]  ddr_bank,
    output wire        ddr_cs, ddr_ras, ddr_cas, ddr_we, ddr_ck, ddr_ck_n, ddr_cke, ddr_odt, ddr_reset_n,
    output wire [3:0]  ddr_dm,
    inout  wire [31:0] ddr_dq,
    inout  wire [3:0]  ddr_dqs, ddr_dqs_n
);
    // ---- reset : 1,3 ms après la mise en marche ou après le relâchement du bouton (anti-rebond) ----
    reg  [2:0]  b = 3'b000;
    reg  [16:0] rc = 17'd0;
    always @(posedge clk50) begin
        b <= {b[1:0], btn_n};
        if (!b[2]) rc <= 17'd0; else if (!rc[16]) rc <= rc + 17'd1;
    end
    reg rst50_n = 1'b0;
    always @(posedge clk50) rst50_n <= rc[16];

    // ---- horloge : 50 x 16 = 800 MHz, / 2 = 400 MHz sur la sortie 2 (imposée par l'IP, guide § 4.4.4) ----
    wire memory_clk, pll_lock, pll_stop, pll_brut, pll_rst;
    wire [5:0] icpsel;
    wire [2:0] lpfres;
    PLL_INIT #(.CLK_PERIOD(20), .MULTI_FAC(16)) u_pll_init (
        .CLKIN(clk50), .I_RST(~rst50_n), .PLLLOCK(pll_brut), .O_RST(pll_rst), .ICPSEL(icpsel), .LPFRES(lpfres), .O_LOCK(pll_lock));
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

    // ---- IP DDR3 ----
    wire         u, ddr_rst, calib, cmd_ready, wr_data_rdy, cmd_en, wr_data_en, rd_data_valid;
    wire [2:0]   cmd;
    wire [28:0]  addr;
    wire [255:0] wr_data, rd_data;
    wire [31:0]  wr_data_mask;
    DDR3_Memory_Interface_Top u_ddr3 (
        .memory_clk(memory_clk), .pll_stop(pll_stop), .clk(clk50), .rst_n(rst50_n), .pll_lock(pll_lock),
        .cmd_ready(cmd_ready), .cmd(cmd), .cmd_en(cmd_en), .addr(addr),
        .wr_data_rdy(wr_data_rdy), .wr_data(wr_data), .wr_data_en(wr_data_en), .wr_data_end(wr_data_en), .wr_data_mask(wr_data_mask),
        .rd_data(rd_data), .rd_data_valid(rd_data_valid), .rd_data_end(),
        .sr_req(1'b0), .ref_req(1'b0), .sr_ack(), .ref_ack(), .burst(1'b0),
        .init_calib_complete(calib), .clk_out(u), .ddr_rst(ddr_rst),
        .O_ddr_addr(ddr_addr), .O_ddr_ba(ddr_bank), .O_ddr_cs_n(ddr_cs), .O_ddr_ras_n(ddr_ras), .O_ddr_cas_n(ddr_cas),
        .O_ddr_we_n(ddr_we), .O_ddr_clk(ddr_ck), .O_ddr_clk_n(ddr_ck_n), .O_ddr_cke(ddr_cke), .O_ddr_odt(ddr_odt),
        .O_ddr_reset_n(ddr_reset_n), .O_ddr_dqm(ddr_dm), .IO_ddr_dq(ddr_dq), .IO_ddr_dqs(ddr_dqs), .IO_ddr_dqs_n(ddr_dqs_n));

    // ---- durée de la calibration, et message d'attente (50 MHz) ----
    reg  [2:0]  c50 = 3'd0;
    reg  [5:0]  us_div = 6'd0;
    reg  [31:0] us = 32'd0;
    always @(posedge clk50)
        if (!rst50_n) begin c50 <= 3'd0; us_div <= 6'd0; us <= 32'd0; end
        else begin
            c50 <= {c50[1:0], calib};
            if (us_div == 6'd49) begin us_div <= 6'd0; if (!c50[2]) us <= us + 32'd1; end else us_div <= us_div + 6'd1;
        end
    localparam integer NM = 36;                                // 34 caractères + retour à la ligne
    localparam [8*NM-1:0] MSG = {"DDR3 : calibration non terminee...", 8'h0D, 8'h0A};
    reg  [25:0] sec = 26'd0;
    reg  [5:0]  mi = 6'd63;
    reg         m_go = 1'b0;
    wire        m_pret, tx50;
    ddt_uart_tx #(.CPB(434)) u_tx50 (.clk(clk50), .rst_n(rst50_n), .data(MSG[8*(NM-1-mi) +: 8]), .start(m_go), .pret(m_pret), .tx(tx50));
    always @(posedge clk50) begin
        m_go <= 1'b0;
        if (!rst50_n || c50[2]) begin sec <= 26'd0; mi <= 6'd63; end
        else if (mi == 6'd63) begin if (sec == 26'd49_999_999) begin sec <= 26'd0; mi <= 6'd0; m_go <= 1'b1; end else sec <= sec + 26'd1; end
        else if (m_pret && !m_go) begin if (mi == NM - 1) mi <= 6'd63; else begin mi <= mi + 6'd1; m_go <= 1'b1; end end
    end

    // ---- auto-test (100 MHz) : démarre 2,6 ms après la calibration ----
    reg  [18:0] dem;
    reg  [1:0]  cs;
    always @(posedge u or posedge ddr_rst)
        if (ddr_rst) begin cs <= 2'd0; dem <= 19'd0; end
        else begin cs <= {cs[0], calib}; if (!cs[1]) dem <= 19'd0; else if (!dem[18]) dem <= dem + 19'd1; end
    reg         t_rst_n;
    always @(posedge u or posedge ddr_rst) if (ddr_rst) t_rst_n <= 1'b0; else t_rst_n <= dem[18];
    reg  [31:0] us_u;
    always @(posedge u) if (!t_rst_n) us_u <= us;              // stable : le compteur s'est arrêté 2,6 ms plus tôt
    wire        tx100, faute, bat;
    ddt_test u_test (
        .clk(u), .rst_n(t_rst_n), .calib_us(us_u),
        .cmd_ready(cmd_ready), .wr_data_rdy(wr_data_rdy), .cmd_en(cmd_en), .cmd(cmd), .addr(addr), .wr_data(wr_data),
        .wr_data_en(wr_data_en), .wr_data_mask(wr_data_mask), .rd_data(rd_data), .rd_data_valid(rd_data_valid),
        .uart_tx(tx100), .faute(faute), .bat(bat));
    assign uart_tx = c50[2] ? tx100 : tx50;

    reg  [25:0] cl;
    always @(posedge u) cl <= cl + 26'd1;
    assign led_n = ~(t_rst_n && (faute || cl[25]));
endmodule
