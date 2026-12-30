// Remplace im1r_sdram (même interface) par : attente au hasard + im1r_sdram d'origine + réponse retardée, avec des trous.
// ORDRE 0 : groupe voulu d'abord (comme l'original) ; 1 : groupes 0,1,2,3 ; 2 : groupe voulu en DERNIER (avec ln_fin)
// TROU : cycles vides au plus entre deux groupes ; LMAX : attente au plus avant et après l'accès
`timescale 1ns/1ps
`ifndef LMAX
 `define LMAX 60
`endif
`ifndef TROU
 `define TROU 5
`endif
`ifndef ORDRE
 `define ORDRE 0
`endif
module im1r_sdram #(
    parameter integer LIGNE = 0, CLK_HZ = 25_200_000, CAS_LAT = 2, SDCLK_INV = 1
) (
    input wire clk, rst_n, req, req_we, input wire [21:0] req_addr, input wire [15:0] req_wdata,
    output reg busy, output reg [15:0] rdata, output wire init_done, input wire [1:0] rd_extra,
    input wire req_ln, output reg ln_we, output reg [1:0] ln_n, output reg [31:0] ln_data, output reg ln_fin,
    output wire sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, output wire [10:0] sd_addr, output wire [1:0] sd_ba,
    output wire [3:0] sd_dqm, input wire [31:0] sd_dq_i, output wire [31:0] sd_dq_o, output wire sd_dq_oe);
    reg o_req, o_we, o_ln; reg [21:0] o_a; reg [15:0] o_d;
    wire o_busy, o_lnwe, o_fin; wire [15:0] o_q; wire [1:0] o_n; wire [31:0] o_ld;
    im1r_sdram_o #(.LIGNE(LIGNE), .CLK_HZ(CLK_HZ)) u (.clk(clk), .rst_n(rst_n), .req(o_req), .req_we(o_we), .req_addr(o_a), .req_wdata(o_d),
        .busy(o_busy), .rdata(o_q), .init_done(init_done), .rd_extra(rd_extra), .req_ln(o_ln), .ln_we(o_lnwe), .ln_n(o_n), .ln_data(o_ld), .ln_fin(o_fin),
        .sd_cke(sd_cke), .sd_cs_n(sd_cs_n), .sd_ras_n(sd_ras_n), .sd_cas_n(sd_cas_n), .sd_we_n(sd_we_n), .sd_addr(sd_addr), .sd_ba(sd_ba),
        .sd_dqm(sd_dqm), .sd_dq_i(sd_dq_i), .sd_dq_o(sd_dq_o), .sd_dq_oe(sd_dq_oe));
    reg [31:0] b [0:3]; reg [2:0] st; integer w, k; integer seed = 1;
    integer g3 = 0, nacc = 0, attmax = 0, dur = 0;
    function integer alea; input integer m; alea = (m == 0) ? 0 : ($random(seed) & 32'h7FFFFFFF) % (m + 1); endfunction
    wire [1:0] g = (`ORDRE == 0) ? o_a[2:1] + k[1:0] : (`ORDRE == 1) ? k[1:0] : o_a[2:1] + 2'd1 + k[1:0];
    always @(posedge clk) if (o_lnwe) b[o_n] <= o_ld;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin busy <= 0; rdata <= 0; ln_we <= 0; ln_n <= 0; ln_data <= 0; ln_fin <= 0; o_req <= 0; o_we <= 0; o_ln <= 0; o_a <= 0; o_d <= 0; st <= 0; w <= 0; k <= 0; end
        else begin
            ln_we <= 0; ln_fin <= 0; o_req <= 0;
            ln_data <= 32'hDEAD_BEEF;                      // donnée fausse hors de ln_we
            if (busy) dur <= dur + 1;
            case (st)
            0: if (req && !busy) begin busy <= 1; dur <= 0; nacc <= nacc + 1; o_a <= req_addr; o_d <= req_wdata; o_we <= req_we; o_ln <= req_ln & ~req_we; w <= alea(`LMAX); st <= 1; end
            1: if (w != 0) w <= w - 1; else if (!o_busy) begin o_req <= 1; st <= 2; end
            2: st <= 3;
            3: if (!o_busy) begin w <= alea(`LMAX / 2); st <= 4; k <= 0; end
            4: if (w != 0) w <= w - 1;
               else if (o_ln) begin
                   ln_we <= 1; ln_n <= g; ln_data <= b[g]; k <= k + 1; w <= alea(`TROU);
`ifdef FINTARD
                   if (k == 3) begin st <= 5; end
`else
                   if (k == 3) begin ln_fin <= 1; busy <= 0; st <= 0; end
`endif
               end else begin rdata <= o_q; busy <= 0; st <= 0; end
            5: begin ln_fin <= 1; busy <= 0; st <= 0; end     // FINTARD : fin un cycle après le dernier groupe, sans donnée
            endcase
            if (st == 0 && req && !busy && req_ln && !req_we && req_addr[2:1] == 3) g3 <= g3 + 1;
            if (busy && dur > attmax) attmax <= dur;
        end
    always @(g3) if (g3 == 1 || g3 == 20) $display("  (lignes demandees par le groupe 3 : %0d)", g3);
    initial #1 $display("  (sdram_var : LMAX=%0d TROU=%0d ORDRE=%0d)", `LMAX, `TROU, `ORDRE);
endmodule
