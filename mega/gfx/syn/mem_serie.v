// SYNTHESE D'ESSAI SEULEMENT : le module im1gfx_sdram de gfx_ref.v = cache + file d'ecriture, avec un bouchon a la place de l'arbitre et de l'IP DDR3.
// Le bouchon met un registre de chaque cote du port de 256 bits et le relie a une seule broche (registres a decalage) : rien n'est simplifie par
// l'outil, et les chemins mesures s'arretent la ou commenceront les FIFO de l'arbitre.
module im1gfx_sdram #(parameter integer CLK_HZ = 74_250_000) (
    input  wire clk, input wire rst_n, input wire [2:0] cal, output wire init_done,
    input  wire [3:0] c_req, c_we, input wire [83:0] c_addr, input wire [35:0] c_len, output wire [3:0] c_ack, c_wreq,
    input  wire [127:0] c_wdata, input wire [7:0] c_wmask, output wire [3:0] c_rvalid, output wire [31:0] c_rdata, c_rdata0,
    input  wire f_v, input wire [15:0] f_c, input wire [1:0] f_m, input wire d2_v, input wire [20:0] d2_a, input wire [31:0] d2_d,
    input  wire h_v, input wire [1:0] h_e, input wire [21:0] h_a0, h_a1, h_s0, h_s1, input wire [11:0] h_w, h_r, input wire h_pas,
    output wire sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, output wire [10:0] sd_addr, output wire [1:0] sd_ba,
    output wire [3:0] sd_dqm, input wire [31:0] sd_dq_i, output wire [31:0] sd_dq_o, output wire sd_dq_oe);
    assign {sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, sd_addr, sd_ba, sd_dqm, sd_dq_oe} = 23'd0;
    wire mv, mw, mr, rr, ov, ow, rep, evd; wire [17:0] ma, oa; wire [255:0] md, od; wire [15:0] mm, om;
    reg  [258:0] e, e1; always @(posedge clk) begin e <= {e[257:0], sd_dq_i[0]}; e1 <= e; end
    wire [255:0] rd = e1[255:0]; wire rv = e1[256], orr = e1[257], pret = e1[258];
    im1gfx_memc u_mem (.clk(clk), .rst_n(rst_n), .mem_pret(pret), .init_done(init_done), .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_len(c_len),
        .c_ack(c_ack), .c_wreq(c_wreq), .c_wdata(c_wdata), .c_wmask(c_wmask), .c_rvalid(c_rvalid), .c_rdata(c_rdata), .c_rdata0(c_rdata0),
        .f_v(f_v), .f_c(f_c), .f_m(f_m), .h_v(h_v), .h_e(h_e), .h_a0(h_a0), .h_a1(h_a1), .h_s0(h_s0), .h_s1(h_s1), .h_w(h_w), .h_r(h_r), .h_pas(h_pas),
        .d2_v(d2_v), .d2_a(d2_a), .d2_d(d2_d), .m_v(mv), .m_we(mw), .m_a(ma), .m_d(md), .m_m(mm), .m_r(mr), .r_v(rv), .r_d(rd), .r_r(rr), .repos(rep));
    im1gfx_ecrd u_ecrd (.clk(clk), .rst_n(rst_n), .i_v(mv), .i_we(mw), .i_a(ma), .i_d(md), .i_m(mm), .i_r(mr),
        .o_v(ov), .o_we(ow), .o_a(oa), .o_d(od), .o_m(om), .o_r(orr), .vide(evd));
    reg [294:0] s, s1; reg [8:0] k; reg so;
    always @(posedge clk or negedge rst_n) if (!rst_n) k <= 9'd0; else k <= (k == 9'd294) ? 9'd0 : k + 9'd1;
    always @(posedge clk) begin s1 <= {rep, evd, rr, ov, ow, oa, od, om}; s <= (k == 9'd0) ? s1 : {s[293:0], 1'b0}; so <= s[294]; end
    assign sd_dq_o = {31'd0, so};
endmodule
