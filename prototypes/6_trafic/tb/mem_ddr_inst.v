    wire dp, mv, mw, mr, rv_, rr_, dv, rp_; wire [17:0] ma; wire [255:0] md, rd_; wire [15:0] mm; wire [31:0] r13, r0;
    integer hints = 1; initial if (!$value$plusargs("hints=%d", hints)) hints = 1;
    assign sd_rd = {r13, r13, r13, r0};
`ifndef LSV
 `define LSV 8
`endif
    im1gfx_memc #(.LS(`LSV)) u_mem (.clk(clk), .rst_n(rst_loc_n), .mem_pret(dp), .init_done(sd_init), .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_len(c_len), .c_ack(sd_ack), .c_wreq(sd_wreq),
        .c_wdata(c_wdata), .c_wmask(c_wmask), .c_rvalid(sd_rv), .c_rdata(r13), .c_rdata0(r0),
`ifdef INDICES
        .f_v(~tri_busy & m_fill), .f_c(m_fc), .f_m(m_fm), .h_v((hints != 0) & (t_hg | m_hg)), .h_e(t_hg ? t_he : m_he), .h_a0(t_hg ? t_h0 : m_h0), .h_a1(t_hg ? t_h1 : m_h1), .h_s0(t_hg ? {6'd0, o_tw} : m_s0), .h_s1(t_hg ? {6'd0, o_tw} : m_s1), .h_w(t_hg ? t_hw : m_hw), .h_r(t_hg ? t_hr : m_hr), .h_pas(t_hp | m_hp),
        .d2_v(tri_busy & t_dz), .d2_a(t_a2), .d2_d(t_d2),
`else
        .f_v(1'b0), .f_c(16'd0), .f_m(2'd0), .h_v(1'b0), .h_e(2'd0), .h_a0(22'd0), .h_a1(22'd0), .h_s0(22'd0), .h_s1(22'd0), .h_w(12'd0), .h_r(12'd0), .h_pas(1'b0), .d2_v(1'b0), .d2_a(21'd0), .d2_d(32'd0),
`endif
        .m_v(mv), .m_we(mw), .m_a(ma), .m_d(md), .m_m(mm), .m_r(mr), .r_v(rv_), .r_d(rd_), .r_r(rr_), .repos(rp_));
    wire ev, ew, er, evd; wire [17:0] ea; wire [255:0] ed; wire [15:0] em;
`ifdef SANSECRD
    assign ev = mv, ew = mw, ea = ma, ed = md, em = mm, mr = er, evd = 1;
`else
    im1gfx_ecrd u_ecrd (.clk(clk), .rst_n(rst_loc_n), .i_v(mv), .i_we(mw), .i_a(ma), .i_d(md), .i_m(mm), .i_r(mr), .o_v(ev), .o_we(ew), .o_a(ea), .o_d(ed), .o_m(em), .o_r(er), .vide(evd));
`endif
    ddr_modele u_ddr (.clk(clk), .rst_n(rst_loc_n), .pret(dp), .m_v(ev), .m_we(ew), .m_a(ea), .m_d(ed), .m_m(em), .m_r(er), .r_v(rv_), .r_d(rd_), .r_r(rr_), .vide(dv));
    `define MEMOIRE u_ddr.mem
    // fin de mesure : recopier les lignes modifiees du cache dans la memoire (par la hierarchie : ne compte pas, sert seulement a comparer les images)
    reg vok = 0; assign vide_ok = vok; integer vs, vj; reg [40:0] ve;
    always @(posedge clk) if (vide & ~vok & rp_ & dv & evd) begin
        u_mem.bilan; $display("DDR lus %0d ecrits %0d lignes ouvertes %0d", u_ddr.n_lu, u_ddr.n_ec, u_ddr.n_miss);
        for (vs = 0; vs < 2 * u_mem.NS; vs = vs + 1) begin
            ve = vs[0] ? u_mem.t1[vs >> 1] : u_mem.t0[vs >> 1];
            if (ve[u_mem.TW + 18]) for (vj = 0; vj < 16; vj = vj + 1) if (ve[u_mem.TW + vj]) begin
                if (vj & 1) u_ddr.mem[{ve[17-`LSV:0], vs[`LSV:1], 3'd0} + (vj >> 1)][31:16] = u_mem.dm[vs][16*vj +: 16];
                else        u_ddr.mem[{ve[17-`LSV:0], vs[`LSV:1], 3'd0} + (vj >> 1)][15:0]  = u_mem.dm[vs][16*vj +: 16]; end
        end
        vok <= 1;
    end
