// SIMULATION : controleur d'origine (renomme im1r_sdram_o par cpu.sh -o), avec la meme mesure que sdram_ddr.v
`timescale 1ns/1ps
module im1r_sdram #(parameter integer LIGNE = 0, CLK_HZ = 25_200_000, CAS_LAT = 2, SDCLK_INV = 1) (
    input wire clk, rst_n, req, req_we, input wire [21:0] req_addr, input wire [15:0] req_wdata, output busy, output [15:0] rdata, output init_done, input wire [1:0] rd_extra,
    input wire req_ln, output ln_we, output [1:0] ln_n, output [31:0] ln_data, output ln_fin,
    output sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, output [10:0] sd_addr, output [1:0] sd_ba, output [3:0] sd_dqm, input wire [31:0] sd_dq_i, output [31:0] sd_dq_o, output sd_dq_oe);
    im1r_sdram_o #(.LIGNE(LIGNE), .CLK_HZ(CLK_HZ), .CAS_LAT(CAS_LAT), .SDCLK_INV(SDCLK_INV)) o (.*);
    integer nl = 0, sl = 0, xl = 0, ne = 0, se = 0, nr = 0, sr = 0, tm = 0, cp = 0, cp0 = 0; reg [1:0] ty = 0; reg bq = 0;
    always @(posedge clk) begin cp = cp + 1; bq <= busy; if (req) begin if (cp0 == 0) cp0 = cp; tm = 0; ty = req_we ? 2 : req_ln ? 0 : 1; end else if (busy) tm = tm + 1;
        if (bq && !busy) case (ty) 0: begin nl = nl + 1; sl = sl + tm; if (tm > xl) xl = tm; end 2: begin ne = ne + 1; se = se + tm; end default: begin nr = nr + 1; sr = sr + tm; end endcase end
    final $display("BILAN CPU : %0d cycles depuis la 1re demande ; %0d lignes, %0.1f cycles (max %0d) ; %0d ecritures %0.1f ; %0d lectures simples %0.1f", cp - cp0, nl, nl ? 1.0*sl/nl : 0.0, xl, ne, ne ? 1.0*se/ne : 0.0, nr, nr ? 1.0*sr/nr : 0.0);
endmodule
