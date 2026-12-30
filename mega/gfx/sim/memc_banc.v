// SIMULATION SEULEMENT : le module im1gfx_sdram des bancs officiels = im1gfx_memc + im1gfx_ecrd + modele DDR3. La memoire est celle de la puce du banc.
// Quand le moteur et la fenetre sont au repos, les lignes modifiees du cache sont recopiees dans la puce et le cache est vide, en temps nul :
// les bancs lisent et ecrivent directement la puce (peek, poke). La fin de chaque dessin est donc verifiee, et le cache repart froid (mesure prudente).
`timescale 1ns/1ps
`ifndef LSV
 `define LSV 8
`endif
module im1gfx_sdram #(parameter integer CLK_HZ=74_250_000, TRC_PS=70_000, TRAS_PS=49_000, TRCD_PS=21_000, TRP_PS=21_000, TWR_CLK=2, TRRD_PS=14_000,
  TMRD_CLK=2, INIT_US=250, REF_PS=14_000_000, INIT_REFS=8)(
  input wire clk, input wire rst_n, input wire [2:0] cal, output wire init_done,
  input wire [3:0] c_req, c_we, input wire [83:0] c_addr, input wire [35:0] c_len, output wire [3:0] c_ack, c_wreq,
  input wire [127:0] c_wdata, input wire [7:0] c_wmask, output wire [3:0] c_rvalid, output wire [31:0] c_rdata, c_rdata0,
  input wire f_v, input wire [15:0] f_c, input wire [1:0] f_m, input wire d2_v, input wire [20:0] d2_a, input wire [31:0] d2_d,
  input wire h_v, input wire [1:0] h_e, input wire [21:0] h_a0, h_a1, h_s0, h_s1, input wire [11:0] h_w, h_r, input wire h_pas,
  output wire sd_cke, output reg sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, output reg [10:0] sd_addr, output reg [1:0] sd_ba,
  output reg [3:0] sd_dqm, input wire [31:0] sd_dq_i, output reg [31:0] sd_dq_o, output reg sd_dq_oe);
  assign sd_cke = 1; initial begin sd_cs_n=0; sd_ras_n=1; sd_cas_n=1; sd_we_n=1; sd_addr=0; sd_ba=0; sd_dqm=15; sd_dq_o=0; sd_dq_oe=0; end
  wire dp, mv, mw, mr, rv, rr, dv, rp, ev, ew, er, evd; wire [17:0] ma, ea; wire [255:0] md, rd, ed; wire [15:0] mm, em;
  im1gfx_memc #(.LS(`LSV)) u_mem (.clk(clk), .rst_n(rst_n), .mem_pret(dp), .init_done(init_done), .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_len(c_len), .c_ack(c_ack), .c_wreq(c_wreq),
    .c_wdata(c_wdata), .c_wmask(c_wmask), .c_rvalid(c_rvalid), .c_rdata(c_rdata), .c_rdata0(c_rdata0), .f_v(f_v), .f_c(f_c), .f_m(f_m), .h_v(h_v), .h_e(h_e), .h_a0(h_a0), .h_a1(h_a1),
    .h_s0(h_s0), .h_s1(h_s1), .h_w(h_w), .h_r(h_r), .h_pas(h_pas), .d2_v(d2_v), .d2_a(d2_a), .d2_d(d2_d),
    .m_v(mv), .m_we(mw), .m_a(ma), .m_d(md), .m_m(mm), .m_r(mr), .r_v(rv), .r_d(rd), .r_r(rr), .repos(rp));
  im1gfx_ecrd u_ecrd (.clk(clk), .rst_n(rst_n), .i_v(mv), .i_we(mw), .i_a(ma), .i_d(md), .i_m(mm), .i_r(mr), .o_v(ev), .o_we(ew), .o_a(ea), .o_d(ed), .o_m(em), .o_r(er), .vide(evd));
`ifdef ARB
  ddr_arb u_ddr (                              // pont, arbitre reel (mega/mem) et modele de l'IP
`else
  ddr_modele u_ddr (
`endif
    .clk(clk), .rst_n(rst_n), .pret(dp), .m_v(ev), .m_we(ew), .m_a(ea), .m_d(ed), .m_m(em), .m_r(er), .r_v(rv), .r_d(rd), .r_r(rr), .vide(dv));
  // ---- recopie au repos ----
  integer ne = 0, vs, vj, n_vid = 0; reg sale = 0; reg [40:0] ve; reg [20:0] w; reg [31:0] v; reg [1:0] rep = 0;
  always @(posedge clk) begin if (rst_n & mv & mw & mr) ne = ne + 1; if (u_mem.x_go | u_mem.op == 1) sale <= 1; end
  wire calme = ~im1gfx_core.mot_busy & (u_mem.fs == 0) & ~u_mem.p_v & ~u_mem.w1 & ~u_mem.w2 & ~u_mem.w3 & (u_mem.wqn == 0) & (u_mem.vqn == 0) & (u_mem.on == 0) & (u_mem.hn == 0) & ~u_mem.ar_we & ~u_mem.y_w & ~u_mem.y_r & ~(mv & mw)
              & (ne == u_ddr.n_ec) & (c_req[3:1] == 0) & u_mem.ini[u_mem.LS] & ~(|u_mem.vfn);
  always @(negedge clk) if (calme & sale) begin
    for (vs = 0; vs < 2 * u_mem.NS; vs = vs + 1) begin
      ve = vs[0] ? u_mem.t1[vs >> 1] : u_mem.t0[vs >> 1];
      if (ve[u_mem.TW + 18]) begin
        for (vj = 0; vj < 8; vj = vj + 1) if (|ve[u_mem.TW + 2*vj +: 2]) begin
          w = {ve[17-`LSV:0], vs[`LSV:1], vj[2:0]}; v = `MDDR(w);
          if (ve[u_mem.TW + 2*vj])     v[15:0]  = u_mem.dm[vs][32*vj +: 16];
          if (ve[u_mem.TW + 2*vj + 1]) v[31:16] = u_mem.dm[vs][32*vj + 16 +: 16];
          `MDDR(w) = v; m.n_wrw = m.n_wrw + 1; end
        if (vs[0]) u_mem.t1[vs >> 1] = 0; else u_mem.t0[vs >> 1] = 0;
      end
    end
    sale = 0; n_vid = n_vid + 1;
  end
  bilan_gfx bil(.clk(clk), .req(c_req), .ack(c_ack), .rv(c_rvalid), .wq(c_wreq));
  final $display("CACHE lignes lues %0d : la %0d, en route %0d, manquees %0d ; indices %0d dont lus %0d ; lignes ecrites %0d dont la %0d, directes %0d ; balayage %0d dont recopiees %0d ; vidages au repos %0d",
    u_mem.s_rl, u_mem.s_rh, u_mem.s_rp, u_mem.s_rm, u_mem.s_hi, u_mem.s_hr, u_mem.s_wl, u_mem.s_wh, u_mem.s_byp, u_mem.s_sc, u_mem.s_scw, n_vid);
endmodule
