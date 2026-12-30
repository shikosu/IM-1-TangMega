// SIMULATION SEULEMENT : meme role et memes ports que ddr_modele, mais avec le VRAI chemin du portage : im1m_pont_gpu + im1m_arb (mega/mem), puis un modele de
// l'interface utilisateur de l'IP DDR3. Le cote CPU de l'arbitre est tenu par un petit CPU de banc qui ecrit, relit et VERIFIE sa moitie de la memoire.
// Reglages : +latl +lign +lige +tref comme ddr_modele ; +cpup=N : une demande du CPU toutes les N periodes (1 = toujours en attente) ; +bloc=P : % de cycles
// ou cmd_ready, puis wr_data_rdy, tombent au hasard (defaut 5). La regle « 3 paquets GPU » est dans l'arbitre lui-meme.
`timescale 1ns/1ps
module ddr_arb (input clk, input rst_n, output reg pret, input m_v, input m_we, input [17:0] m_a, input [255:0] m_d, input [15:0] m_m, output m_r, output r_v, output [255:0] r_d, input r_r, output vide);
    reg uclk = 0; initial begin #3.3; forever #`DEMI uclk = ~uclk; end
    integer LATL, LIGN, LIGE, TREF, CPUP, BLOC;
    initial begin if (!$value$plusargs("latl=%d", LATL)) LATL = 30; if (!$value$plusargs("lign=%d", LIGN)) LIGN = 12; if (!$value$plusargs("lige=%d", LIGE)) LIGE = LIGN;
        if (!$value$plusargs("tref=%d", TREF)) TREF = 35; if (!$value$plusargs("cpup=%d", CPUP)) CPUP = 0; if (!$value$plusargs("bloc=%d", BLOC)) BLOC = 5; end
