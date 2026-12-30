// pll_mega.v : enveloppe d'ESSAI de la primitive PLL de la GW5AST-138 (UG306 §5.1), avec le module PLL_INIT livré avec
// l'IP Gowin (ipcore/PLL_ADV/data/PLL/pll_init.v) branché comme dans l'exemple officiel Sipeed cam2dvi (TMDS_PLL_60HZ.v).
// Fvco = FCLKIN / IDIV * FBDIV * (MDIV + MFRAC/8) ; Fout_x = Fvco / ODx ; Fout_0 = Fvco / (OD0 + OD0F/8).
// Bornes que l'outil applique a la GW5AST-LV138PG484AC1/I0 version C : PFD 19-81,25 MHz (PA2078, erreur), VCO 650-1300 MHz (PA1019, avertissement).
module pll_mega #(
    parameter FCLKIN = "50",
    parameter integer IDIV = 1, FBDIV = 1, MDIV = 24, MFRAC = 0,
    parameter integer OD0 = 8, OD0F = 0, OD1 = 8, OD2 = 8, OD3 = 8,
    parameter EN1 = "TRUE", EN2 = "FALSE", EN3 = "FALSE"
) (
    input  wire clkin, reset,
    output wire clk0, clk1, clk2, clk3, lock
);
    wire [5:0] icpsel;
    wire [2:0] lpfres;
    wire       pll_rst, pll_lock;
    PLL_INIT #(.CLK_PERIOD(20), .MULTI_FAC(FBDIV * MDIV)) u_init (
        .CLKIN(clkin), .I_RST(reset), .PLLLOCK(pll_lock), .O_RST(pll_rst), .ICPSEL(icpsel), .LPFRES(lpfres), .O_LOCK(lock));
    PLL #(
        .FCLKIN(FCLKIN), .IDIV_SEL(IDIV), .FBDIV_SEL(FBDIV), .MDIV_SEL(MDIV), .MDIV_FRAC_SEL(MFRAC),
        .ODIV0_SEL(OD0), .ODIV1_SEL(OD1), .ODIV2_SEL(OD2), .ODIV3_SEL(OD3), .ODIV0_FRAC_SEL(OD0F),
        .CLKOUT0_EN("TRUE"), .CLKOUT1_EN(EN1), .CLKOUT2_EN(EN2), .CLKOUT3_EN(EN3),
        .CLKFB_SEL("INTERNAL"), .DYN_ICP_SEL("TRUE"), .DYN_LPF_SEL("TRUE"), .LPF_CAP(2'b00)
    ) u_pll (
        .CLKIN(clkin), .CLKFB(1'b0), .RESET(pll_rst), .PLLPWD(1'b0), .RESET_I(1'b0), .RESET_O(1'b0),
        .CLKOUT0(clk0), .CLKOUT1(clk1), .CLKOUT2(clk2), .CLKOUT3(clk3), .CLKOUT4(), .CLKOUT5(), .CLKOUT6(),
        .CLKFBOUT(), .LOCK(pll_lock),
        .FBDSEL(6'd0), .IDSEL(6'd0), .MDSEL(7'd0), .MDSEL_FRAC(3'd0), .ODSEL0(7'd0), .ODSEL0_FRAC(3'd0),
        .ODSEL1(7'd0), .ODSEL2(7'd0), .ODSEL3(7'd0), .ODSEL4(7'd0), .ODSEL5(7'd0), .ODSEL6(7'd0),
        .DT0(4'd0), .DT1(4'd0), .DT2(4'd0), .DT3(4'd0), .ICPSEL(icpsel), .LPFRES(lpfres), .LPFCAP(2'b00),
        .PSSEL(3'd0), .PSDIR(1'b0), .PSPULSE(1'b0),
        .ENCLK0(1'b1), .ENCLK1(1'b1), .ENCLK2(1'b1), .ENCLK3(1'b1), .ENCLK4(1'b1), .ENCLK5(1'b1), .ENCLK6(1'b1),
        .SSCPOL(1'b0), .SSCON(1'b0), .SSCMDSEL(7'd0), .SSCMDSEL_FRAC(3'd0));
endmodule
