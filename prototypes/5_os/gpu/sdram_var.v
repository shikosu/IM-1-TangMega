// Mandataire : mêmes ports qu'im1gfx_sdram, une demande à la fois, attente au hasard (0..LMAX) avant l'accès et avant la réponse,
// trous au hasard (0..TROU) entre les mots lus et entre les demandes de mots écrits. L'ordre des accès est gardé.
`timescale 1ns/1ps
`ifndef LMAX
 `define LMAX 30
`endif
`ifndef TROU
 `define TROU 2
`endif
module im1gfx_sdram #(parameter integer CLK_HZ = 74_250_000) (
    input wire clk, rst_n, input wire [2:0] cal, output wire init_done,
    input wire [3:0] c_req, c_we, input wire [83:0] c_addr, input wire [35:0] c_len, output reg [3:0] c_ack, c_wreq,
    input wire [127:0] c_wdata, input wire [7:0] c_wmask, output reg [3:0] c_rvalid, output reg [31:0] c_rdata,
    output wire sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, output wire [10:0] sd_addr, output wire [1:0] sd_ba, output wire [3:0] sd_dqm,
    input wire [31:0] sd_dq_i, output wire [31:0] sd_dq_o, output wire sd_dq_oe);
    reg o_req, o_we; reg [20:0] o_a; reg [8:0] o_n; reg [31:0] o_d; reg [1:0] o_m;
    wire [3:0] o_ack, o_wreq, o_rv; wire [31:0] o_q;
    im1gfx_sdram_o #(.CLK_HZ(CLK_HZ)) u (.clk(clk), .rst_n(rst_n), .cal(cal), .init_done(init_done), .c_req({3'd0, o_req}), .c_we({3'd0, o_we}),
        .c_addr({63'd0, o_a}), .c_len({27'd0, o_n}), .c_ack(o_ack), .c_wreq(o_wreq), .c_wdata({96'd0, o_d}), .c_wmask({6'd0, o_m}), .c_rvalid(o_rv), .c_rdata(o_q),
        .sd_cke(sd_cke), .sd_cs_n(sd_cs_n), .sd_ras_n(sd_ras_n), .sd_cas_n(sd_cas_n), .sd_we_n(sd_we_n), .sd_addr(sd_addr), .sd_ba(sd_ba), .sd_dqm(sd_dqm),
        .sd_dq_i(sd_dq_i), .sd_dq_o(sd_dq_o), .sd_dq_oe(sd_dq_oe));
    reg [31:0] b [0:255]; reg [1:0] m [0:255];
    reg [2:0] st; reg [1:0] p; integer w, k, i, wi, seed = 7; reg wd;
    function integer alea; input integer q; alea = (q == 0) ? 0 : ($random(seed) & 32'h7FFFFFFF) % (q + 1); endfunction
    wire [1:0] pr = c_req[0] ? 2'd0 : c_req[1] ? 2'd1 : c_req[2] ? 2'd2 : 2'd3;
    wire [3:0] un = 4'd1 << p;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin st <= 0; c_ack <= 0; c_wreq <= 0; c_rvalid <= 0; c_rdata <= 0; o_req <= 0; o_we <= 0; o_a <= 0; o_n <= 1; o_d <= 0; o_m <= 3; w <= 0; k <= 0; i <= 0; wi <= 0; wd <= 0; p <= 0; end
        else begin
            c_ack <= 0; c_wreq <= 0; c_rvalid <= 0; c_rdata <= 32'hBAD0_BAD0;
            wd <= |c_wreq;
            if (wd) begin b[wi] <= c_wdata[32*p +: 32]; m[wi] <= c_wmask[2*p +: 2]; wi <= wi + 1; end
            if (o_wreq[0]) begin o_d <= b[i]; o_m <= m[i]; i <= i + 1; end
            if (o_ack[0]) o_req <= 0;
            case (st)
            0: if (init_done && |c_req && c_ack == 0) begin p <= pr; w <= alea(`LMAX); st <= 1; end
            1: if (w != 0) w <= w - 1;
               else begin c_ack <= un; o_we <= c_we[p]; o_a <= c_addr[21*p +: 21]; o_n <= c_len[9*p +: 9]; k <= 0; i <= 0; wi <= 0; w <= 0; st <= c_we[p] ? 2 : 3; if (!c_we[p]) o_req <= 1; end
            2: if (k == o_n) begin if (wi == o_n) begin o_req <= 1; st <= 5; end end          // les mots à écrire, avec des trous
               else if (w != 0) w <= w - 1; else begin c_wreq <= un; k <= k + 1; w <= alea(`TROU); end
            3: if (o_rv[0]) begin b[k] <= o_q; k <= k + 1; if (k + 1 == o_n) begin st <= 4; k <= 0; w <= alea(`LMAX); end end
            4: if (w != 0) w <= w - 1; else begin c_rvalid <= un; c_rdata <= b[k]; k <= k + 1; w <= alea(`TROU); if (k + 1 == o_n) st <= 0; end
            5: if (i == o_n) st <= 0;
            endcase
        end
    initial #1 $display("  (sdram_var GPU : LMAX=%0d TROU=%0d)", `LMAX, `TROU);
endmodule