`ifndef BANC
    reg [31:0] mem [0:2097151];
`endif
    reg [1:0] ur = 0; always @(posedge uclk or negedge rst_n) if (!rst_n) ur <= 0; else ur <= {ur[0], 1'b1};
    integer ini = 0; reg cal = 0; always @(posedge uclk) if (ini < 200) ini <= ini + 1; else cal <= 1;       // calibration de l'IP : une seule fois
    reg p1 = 0; initial pret = 0; always @(posedge clk or negedge rst_n) if (!rst_n) begin p1 <= 0; pret <= 0; end else begin p1 <= cal; pret <= p1; end
    // ---- CPU de banc : paquets entiers dans 64 paquets eloignes les uns des autres, donnees verifiees ----
    reg cv = 0, cw = 0; reg [5:0] ci = 0; integer cn = 0, n_cpu = 0, n_mauv = 0; reg [255:0] cm [0:63]; reg [63:0] cok = 0; reg [255:0] ca_d [0:255]; reg [7:0] cq = 0, cr = 0; reg [255:0] cd = 0;
    wire [17:0] cad = {ci[5:3], 5'd9, ci[2:0], 4'd3, ci[2:0]};
    wire gv, gw, gr; wire [17:0] ga; wire [255:0] gd; wire [31:0] gm; wire [1:0] prv, pre_; wire [255:0] prd;
    im1m_pont_gpu u_pont (.clk(clk), .rst_n(rst_n), .m_v(m_v), .m_we(m_we), .m_a(m_a), .m_d(m_d), .m_m(m_m), .m_r(m_r), .r_v(r_v), .r_d(r_d), .r_r(r_r),
        .uclk(uclk), .urst_n(ur[1]), .q_v(gv), .q_we(gw), .q_a(ga), .q_d(gd), .q_m(gm), .q_re(gr), .p_rv(prv[1]), .p_rd(prd));
    always @(posedge uclk) if (!ur[1]) begin cv <= 0; cn <= 0; cq = 0; cr = 0; cok = 0; end else begin
        cn <= cn + 1;
        if (prv[0]) begin n_cpu = n_cpu + 1; if (prd !== ca_d[cr]) begin n_mauv = n_mauv + 1; if (n_mauv < 5) $display("ERREUR ddr_arb : donnee du CPU fausse (%0t)", $time); end cr = cr + 1; end
        if (cv & pre_[0]) begin cv <= 0; if (cw) begin cm[ci] = cd; cok[ci] = 1; end else begin ca_d[cq] = cm[ci]; cq = cq + 1; end end
        if ((CPUP != 0) && (!cv || (pre_[0] && CPUP == 1)) && cn >= CPUP) begin cv <= 1; cn <= 0; ci = $random; cd <= {8{$random}}; cw <= ~cok[ci] | (($random & 3) == 0); end
    end
    wire rc, wrd, ce, we_; wire [2:0] cmd; wire [28:0] ad; wire [255:0] wd; wire [31:0] wm; reg [255:0] rd = 0; reg rv = 0;
    im1m_arb u_arb (.uclk(uclk), .urst_n(ur[1]), .pret(cal), .p_v({gv, cv}), .p_we({gw, cw}), .p_a({1'b1, ga, 1'b0, cad}), .p_d({gd, cd}), .p_m({gm, 32'd0}), .p_re(pre_), .p_rv(prv), .p_rd(prd),
        .cmd_ready(rc), .wr_data_rdy(wrd), .cmd(cmd), .cmd_en(ce), .addr(ad), .wr_data(wd), .wr_data_en(we_), .wr_data_mask(wm), .rd_data(rd), .rd_data_valid(rv));
    assign gr = pre_[1];
    // ---- modele de l'IP : ordre strict, file de 8, ligne ouverte par banque ----
    integer cyc = 0, libre = 0, rf = 0, c, x, der = 0, j, n_lu = 0, n_ec = 0, n_miss = 0; reg [7:0] ouv = 0; reg [14:0] lo [0:7]; reg r1 = 0, r2 = 0;
    reg [255:0] fd [0:255]; integer ft [0:255]; reg [7:0] fw = 0, frr = 0; reg [255:0] t; reg [20:0] aw; reg [31:0] vv; reg [255:0] mc [0:262143];
    assign rc = cal & r1 & (libre - cyc < 8); assign wrd = r2;
    wire [18:0] b = {ad[18:10], ad[27:25], ad[9:3]};                             // adresse de paquet retrouvee
    assign vide = ~gv & (libre <= cyc) & (fw == frr) & ~r_v & ~u_arb.v;
    always @(posedge uclk) begin
        cyc = cyc + 1; rv <= 0; r1 <= ($urandom % 100) >= BLOC; r2 <= ($urandom % 100) >= BLOC;
        rf = rf + 1; if (rf >= 780) begin rf = 0; if (libre < cyc) libre = cyc; libre = libre + TREF; ouv = 0; end
        if (ce & ~rc) $display("ERREUR ddr_arb : commande alors que cmd_ready = 0 (%0t)", $time);
        if (we_ !== (ce & (cmd == 3'd0)) || (we_ & ~wrd) || (ce & (^ad === 1'bx))) $display("ERREUR ddr_arb : protocole de l'IP (%0t)", $time);
        if (ce & rc) begin
            c = (libre > cyc) ? libre : cyc; x = (ouv[ad[27:25]] && lo[ad[27:25]] == ad[24:10]) ? 1 : (cmd == 0) ? LIGE : LIGN; if (x != 1) n_miss = n_miss + 1;
            ouv[ad[27:25]] = 1; lo[ad[27:25]] = ad[24:10]; libre = c + x;
            if (cmd == 3'd0) begin
                if (b[18]) begin n_ec = n_ec + 1;
`ifdef BANC
                    m.n_wrw = m.n_wrw + 1;
`endif
                    for (j = 0; j < 8; j = j + 1) begin aw = {b[17:0], j[2:0]}; vv = `MDDR(aw);
                        if (wm[4*j] !== wm[4*j+1] || wm[4*j+2] !== wm[4*j+3]) $display("ERREUR ddr_arb : masque");
                        if (!wm[4*j]) vv[15:0] = wd[32*j +: 16]; if (!wm[4*j+2]) vv[31:16] = wd[32*j+16 +: 16]; `MDDR(aw) = vv; end
                end else mc[b[17:0]] = wd;
            end else begin
                if (b[18]) begin n_lu = n_lu + 1; for (j = 0; j < 8; j = j + 1) begin aw = {b[17:0], j[2:0]}; t[32*j +: 32] = `MDDR(aw); end end else t = mc[b[17:0]];
                fd[fw] = t; x = libre + LATL; if (x <= der) x = der + 1; der = x; ft[fw] = x; fw = fw + 1;
            end
        end
        if (frr != fw && ft[frr] <= cyc) begin rv <= 1; rd <= fd[frr]; frr = frr + 1; end
    end
    final $display("ARBITRE : paquets GPU lus %0d ecrits %0d, lectures du CPU verifiees %0d dont fausses %0d, lignes ouvertes %0d", n_lu, n_ec, n_cpu, n_mauv, n_miss);
endmodule
