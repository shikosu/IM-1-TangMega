// =============================================================================
//  im1gfx_tmds_encoder, VERSION DE PORTAGE (Tang Mega 138K) de coeurs/gfx/tmds_gfx.v : meme fonction, meme latence d'un cycle, moins de portes a la suite
//  (chemin dbg_rgb -> q en retard dans deux syntheses du 30/12/2026).
//    - qm sans chaine : p[i] = d[0]^...^d[i] ; avec XOR qm[i] = p[i] ; avec XNOR les rangs impairs sont inverses ;
//    - les deux cas (XOR, XNOR) sont calcules en entier en meme temps ; « lequel », qui demande de compter les 1 de d, ne choisit qu'a la fin.
//  Egalite avec l'original verifiee sur les 256 octets x toutes les disparites atteignables : sim/tb_tmds.v.
// =============================================================================
`timescale 1ns/1ps
module im1gfx_tmds_encoder (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] d,          // composante couleur
    input  wire [1:0] c,          // {C1, C0} : {vsync, hsync} sur le canal bleu
    input  wire       de,         // 1 = pixel visible
    output reg  [9:0] q           // symbole de 10 bits
);
    wire [3:0] n1_d = d[0]+d[1]+d[2]+d[3]+d[4]+d[5]+d[6]+d[7];
    wire       xn   = (n1_d > 4'd4) || (n1_d == 4'd4 && d[0] == 1'b0);              // 1 : XNOR
    wire [7:0] p    = {^d[7:0], ^d[6:0], ^d[5:0], ^d[4:0], ^d[3:0], ^d[2:0], ^d[1:0], d[0]};
    wire [2:0] np   = p[0]+p[2]+p[4]+p[6], ni = p[1]+p[3]+p[5]+p[7];                // nombre de 1 aux rangs pairs, impairs
    reg  signed [4:0] cnt;                                                          // disparite accumulee
    // demi-ecart (N1 - 4) de chaque cas : XOR : np + ni - 4 ; XNOR : np + (4 - ni) - 4
    wire signed [4:0] h0 = $signed({2'b00, np}) + $signed({2'b00, ni}) - 5'sd4, h1 = $signed({2'b00, np}) - $signed({2'b00, ni});
    // {inverser, nouvelle disparite} ; x : 1 = XNOR (alors qm[8] = 0) ; h : demi-ecart
    function [5:0] suite(input x, input signed [4:0] h, input signed [4:0] k);
        reg signed [4:0] e; reg meme;
        begin
            e = h + h; meme = (k[4] == h[4]);                                       // meme signe (k et h non nuls)
            if (k == 5'sd0 || h == 5'sd0) suite = {x, x ? k - e : k + e};
            else if (meme)                suite = {1'b1, k + (x ? 5'sd0 : 5'sd2) - e};
            else                          suite = {1'b0, k - (x ? 5'sd2 : 5'sd0) + e};
        end
    endfunction
    wire [5:0] s0 = suite(1'b0, h0, cnt), s1 = suite(1'b1, h1, cnt);
    wire [9:0] q0 = {s0[5], 1'b1, p ^ {8{s0[5]}}}, q1 = {s1[5], 1'b0, p ^ 8'hAA ^ {8{s1[5]}}};
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin cnt <= 5'sd0; q <= 10'd0; end
        else if (!de) begin
            cnt <= 5'sd0;
            case (c)
                2'b00:   q <= 10'b1101010100;
                2'b01:   q <= 10'b0010101011;
                2'b10:   q <= 10'b0101010100;
                default: q <= 10'b1010101011;
            endcase
        end else begin cnt <= xn ? s1[4:0] : s0[4:0]; q <= xn ? q1 : q0; end
endmodule
