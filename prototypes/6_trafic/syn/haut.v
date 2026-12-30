// Enveloppe de synthese : im1gfx_memc + im1gfx_ecrd seuls, entrees et sorties larges derriere des registres a decalage (un seul bit dehors).
module haut (input clk, input rst_n, input si, output reg so);
    localparam NI = 1 + 4 + 4 + 84 + 36 + 128 + 8 + 1 + 16 + 2 + 1 + 2 + 88 + 24 + 1 + 1 + 21 + 32 + 1 + 1 + 256;
    reg [NI-1:0] e, e1; always @(posedge clk) begin e <= {e[NI-2:0], si}; e1 <= e; end
    wire [3:0] ca, cw, cv; wire [31:0] rd, rd0; wire ini, mv, mw, mr, rr, rep, ov, ow; wire [17:0] ma, oa; wire [255:0] md, od; wire [15:0] mm, om; wire evd;
    wire mp; wire [3:0] rq, we; wire [83:0] ad; wire [35:0] ln; wire [127:0] wd; wire [7:0] wm; wire fv; wire [15:0] fc; wire [1:0] fm; wire hv; wire [1:0] he; wire [21:0] h0, h1, s0, s1; wire [11:0] hw, hr; wire hp, dv; wire [20:0] da; wire [31:0] dd; wire rv, orr; wire [255:0] rdd;
    assign {mp, rq, we, ad, ln, wd, wm, fv, fc, fm, hv, he, h0, h1, s0, s1, hw, hr, hp, dv, da, dd, rv, orr, rdd} = e1;
    im1gfx_memc u_m (.clk(clk), .rst_n(rst_n), .mem_pret(mp), .init_done(ini), .c_req(rq), .c_we(we), .c_addr(ad), .c_len(ln), .c_ack(ca), .c_wreq(cw), .c_wdata(wd), .c_wmask(wm), .c_rvalid(cv), .c_rdata(rd), .c_rdata0(rd0),
        .f_v(fv), .f_c(fc), .f_m(fm), .h_v(hv), .h_e(he), .h_a0(h0), .h_a1(h1), .h_s0(s0), .h_s1(s1), .h_w(hw), .h_r(hr), .h_pas(hp), .d2_v(dv), .d2_a(da), .d2_d(dd),
        .m_v(mv), .m_we(mw), .m_a(ma), .m_d(md), .m_m(mm), .m_r(mr), .r_v(rv), .r_d(rdd), .r_r(rr), .repos(rep));
    im1gfx_ecrd u_e (.clk(clk), .rst_n(rst_n), .i_v(mv), .i_we(mw), .i_a(ma), .i_d(md), .i_m(mm), .i_r(mr), .o_v(ov), .o_we(ow), .o_a(oa), .o_d(od), .o_m(om), .o_r(orr), .vide(evd));
    localparam NO = 12 + 64 + 1 + 1 + 1 + 2 + 18 + 256 + 16 + 1;
    reg [NO-1:0] s; reg [6:0] k; always @(posedge clk) begin k <= k + 1; s <= (k == 0) ? {ca, cw, cv, rd, rd0, ini, rr, rep, ov, ow, oa, od, om, evd} ^ s : {s[NO-2:0], s[NO-1]}; so <= s[NO-1]; end
endmodule
