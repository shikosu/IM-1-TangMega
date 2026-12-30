// =============================================================================
//  essai_pll : une PLL de la GW5AST-138, sortie CLKOUT0, avec PLL_INIT de Gowin (lu dans l'IDE). Repris de prototypes/2_primitives/pll_mega.v.
//  Fvco = 50 MHz / IDIV x (MDIV + MFRAC/8) ; Fout = Fvco / (OD0 + OD0F/8). Bornes de l'outil : PFD 19 a 81,25 MHz, VCO 650 a 1300 MHz.
// =============================================================================
module essai_pll #(parameter integer IDIV = 1, MDIV = 24, MFRAC = 0, OD0 = 8, OD0F = 0) (input wire clkin, input wire reset, output wire clk0, output wire lock);
    wire [5:0] icpsel; wire [2:0] lpfres; wire pll_rst, brut;
    PLL_INIT #(.CLK_PERIOD(20), .MULTI_FAC(MDIV)) u_init (.CLKIN(clkin), .I_RST(reset), .PLLLOCK(brut), .O_RST(pll_rst), .ICPSEL(icpsel), .LPFRES(lpfres), .O_LOCK(lock));
    PLL #(
        .FCLKIN("50"), .IDIV_SEL(IDIV), .FBDIV_SEL(1), .MDIV_SEL(MDIV), .MDIV_FRAC_SEL(MFRAC), .ODIV0_SEL(OD0), .ODIV0_FRAC_SEL(OD0F),
        .CLKOUT0_EN("TRUE"), .CLKOUT1_EN("FALSE"), .CLKOUT2_EN("FALSE"), .CLKOUT3_EN("FALSE"),
        .CLKFB_SEL("INTERNAL"), .DYN_ICP_SEL("TRUE"), .DYN_LPF_SEL("TRUE"), .LPF_CAP(2'b00)
    ) u_pll (
        .CLKIN(clkin), .CLKFB(1'b0), .RESET(pll_rst), .PLLPWD(1'b0), .RESET_I(1'b0), .RESET_O(1'b0),
        .CLKOUT0(clk0), .CLKOUT1(), .CLKOUT2(), .CLKOUT3(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6(), .CLKFBOUT(), .LOCK(brut),
        .FBDSEL(6'd0), .IDSEL(6'd0), .MDSEL(7'd0), .MDSEL_FRAC(3'd0), .ODSEL0(7'd0), .ODSEL0_FRAC(3'd0),
        .ODSEL1(7'd0), .ODSEL2(7'd0), .ODSEL3(7'd0), .ODSEL4(7'd0), .ODSEL5(7'd0), .ODSEL6(7'd0),
        .DT0(4'd0), .DT1(4'd0), .DT2(4'd0), .DT3(4'd0), .ICPSEL(icpsel), .LPFRES(lpfres), .LPFCAP(2'b00),
        .PSSEL(3'd0), .PSDIR(1'b0), .PSPULSE(1'b0),
        .ENCLK0(1'b1), .ENCLK1(1'b1), .ENCLK2(1'b1), .ENCLK3(1'b1), .ENCLK4(1'b1), .ENCLK5(1'b1), .ENCLK6(1'b1),
        .SSCPOL(1'b0), .SSCON(1'b0), .SSCMDSEL(7'd0), .SSCMDSEL_FRAC(3'd0));
endmodule
