// =============================================================================
//  im1gfx_memd (version de portage, Tang Mega 138K) : memoire de la carte graphique devant la DDR3 = cache (im1gfx_memc) + file d'ecriture (im1gfx_ecrd).
//  Cablage seulement. Ports de clients : ceux d'im1gfx_memc. Port mem_* : vers im1m_pont_gpu. Utilise par gfx_ref.v avec la macro IM1_DDR.
// =============================================================================
`timescale 1ns/1ps
module im1gfx_memd (
    input  wire         clk, rst_n,
    output wire         init_done,
    input  wire         mem_pret,
    output wire         mem_v, mem_we,
    output wire [17:0]  mem_a,
    output wire [255:0] mem_d,
    output wire [15:0]  mem_m,
    input  wire         mem_r, mem_rv,
    input  wire [255:0] mem_rd,
    output wire         mem_rr,
    input  wire [3:0]   c_req, c_we,
    input  wire [83:0]  c_addr,
    input  wire [35:0]  c_len,
    output wire [3:0]   c_ack, c_wreq,
    input  wire [127:0] c_wdata,
    input  wire [7:0]   c_wmask,
    output wire [3:0]   c_rvalid,
    output wire [31:0]  c_rdata, c_rdata0,
    input  wire         f_v,
    input  wire [15:0]  f_c,
    input  wire [1:0]   f_m,
    input  wire         d2_v,
    input  wire [20:0]  d2_a,
    input  wire [31:0]  d2_d,
    input  wire         h_v,
    input  wire [1:0]   h_e,
    input  wire [21:0]  h_a0, h_a1, h_s0, h_s1,
    input  wire [11:0]  h_w, h_r,
    input  wire         h_pas
);
    wire mv, mw, mr, rep, evd; wire [17:0] ma; wire [255:0] md; wire [15:0] mm;
    im1gfx_memc u_mem (.clk(clk), .rst_n(rst_n), .mem_pret(mem_pret), .init_done(init_done), .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_len(c_len),
        .c_ack(c_ack), .c_wreq(c_wreq), .c_wdata(c_wdata), .c_wmask(c_wmask), .c_rvalid(c_rvalid), .c_rdata(c_rdata), .c_rdata0(c_rdata0),
        .f_v(f_v), .f_c(f_c), .f_m(f_m), .h_v(h_v), .h_e(h_e), .h_a0(h_a0), .h_a1(h_a1), .h_s0(h_s0), .h_s1(h_s1), .h_w(h_w), .h_r(h_r), .h_pas(h_pas),
        .d2_v(d2_v), .d2_a(d2_a), .d2_d(d2_d), .m_v(mv), .m_we(mw), .m_a(ma), .m_d(md), .m_m(mm), .m_r(mr), .r_v(mem_rv), .r_d(mem_rd), .r_r(mem_rr), .repos(rep));
    im1gfx_ecrd u_ecrd (.clk(clk), .rst_n(rst_n), .i_v(mv), .i_we(mw), .i_a(ma), .i_d(md), .i_m(mm), .i_r(mr),
        .o_v(mem_v), .o_we(mem_we), .o_a(mem_a), .o_d(mem_d), .o_m(mem_m), .o_r(mem_r), .vide(evd));
endmodule
