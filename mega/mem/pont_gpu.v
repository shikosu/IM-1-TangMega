// =============================================================================
//  im1m_pont_gpu (portage Tang Mega 138K) : passage entre la mémoire du GPU (im1gfx_memc + im1gfx_ecrd, clk_core 74,25 MHz) et l'arbitre im1m_arb
//  (horloge utilisateur de l'IP DDR3, 100 MHz).
//    aller  : 16 commandes {écriture, adresse de paquet, 256 bits, 16 masques de demi-mot}
//    retour : 64 paquets lus, dans l'ordre. L'IP n'attend pas : la place doit exister d'avance. Le cache n'a jamais plus de 62 lectures en vol
//             (memc_gfx.v : vfn < 60, plus 2 opérations déjà parties), donc 64 places suffisent.
//  m_r sort d'une bascule : il s'arrête 3 places avant le plein (la commande de ce cycle, celle du cycle d'avant, et une de marge).
//  Le même reset doit atteindre les deux côtés (il est synchronisé dans chaque horloge par l'appelant).
// =============================================================================
`timescale 1ns/1ps
module im1m_pont_gpu (
    input  wire         clk, rst_n,                // clk_core
    input  wire         m_v, m_we,
    input  wire [17:0]  m_a,
    input  wire [255:0] m_d,
    input  wire [15:0]  m_m,                       // 1 = demi-mot non écrit
    output reg          m_r,
    output wire         r_v,
    output wire [255:0] r_d,
    input  wire         r_r,
    input  wire         uclk, urst_n,              // horloge de l'IP
    output wire         q_v, q_we,
    output wire [17:0]  q_a,
    output wire [255:0] q_d,
    output wire [31:0]  q_m,                       // 1 = octet non écrit
    input  wire         q_re,
    input  wire         p_rv,
    input  wire [255:0] p_rd
);
    wire [4:0]  niv; wire vq, vr; wire [15:0] qm; wire [6:0] nr;
    wire        we = m_v & m_r;
    always @(posedge clk or negedge rst_n) if (!rst_n) m_r <= 1'b0; else m_r <= (niv <= 5'd12);
    im1m_afifo #(.W(291), .L(4)) f_aller  (.wclk(clk),  .wrst_n(rst_n),  .we(we),   .d({m_we, m_a, m_d, m_m}), .niv(niv),
                                           .rclk(uclk), .rrst_n(urst_n), .re(q_re), .q({q_we, q_a, q_d, qm}), .vide(vq));
    im1m_afifo #(.W(256), .L(6)) f_retour (.wclk(uclk), .wrst_n(urst_n), .we(p_rv), .d(p_rd), .niv(nr),
                                           .rclk(clk),  .rrst_n(rst_n),  .re(r_r),  .q(r_d), .vide(vr));
    assign q_v = ~vq; assign r_v = ~vr;
    genvar g; generate for (g = 0; g < 16; g = g + 1) begin : octets assign q_m[2*g +: 2] = {2{qm[g]}}; end endgenerate
`ifdef IM1_SIM
    always @(posedge clk)  if (rst_n  & we   & niv == 5'd16) $display("ERREUR pont_gpu : file aller pleine (%0t)", $time);
    always @(posedge uclk) if (urst_n & p_rv & nr  == 7'd64) $display("ERREUR pont_gpu : file retour pleine (%0t)", $time);
`endif
endmodule
