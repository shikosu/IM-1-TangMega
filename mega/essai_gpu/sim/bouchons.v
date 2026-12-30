// SIMULATION SEULEMENT : modeles simples des primitives Gowin et de l'IP DDR3, pour essai_top. Frequences calculees d'apres les vrais parametres des PLL.
`timescale 1ns/1ps
module PLL #(parameter FCLKIN="50", parameter integer IDIV_SEL=1, FBDIV_SEL=1, MDIV_SEL=16, MDIV_FRAC_SEL=0, ODIV0_SEL=8, ODIV0_FRAC_SEL=0, ODIV2_SEL=8,
    parameter CLKOUT0_EN="FALSE", CLKOUT1_EN="FALSE", CLKOUT2_EN="FALSE", CLKOUT3_EN="FALSE", CLKFB_SEL="", DYN_ICP_SEL="", DYN_LPF_SEL="", parameter [1:0] LPF_CAP=0)
  (input CLKIN, CLKFB, RESET, PLLPWD, RESET_I, RESET_O, output reg CLKOUT0, CLKOUT1, CLKOUT2, CLKOUT3, CLKOUT4, CLKOUT5, CLKOUT6, CLKFBOUT, output reg LOCK,
   input [5:0] FBDSEL, IDSEL, input [6:0] MDSEL, input [2:0] MDSEL_FRAC, input [6:0] ODSEL0, input [2:0] ODSEL0_FRAC, input [6:0] ODSEL1, ODSEL2, ODSEL3, ODSEL4, ODSEL5, ODSEL6,
   input [3:0] DT0, DT1, DT2, DT3, input [5:0] ICPSEL, input [2:0] LPFRES, input [1:0] LPFCAP, input [2:0] PSSEL, input PSDIR, PSPULSE,
   input ENCLK0, ENCLK1, ENCLK2, ENCLK3, ENCLK4, ENCLK5, ENCLK6, SSCPOL, SSCON, input [6:0] SSCMDSEL, input [2:0] SSCMDSEL_FRAC);
  real vco, d0, d2; initial begin vco = 50.0 / IDIV_SEL * FBDIV_SEL * (MDIV_SEL + MDIV_FRAC_SEL / 8.0); d0 = 500.0 * (ODIV0_SEL + ODIV0_FRAC_SEL / 8.0) / vco; d2 = 500.0 * ODIV2_SEL / vco;
    if (vco < 650 || vco > 1300) $display("ERREUR PLL : VCO %f", vco); CLKOUT0 = 0; CLKOUT2 = 0; LOCK = 0; $display("PLL %m : VCO %.3f MHz, sortie %.4f MHz", vco, CLKOUT0_EN == "TRUE" ? 500.0 / d0 : 500.0 / d2); end
  always #(d0) if (CLKOUT0_EN == "TRUE") CLKOUT0 = ~CLKOUT0;
  always #(d2) if (CLKOUT2_EN == "TRUE") CLKOUT2 = ~CLKOUT2;
  always @(posedge CLKIN or posedge RESET) if (RESET) LOCK <= 0; else LOCK <= 1;
endmodule
module PLL_INIT #(parameter integer CLK_PERIOD=20, MULTI_FAC=16) (input CLKIN, I_RST, PLLLOCK, output O_RST, output [5:0] ICPSEL, output [2:0] LPFRES, output O_LOCK);
  assign O_RST = I_RST; assign O_LOCK = PLLLOCK; assign ICPSEL = 0; assign LPFRES = 0; endmodule
module CLKDIV #(parameter DIV_MODE="2", GSREN="false") (input RESETN, HCLKIN, CALIB, output reg CLKOUT);
  integer n = 0; initial CLKOUT = 0; always @(HCLKIN) begin /* tourne aussi pendant le reset : Icarus ne remet a zero les bascules asynchrones que sur un front */ n = n + 1; if (n == 5) begin n = 0; CLKOUT = ~CLKOUT; end end endmodule
module OSER10 (output Q, input D0, D1, D2, D3, D4, D5, D6, D7, D8, D9, PCLK, FCLK, RESET); assign Q = D0; endmodule
module ELVDS_OBUF (input I, output O, OB); assign O = I; assign OB = ~I; endmodule
module DDR3_Memory_Interface_Top (input memory_clk, output pll_stop, input clk, rst_n, pll_lock, output cmd_ready, input [2:0] cmd, input cmd_en, input [28:0] addr,
  output wr_data_rdy, input [255:0] wr_data, input wr_data_en, wr_data_end, input [31:0] wr_data_mask, output reg [255:0] rd_data, output reg rd_data_valid, output rd_data_end,
  input sr_req, ref_req, output sr_ack, ref_ack, input burst, output reg init_calib_complete, output reg clk_out, output reg ddr_rst,
  output [14:0] O_ddr_addr, output [2:0] O_ddr_ba, output O_ddr_cs_n, O_ddr_ras_n, O_ddr_cas_n, O_ddr_we_n, O_ddr_clk, O_ddr_clk_n, O_ddr_cke, O_ddr_odt, O_ddr_reset_n,
  output [3:0] O_ddr_dqm, inout [31:0] IO_ddr_dq, inout [3:0] IO_ddr_dqs, IO_ddr_dqs_n);
  assign pll_stop = 1'b1; integer dv = 0; initial clk_out = 0; always @(memory_clk) begin dv = dv + 1; if (dv == 4) begin dv = 0; clk_out = ~clk_out; end end
  integer cyc = 0, libre = 0, rf = 0, x, c, der = 0, ini = 0, j; reg r1 = 0, r2 = 0; reg [7:0] ouv = 0; reg [14:0] lo [0:7]; reg [7:0] fw = 0, fr = 0; reg [255:0] fd [0:255]; integer ft [0:255];
  reg [255:0] mem [0:524287]; wire [18:0] p = {addr[18:10], addr[27:25], addr[9:3]};
  integer panne = 0; initial if (!$value$plusargs("panne=%d", panne)) panne = 0;                     // +panne=N : la N-ieme ecriture est perdue
  integer pcpu = 0, nec = 0; initial if (!$value$plusargs("panne_cpu=%d", pcpu)) pcpu = 0;            // +panne_cpu=N : la N-ieme ecriture du CPU (moitie basse) est perdue
  integer perdu = 0; initial if (!$value$plusargs("perdu=%d", perdu)) perdu = 0;                     // +perdu=N : toutes les ecritures du GPU dans le paquet N sont perdues
  initial for (j = 0; j < 524288; j = j + 1) mem[j] = {8{32'hDEADBEEF}};                            // pas de X : une comparaison avec X ne compterait pas
  integer ne = 0, vio = 0;
  assign cmd_ready = init_calib_complete & r1 & (libre - cyc < 8); assign wr_data_rdy = r2;
  always @(posedge clk_out) begin
    ddr_rst <= ~(rst_n & pll_lock); if (!(rst_n & pll_lock)) begin ini = 0; init_calib_complete <= 0; end else if (ini < 500) ini = ini + 1; else init_calib_complete <= 1;
    cyc = cyc + 1; rd_data_valid <= 0; r1 <= ($urandom % 100) >= 5; r2 <= ($urandom % 100) >= 5; rf = rf + 1; if (rf >= 780) begin rf = 0; if (libre < cyc) libre = cyc; libre = libre + 28; ouv = 0; end
    if (cmd_en & ~cmd_ready || wr_data_en !== (cmd_en & cmd == 0) || (wr_data_en & ~wr_data_rdy) || (cmd_en & (^addr === 1'bx || addr[28] || |addr[2:0] || |addr[24:19]))) begin vio = vio + 1; if (vio < 5) $display("ERREUR protocole de l'IP a %0t", $time); end
    if (cmd_en) begin c = (libre > cyc) ? libre : cyc; x = (ouv[addr[27:25]] && lo[addr[27:25]] == addr[24:10]) ? 1 : (cmd == 0) ? 10 : 7; ouv[addr[27:25]] = 1; lo[addr[27:25]] = addr[24:10]; libre = c + x;
      if (cmd == 0) begin ne = ne + 1; if (!p[18]) nec = nec + 1; if (ne != panne && !(!p[18] && nec == pcpu) && !(perdu != 0 && p == {1'b1, perdu[17:0]})) for (j = 0; j < 32; j = j + 1) if (!wr_data_mask[j]) mem[p][8*j +: 8] = wr_data[8*j +: 8]; end
      else begin fd[fw] = mem[p]; x = libre + 26; if (x <= der) x = der + 1; der = x; ft[fw] = x; fw = fw + 1; end end
    if (fr != fw && ft[fr] <= cyc) begin rd_data_valid <= 1; rd_data <= fd[fr]; fr = fr + 1; end
  end
endmodule
