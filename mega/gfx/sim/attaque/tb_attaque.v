// Banc d'attaque du cache GPU : 4 clients aleatoires -> im1gfx_memc -> (retenue de m_r) -> im1gfx_ecrd -> ddr_modele,
// compares a un modele de reference. Voir LISEZMOI.md.
`timescale 1ns/1ps
`ifndef LSV
 `define LSV 8
`endif
module tb_attaque;
    // ---------- profondeurs des files du cache : LE seul endroit a changer si elles changent ----------
    //  wq et vq : profondeurs lues dans la source par attaque.sh (-DP_WQ, -DP_VQ)
`ifndef P_WQ
 `define P_WQ 4
`endif
`ifndef P_VQ
 `define P_VQ 4
`endif
    localparam integer P_WQ = `P_WQ, P_VQ = `P_VQ, P_ON = 16, P_VF = 64, P_SF = 32, P_SM = 4;
    // ---------- zones d'adresses : NT etiquettes, memes ensembles (lignes 232..279 : a cheval sur 255 -> 0) ----------
    localparam integer NT = 6, ZW = 384, NZ = NT * ZW, LIG0 = 232, TW = 18 - `LSV;
    localparam integer HP = 64;                      // versions gardees par mot (balayage)
    localparam integer MARGE = 8;                    // cycles apres le dernier c_wreq avant de juger une ecriture visible
    localparam integer CHIEN = 30000;                // cycles sans reponse = interblocage
    integer etiq [0:NT-1];

    reg clk = 0; always #5 clk = ~clk;
    reg rst_n = 0;

    reg  [3:0]   c_req = 0, c_we = 0;
    reg  [83:0]  c_addr = 0;
    reg  [35:0]  c_len = 0;
    wire [3:0]   c_ack, c_wreq, c_rvalid;
    reg  [127:0] c_wdata = 0;
    reg  [7:0]   c_wmask = 0;
    wire [31:0]  c_rdata, c_rdata0;
    reg          f_v = 0; reg [15:0] f_c = 0; reg [1:0] f_m = 0;
    reg          h_v = 0, h_pas = 0; reg [1:0] h_e = 0; reg [21:0] h_a0 = 0, h_a1 = 0, h_s0 = 0, h_s1 = 0; reg [11:0] h_w = 0, h_r = 0;
    reg          d2_v = 0; reg [20:0] d2_a = 0; reg [31:0] d2_d = 0;
    wire         init_done, repos;
    wire mv, mw, mr, mr_e, ev, ew, er, rv_, rr_, dp, dv, evd;
    wire [17:0] ma, ea; wire [255:0] md, ed, rd_; wire [15:0] mm, em;
    reg          tient = 0;                          // retient m_r au hasard entre le cache et la file
    reg          tient2 = 0;                         // meme chose entre la file et la DDR3 (pour remplir la file d'ecritures)
    wire         er_d;

    im1gfx_memc #(.LS(`LSV)) dut (.clk(clk), .rst_n(rst_n), .mem_pret(dp), .init_done(init_done),
        .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_len(c_len), .c_ack(c_ack), .c_wreq(c_wreq), .c_wdata(c_wdata), .c_wmask(c_wmask),
        .c_rvalid(c_rvalid), .c_rdata(c_rdata), .c_rdata0(c_rdata0), .f_v(f_v), .f_c(f_c), .f_m(f_m),
        .h_v(h_v), .h_e(h_e), .h_a0(h_a0), .h_a1(h_a1), .h_s0(h_s0), .h_s1(h_s1), .h_w(h_w), .h_r(h_r), .h_pas(h_pas),
        .d2_v(d2_v), .d2_a(d2_a), .d2_d(d2_d),
        .m_v(mv), .m_we(mw), .m_a(ma), .m_d(md), .m_m(mm), .m_r(mr), .r_v(rv_), .r_d(rd_), .r_r(rr_), .repos(repos));
    assign mr = mr_e & ~tient;
    im1gfx_ecrd ecr (.clk(clk), .rst_n(rst_n), .i_v(mv & ~tient), .i_we(mw), .i_a(ma), .i_d(md), .i_m(mm), .i_r(mr_e),
        .o_v(ev), .o_we(ew), .o_a(ea), .o_d(ed), .o_m(em), .o_r(er), .vide(evd));
    assign er = er_d & ~tient2;
    ddr_modele ddr (.clk(clk), .rst_n(rst_n), .pret(dp), .m_v(ev & ~tient2), .m_we(ew), .m_a(ea), .m_d(ed), .m_m(em), .m_r(er_d),
        .r_v(rv_), .r_d(rd_), .r_r(rr_), .vide(dv));

    // ---------------------------------------------------------------- hasard, options
    integer graine, sd, cycles, o_reset, o_reel, o_ordre_d2, o_abandon, o_trace, o_stop, o_htot, o_coll;
    function integer rnd; input integer n; begin rnd = {$random(sd)} % n; end endfunction
    function pc; input integer p; begin pc = (rnd(100) < p); end endfunction

    // ---------------------------------------------------------------- modele de reference
    reg [31:0] rf [0:NZ-1];                  // valeur la plus recente
    reg [31:0] hist [0:NZ*HP-1];             // versions successives de chaque mot
    integer ver [0:NZ-1], flo [0:NZ-1];      // version courante ; version surement visible dans le cache
    integer pz [0:8191], pv [0:8191], pf [0:8191];  integer pw = 0, pr = 0;      // ecritures pas encore "surement visibles"
    function integer zdx; input [20:0] a; integer t, o; begin
        zdx = -1;
        for (t = 0; t < NT; t = t + 1) begin
            o = a - (etiq[t] * 256 + LIG0) * 8;
            if (o >= 0 && o < ZW) zdx = t * ZW + o;
        end
    end endfunction
    function [20:0] adr; input integer z; begin adr = (etiq[z / ZW] * 256 + LIG0) * 8 + z % ZW; end endfunction

    integer cyc = 0, nerr = 0, i, j, k, z;
    integer n_req [0:3], n_mot_lu [0:3], n_mot_ec [0:3];
    integer n_fill = 0, n_d2 = 0, n_h = 0, n_reset = 0, n_scan_nv = 0, n_aband = 0;

    task faute; input [8*100-1:0] m; input integer a; input [31:0] o; input [31:0] att; begin
        $display("FAUTE graine=%0d cycle=%0d : %0s ; adresse/indice=%0d (0x%h) obtenu=%h attendu=%h", graine, cyc, m, a, a[20:0], o, att);
        nerr = nerr + 1;
        if (nerr >= o_stop) begin $display("RESULTAT FAUTE graine=%0d", graine); $finish; end
    end endtask

    task ecrit_ref; input [20:0] a; input [31:0] d; input [1:0] m; input fill; integer zz; reg [31:0] v; begin
        zz = zdx(a);
        if (zz < 0) faute("BANC : ecriture hors zone", a, d, 0);
        else if (m != 2'b11) begin
            v = rf[zz];
            if (!m[0]) v[15:0] = d[15:0];
            if (!m[1]) v[31:16] = d[31:16];
            rf[zz] = v; ver[zz] = ver[zz] + 1; hist[zz * HP + ver[zz] % HP] = v;
            pz[pw % 8192] = zz; pv[pw % 8192] = ver[zz]; pf[pw % 8192] = fill ? n_ack13 : -1; pw = pw + 1;
            if (pw - pr > 8192) pr = pw - 8192;
            if (a == o_trace) $display("T %0d ecrit ref %h m=%b -> %h (fill=%0d)", cyc, d, m, v, fill);
        end
    end endtask

    task init_mem; integer zz; reg [31:0] v; begin
        for (zz = 0; zz < NZ; zz = zz + 1) begin
            v = $random(sd); rf[zz] = v; ver[zz] = 0; flo[zz] = 0; hist[zz * HP] = v; ddr.mem[adr(zz)] = v;
        end
        pw = 0; pr = 0;
    end endtask

    // ---------------------------------------------------------------- etat des clients
    integer att [0:3];                        // cycle de la demande posee (-1 : aucune)
    integer gap [0:3];
    // mots d'ecriture a fournir : tires a l'acquittement (la reference est mise a jour tout de suite), envoyes a chaque c_wreq
    reg [31:0] dq_d [1:3][0:4095], dq_e [1:3][0:4095]; reg [1:0] dq_m [1:3][0:4095]; integer dqw [1:3], dqr [1:3];
    function reste; input integer dummy; reste = (dqr[1] < dqw[1]) || (dqr[2] < dqw[2]) || (dqr[3] < dqw[3]); endfunction
    // lectures attendues (clients 1-3)
    reg [31:0] q [1:3][0:4095]; integer qa [1:3][0:4095]; integer qw [1:3], qr [1:3], qt [1:3];
    // lectures attendues du balayage
    integer sz [0:4095], sv [0:4095]; integer s_w = 0, s_r = 0, s_t = 0, s_raf = 0; integer sfin [0:15]; integer sfw_ = 0, sfr_ = 0;
    // ecriture double pas encore videe (2e plan)
    integer u2a [0:63], u2n [0:63]; integer u2 = 0;
    integer t_ab [0:3];
    integer prog13 = 0, att_max [0:3];
    integer n_ack13 = 0, last_wreq = 0, serial = 0;
    integer dern_a = 0;                       // derniere adresse ecrite (lecture juste apres)

    // profil courant
    integer ph = 0, ph_fin = 0, hot = 0, p_tient = 0, p_hint = 0, p_mask = 0, stall = 0, stall2 = 0;

    function chevauche; input integer a; input integer n; input integer b; input integer m; chevauche = (a < b + m) && (b < a + n); endfunction

    function integer longueur; input integer dummy; integer r; begin
        r = rnd(100);
        if (ph == 1) longueur = (r < 75) ? 1 : (r < 95) ? 2 : 1 + rnd(20);
        else if (ph == 2) longueur = (r < 15) ? 1 : (r < 25) ? 2 : (r < 40) ? 1 + rnd(16) : (r < 70) ? 1 + rnd(64) : (r < 90) ? 65 + rnd(192) : 256;
        else longueur = (r < 45) ? 1 : (r < 65) ? 2 : (r < 82) ? 3 + rnd(8) : (r < 94) ? 9 + rnd(32) : (r < 99) ? 41 + rnd(216) : 256;
    end endfunction
    // choisit une adresse de depart pour n mots : renvoie l'indice de zone
    function integer depart; input integer n; integer t, o, r; begin
        t = rnd(pc(60) ? 3 : NT);                       // surtout 3 etiquettes : conflits de voies
        r = rnd(100);
        if (r < 25 && dern_a >= 0) begin t = dern_a / ZW; o = dern_a % ZW + rnd(9) - 4; if (pc(30)) t = rnd(3); end
        else if (hot) o = 180 + rnd(40);                // autour de la frontiere des ensembles 255 / 0 (mot 192)
        else o = rnd(ZW);
        if (n == 2 && pc(60)) o = (o & ~7) + 7;         // a cheval sur deux lignes
        if (o < 0) o = 0;
        if (o + n > ZW) o = ZW - n;
        depart = t * ZW + o;
    end endfunction

    task pose; input integer c; integer n, zz, a, a2, z2, kind, off, ok, m; begin
        n = longueur(0); if (o_reel && c == 1) n = 1;
        kind = 0;                                       // 0 lecture, 1 ecriture, 2 constante, 3 double
        if (c != 0) begin
            if (pc(ph == 1 ? 90 : ph == 2 ? 20 : 50)) kind = 1;
            if (c == 2 && kind == 1) kind = pc(ph == 6 ? 90 : ph == 4 ? 40 : 15) ? 2 : pc(ph == 4 ? 60 : 20) ? 3 : 1;
            if (c == 2 && ph == 6 && pc(70)) kind = 2;
        end
        if (kind == 2 && (ph == 4 || ph == 6) && pc(70)) n = 64 + rnd(193);       // salves de remplissages longs : ecritures directes
        if (kind == 3 && n > 128) n = 1 + rnd(128);     // garantie de tri_gfx : rafale <= 128 mots
        zz = depart(n); a = adr(zz);
        a2 = 0;
        // +ordre_d2=1 : les ecritures ordinaires visent expres le 2e plan d'une ecriture double posee ou pas encore videe
        if (o_ordre_d2 && kind == 1 && pc(70)) begin
            if (c != 2 && c_req[2] && d2_v && c_we[2]) begin n = 1 + rnd(4); a = d2_a + rnd(c_len[26:18]); zz = zdx(a); if (zz < 0 || zz % ZW + n > ZW) n = 1; end
            else if (u2 > 0) begin n = 1 + rnd(4); a = u2a[u2-1] + rnd(u2n[u2-1]); zz = zdx(a); if (zz < 0 || zz % ZW + n > ZW) n = 1; end
        end
        if (kind == 3) begin                            // 2e plan a au moins 128 mots (signal dbl de tri_gfx)
            ok = 0;
            for (m = 0; m < 20 && !ok; m = m + 1) begin
                if (pc(50)) begin off = 128 + rnd(4) * rnd(20); if (pc(50)) off = -off; z2 = zz % ZW + off; if (z2 >= 0 && z2 + n <= ZW) begin a2 = adr((zz / ZW) * ZW + z2); ok = 1; end end
                else begin z2 = depart(n); a2 = adr(z2); if (a2 >= a + 128 || a >= a2 + 128) ok = 1; end
            end
            if (!ok) kind = 1;
        end
        if (!o_ordre_d2) begin
            // une ecriture ordinaire ne vise pas un 2e plan pas encore vide (ordre wq / vq : voir LISEZMOI)
            if (kind == 1 || kind == 3) begin
                for (m = 0; m < u2; m = m + 1) if (chevauche(a, n, u2a[m], u2n[m])) kind = 0;
                if (c != 2 && c_req[2] && d2_v && c_we[2] && chevauche(a, n, d2_a, c_len[26:18])) kind = 0;
            end
            if (kind == 3) for (m = 1; m < 4; m = m + 1) if (m != c && c_req[m] && c_we[m] && !(m == 2 && f_v) && chevauche(a2, n, c_addr[m*21 +: 21], c_len[m*9 +: 9])) kind = 1;
        end
        if (c == 0 && s_w - s_r + n > 4000) n = 1;
        c_req[c] <= 1'b1; c_we[c] <= (kind != 0); c_addr[c*21 +: 21] <= a; c_len[c*9 +: 9] <= n; att[c] = cyc;
        if (c == 2) begin
            f_v <= (kind == 2); f_c <= $random(sd); f_m <= (kind == 2) ? (pc(50) ? 2'd0 : (n == 1) ? rnd(3) : rnd(4)) : 2'd0;
            d2_v <= (kind == 3); d2_a <= a2;
        end
    end endtask

    // ---------------------------------------------------------------- remise a zero du banc
    task raz; integer c; begin
        for (c = 0; c < 4; c = c + 1) begin att[c] = -1; t_ab[c] = -9; gap[c] = rnd(4); end
        for (c = 1; c < 4; c = c + 1) begin dqw[c] = 0; dqr[c] = 0; qw[c] = 0; qr[c] = 0; qt[c] = 0; end
        s_w = 0; s_r = 0; u2 = 0; sfw_ = 0; sfr_ = 0; dern_a = -1;
        c_req <= 0; c_we <= 0; f_v <= 0; d2_v <= 0; h_v <= 0; h_pas <= 0; tient <= 0; tient2 <= 0; stall = 0; stall2 = 0;
    end endtask

    // ---------------------------------------------------------------- invariants internes
    integer m_wq = 0, m_vq = 0, m_on = 0, m_vf = 0, m_sf = 0, m_sm = 0, n_coll = 0, n_coll0 = 0;
    reg [TW+18:0] g0, g1;
    task invariants; integer s, l; begin
        if (dut.wqn > P_WQ) faute("file wq deborde ou passe sous zero", dut.wqn, dut.wqn, P_WQ);
        if (dut.vqn > P_VQ) faute("file vq deborde ou passe sous zero", dut.vqn, dut.vqn, P_VQ);
        if (dut.on  > P_ON) faute("file d'ordre deborde (on)", dut.on, dut.on, P_ON);
        if (dut.vfn > P_VF) faute("file vf deborde (vfn)", dut.vfn, dut.vfn, P_VF);
        if (dut.sfn > P_SF) faute("FIFO balayage deborde (sfn)", dut.sfn, dut.sfn, P_SF);
        if (dut.smn > P_SM) faute("file sm deborde (smn)", dut.smn, dut.smn, P_SM);
        if (dut.wqn > m_wq) m_wq = dut.wqn; if (dut.vqn > m_vq) m_vq = dut.vqn; if (dut.on > m_on) m_on = dut.on;
        if (dut.vfn > m_vf) m_vf = dut.vfn; if (dut.sfn > m_sf) m_sf = dut.sfn; if (dut.smn > m_sm) m_sm = dut.smn;
        if (init_done && cyc % 4 == 0) for (l = 0; l < 48; l = l + 1) begin
            s = (LIG0 + l) % (1 << `LSV);
            g0 = dut.t0[s]; g1 = dut.t1[s];
            if (g0[TW+18] && g1[TW+18] && g0[TW-1:0] === g1[TW-1:0]) faute("meme etiquette valide dans les 2 voies, ensemble", s, g0[TW-1:0], g1[TW-1:0]);
        end
    end endtask

    // ---------------------------------------------------------------- collision BSRAM (dm) : on regarde si le mot lu change a ce front
    reg [255:0] c_av; reg [`LSV:0] c_a; integer hh; reg [15:0] c_be;
    always @(posedge clk) if (actif && rst_n && dut.ar_we === 1'b1 && dut.b_re === 1'b1 && dut.ar_a === dut.b_a) begin
        c_a = dut.b_a; c_av = dut.dm[c_a];
        #1;
        for (hh = 0; hh < 16; hh = hh + 1) c_be[hh] = (dut.dm[c_a][16*hh +: 16] !== c_av[16*hh +: 16]);
        if (c_be == 0) n_coll0 = n_coll0 + 1;                    // rien d'ecrit (ou meme valeur) : sans effet
        else begin
            n_coll = n_coll + 1;
            if (n_coll == 1) $display("AVERT graine=%0d cycle=%0d : lecture et ecriture de dm[%0d] au meme front, demi-mots modifies=%h", graine, cyc, c_a, c_be);
            if (o_coll) faute("lecture et ecriture de la meme adresse de BSRAM (dm) au meme front", c_a, c_be, 0);
        end
    end

    // ---------------------------------------------------------------- coeur du banc : un front
    reg actif = 0, gen = 0;
    reg [31:0] dd, dd2; reg [1:0] mk;
    integer c, n, zz, v, trouve, coupe;

    always @(posedge clk) if (actif && rst_n) begin
        cyc = cyc + 1;
        invariants;
        // ---- ce qui est surement visible du balayage : ecritures finies et files wq/vq vides ----
        if (dut.wqn == 0 && dut.vqn == 0 && !reste(0) && c_wreq == 0 && cyc - last_wreq > MARGE) begin
            u2 = 0;
            while (pr < pw && (pf[pr % 8192] < 0 || pf[pr % 8192] + 1 < n_ack13 || repos)) begin flo[pz[pr % 8192]] = pv[pr % 8192]; pr = pr + 1; end
        end
        // ---- acquittements des clients 1 a 3 ----
        if ((c_ack[1] + c_ack[2] + c_ack[3]) > 1) faute("deux acquittements 1..3 au meme cycle", 0, c_ack, 0);
        for (c = 1; c < 4; c = c + 1) if (c_ack[c] !== 1'b0) begin
            if (!c_req[c]) begin if (cyc != t_ab[c] + 1) faute("acquittement sans demande, client", c, 0, 0); end   // pris juste avant le reset du bus
            n = c_len[c*9 +: 9]; zz = zdx(c_addr[c*21 +: 21]);
            n_ack13 = n_ack13 + 1; n_req[c] = n_req[c] + 1;
            if (c_addr[c*21 +: 21] <= o_trace && o_trace < c_addr[c*21 +: 21] + n) $display("T %0d ack client %0d we=%b f=%b d2=%b a=%0d n=%0d", cyc, c, c_we[c], c == 2 && f_v, c == 2 && d2_v, c_addr[c*21 +: 21], n);
            if (!c_we[c]) begin
                for (k = 0; k < n; k = k + 1) begin q[c][qw[c] % 4096] = rf[zz + k]; qa[c][qw[c] % 4096] = c_addr[c*21 +: 21] + k; qw[c] = qw[c] + 1; end
                qt[c] = cyc;
            end else if (c == 2 && f_v) begin
                n_fill = n_fill + 1; n_mot_ec[c] = n_mot_ec[c] + n;
                for (k = 0; k < n; k = k + 1) begin
                    mk = 2'b00; if (k == 0 && f_m[0]) mk[0] = 1'b1; if (k == n - 1 && f_m[1]) mk[1] = 1'b1;
                    ecrit_ref(c_addr[c*21 +: 21] + k, {f_c, f_c}, mk, 1'b1);
                end
                dern_a = zz;
            end else begin
                // abandon (reset du bus) : a partir du mot "coupe" la rafale n'ecrit plus rien
                coupe = !c_req[c] ? 0 : (o_abandon && pc(3)) ? rnd(n) : n;
                if (c == 2 && d2_v) begin n_d2 = n_d2 + 1; if (u2 < 64) begin u2a[u2] = d2_a; u2n[u2] = n; u2 = u2 + 1; end end
                for (k = 0; k < n; k = k + 1) begin
                    serial = serial + 1;
                    dd = {c[1:0], 14'h1234 ^ serial[13:0], serial[15:0]}; dd2 = ~dd ^ 32'h00FF0000;
                    mk = pc(p_mask) ? rnd(4) : 2'b00; if (k >= coupe) mk = 2'b11;
                    ecrit_ref(c_addr[c*21 +: 21] + k, dd, mk, 1'b0);
                    if (c == 2 && d2_v) ecrit_ref(d2_a + k, dd2, mk, 1'b0);
                    dq_d[c][dqw[c] % 4096] = dd; dq_e[c][dqw[c] % 4096] = dd2; dq_m[c][dqw[c] % 4096] = mk; dqw[c] = dqw[c] + 1;
                end
                n_mot_ec[c] = n_mot_ec[c] + ((c == 2 && d2_v) ? 2 * n : n);
                dern_a = zz;
            end
        end
        // ---- mots d'ecriture : la donnee est posee au cycle qui suit c_wreq, n'importe quoi sinon ----
        for (c = 0; c < 4; c = c + 1) begin
            if (c_wreq[c] !== 1'b0) begin
                last_wreq = cyc;
                if (c == 0 || dqr[c] >= dqw[c]) faute("c_wreq de trop, client", c, 0, 0);
                else begin
                    c_wdata[c*32 +: 32] <= dq_d[c][dqr[c] % 4096]; c_wmask[c*2 +: 2] <= dq_m[c][dqr[c] % 4096];
                    if (c == 2) d2_d <= dq_e[c][dqr[c] % 4096];
                    dqr[c] = dqr[c] + 1;
                end
            end else if (c != 0) begin
                c_wdata[c*32 +: 32] <= $random(sd); c_wmask[c*2 +: 2] <= $random(sd); if (c == 2) d2_d <= $random(sd);
            end
        end
        // ---- acquittement du balayage ----
        if (c_ack[0] !== 1'b0) begin
            if (!c_req[0]) faute("acquittement sans demande, client", 0, 0, 0);
            n = c_len[8:0]; zz = zdx(c_addr[20:0]); n_req[0] = n_req[0] + 1;
            for (k = 0; k < n; k = k + 1) begin sz[s_w % 4096] = zz + k; sv[s_w % 4096] = flo[zz + k]; s_w = s_w + 1; end
            sfin[sfw_ % 16] = s_w; sfw_ = sfw_ + 1; s_t = cyc;
        end
        // ---- mots lus ----
        for (c = 1; c < 4; c = c + 1) if (c_rvalid[c] !== 1'b0) begin
            if (qr[c] >= qw[c]) faute("c_rvalid de trop, client", c, c_rdata, 0);
            else begin
                if (c_rdata !== q[c][qr[c] % 4096]) faute("mot lu faux (client 1..3)", qa[c][qr[c] % 4096], c_rdata, q[c][qr[c] % 4096]);
                if (qa[c][qr[c] % 4096] == o_trace) $display("T %0d lu client %0d %h", cyc, c, c_rdata);
                qr[c] = qr[c] + 1; qt[c] = cyc; n_mot_lu[c] = n_mot_lu[c] + 1;
            end
        end
        if (c_rvalid[0] !== 1'b0) begin
            if (s_r >= s_w) faute("c_rvalid de trop, balayage", 0, c_rdata0, 0);
            else begin
                zz = sz[s_r % 4096]; trouve = 0;
                if (ver[zz] - sv[s_r % 4096] >= HP) begin trouve = 1; n_scan_nv = n_scan_nv + 1; end
                else for (v = sv[s_r % 4096]; v <= ver[zz]; v = v + 1) if (hist[zz * HP + v % HP] === c_rdata0) trouve = 1;
                if (!trouve) faute("balayage : mot perime ou faux", adr(zz), c_rdata0, hist[zz * HP + sv[s_r % 4096] % HP]);
                s_r = s_r + 1; s_t = cyc; n_mot_lu[0] = n_mot_lu[0] + 1;
                if (sfr_ < sfw_ && s_r >= sfin[sfr_ % 16]) sfr_ = sfr_ + 1;
            end
        end
        // ---- chien de garde ----
        //  Priorite fixe 1 > 2 > 3 : un client peut attendre longtemps sans que rien soit bloque. Interblocage = plus aucun progres du groupe 1..3
        //  (ou du balayage, client 0) pendant CHIEN cycles alors qu'une demande attend. L'attente maximale est affichee a part.
        if (c_ack[3:1] != 0 || c_wreq != 0 || c_rvalid[3:1] != 0) prog13 = cyc;
        for (c = 0; c < 4; c = c + 1) if (att[c] >= 0 && c_req[c] && !c_ack[c]) begin
            if (cyc - att[c] > att_max[c]) att_max[c] = cyc - att[c];
            if (cyc - att[c] > CHIEN && (c == 0 || cyc - prog13 > CHIEN)) begin faute("INTERBLOCAGE : demande jamais acquittee, client", c, att[c], 0); att[c] = cyc; end
        end
        for (c = 1; c < 4; c = c + 1) begin
            if (qr[c] < qw[c] && cyc - qt[c] > CHIEN) begin faute("INTERBLOCAGE : mots jamais rendus, client", c, qw[c] - qr[c], 0); qt[c] = cyc; end
            if (dqr[c] < dqw[c] && cyc - last_wreq > CHIEN) begin faute("INTERBLOCAGE : ecriture jamais finie, client", c, dqw[c] - dqr[c], 0); last_wreq = cyc; end
        end
        if (s_r < s_w && cyc - s_t > CHIEN) begin faute("INTERBLOCAGE : balayage sans reponse", 0, s_w - s_r, 0); s_t = cyc; end

        // ---- profil de trafic ----
        if (cyc >= ph_fin) begin
            ph = rnd(7); ph_fin = cyc + 300 + rnd(2500); hot = pc(50);
            p_tient = pc(40) ? 0 : pc(50) ? 20 : pc(60) ? 70 : 95;
            p_hint = (ph == 5) ? (pc(50) ? 90 : 30) : pc(30) ? 0 : 1 + rnd(8);
            p_mask = pc(50) ? 0 : 10 + rnd(60);
        end
        if (stall > 0) stall = stall - 1; else if (rnd(1500) == 0) stall = 20 + rnd(600);
        tient <= (stall > 0) || pc(p_tient);
        if (stall2 > 0) stall2 = stall2 - 1; else if (rnd(ph == 6 ? 60 : ph == 4 ? 150 : 2000) == 0) stall2 = 20 + rnd(ph == 6 ? 1500 : 400);
        tient2 <= (stall2 > 0);
        // ---- demandes des clients : reposees au plus tot ----
        for (c = 0; c < 4; c = c + 1) begin
            if (c_ack[c]) begin att[c] = -1; c_req[c] <= 1'b0; gap[c] = pc(ph == 1 ? 95 : 70) ? 0 : 1 + rnd(ph == 3 && c != 0 ? 60 : 12); end
            else if (!c_req[c] && gap[c] > 0) gap[c] = gap[c] - 1;
            if (gen && gap[c] == 0 && (c_ack[c] || !c_req[c]) && !(c == 0 && sfw_ - sfr_ >= 6)
                    && !(o_reel && c == 1 && (qr[1] < qw[1] || dqr[1] < dqw[1])) && !(ph == 3 && c == 3))
                pose(c);
        end
        // abandon d'un client (reset du bus) : la demande pas prise tombe, le reste de la rafale est masque
        if (o_abandon && rnd(900) == 0) begin
            c = 1 + rnd(2); n_aband = n_aband + 1;
            if (c_req[c] && !c_ack[c]) begin c_req[c] <= 1'b0; t_ab[c] = cyc; att[c] = -1; gap[c] = 2 + rnd(20); end
        end
        // ---- indices de prechargement ----
        h_v <= 1'b0; h_pas <= pc(3);
        if (gen && (init_done || o_htot) && rnd(100) < p_hint) begin
            n_h = n_h + 1; h_v <= 1'b1; h_e <= rnd(4);
            h_a0 <= {adr(depart(1)), 1'b0} + rnd(2); h_a1 <= pc(10) ? $random(sd) : {adr(depart(1)), 1'b0} + rnd(2);
            h_s0 <= pc(50) ? 0 : pc(50) ? 4096 : rnd(200); h_s1 <= pc(50) ? 16 : rnd(2000);
            h_w <= pc(70) ? 1 + rnd(64) : 1 + rnd(1280); h_r <= pc(80) ? 1 + rnd(6) : rnd(200);
        end
        // memoire : aucune ecriture hors des zones
        if (mv && mr && mw && zdx({ma, 3'd0}) < 0 && zdx({ma, 3'd7}) < 0) faute("ecriture memoire hors zone", {ma, 3'd0}, mm, 0);
    end

    // ---------------------------------------------------------------- verification finale : cache + DDR = modele
    task verif_finale; integer s, w, hh, zz2; reg [TW+18:0] e; reg [20:0] a; reg [31:0] m; reg [15:0] val, ref16; begin
        for (s = 0; s < (1 << `LSV); s = s + 1) for (w = 0; w < 2; w = w + 1) begin
            e = w ? dut.t1[s] : dut.t0[s];
            if (e[TW+18] === 1'b1) for (hh = 0; hh < 16; hh = hh + 1) if (e[TW+17] || e[TW+hh]) begin
                a = ((e[TW-1:0] << `LSV) | s) * 8 + hh / 2; zz2 = zdx(a);
                if (zz2 >= 0) begin
                    val = dut.dm[2*s+w][16*hh +: 16]; ref16 = hh[0] ? rf[zz2][31:16] : rf[zz2][15:0];
                    if (val !== ref16) faute("ligne du cache differente du modele, mot", a, val, ref16);
                    if (e[TW+hh]) begin m = ddr.mem[a]; if (hh[0]) m[31:16] = val; else m[15:0] = val; ddr.mem[a] = m; end
                end else if (e[TW+hh]) faute("demi-mot modifie hors zone", a, 0, 0);
            end
        end
        for (zz2 = 0; zz2 < NZ; zz2 = zz2 + 1) if (ddr.mem[adr(zz2)] !== rf[zz2]) faute("memoire finale differente du modele", adr(zz2), ddr.mem[adr(zz2)], rf[zz2]);
    end endtask

    // ---------------------------------------------------------------- scenario dirige : ecriture double puis ecriture ordinaire sur le 2e plan
    //  client 2 : 1 mot en X (et en Y = X + 200 mots, 2e plan) ; le client 1 pose son ecriture de Y 1 + "dec" cycles apres ; puis le client 3 relit Y.
    //  Contrat : l'ordre des c_ack decide. Client 1 acquitte apres le client 2 : Y doit valoir sa donnee ; avant : celle du 2e plan.
    //  On balaye dec = 0..11, sans puis avec contre-pression (m_r retenu pendant que des ecritures occupent l'etage de sortie).
    task un_mot; input integer cl; input [20:0] a; input [31:0] d; begin
        c_req[cl] <= 1'b1; c_we[cl] <= 1'b1; c_addr[cl*21 +: 21] <= a; c_len[cl*9 +: 9] <= 9'd1; c_wdata[cl*32 +: 32] <= d; c_wmask[cl*2 +: 2] <= 2'b00;
    end endtask
    integer n_ordre = 0;                                 // cas ou le client 1 est bien acquitte apres
    task tour; input integer k_; input integer dec; input integer retenue; output integer bon; reg [20:0] x, y; integer n, t1, t2, p1; reg [31:0] lu, att; begin
        x = adr(k_ * 2 + 8); y = adr(k_ * 2 + 208);
        if (retenue) begin                               // 3 ecritures constantes de ligne entiere : directes, elles bouchent la sortie
            tient <= 1'b1;
            @(posedge clk); c_req[2] <= 1'b1; c_we[2] <= 1'b1; c_addr[42 +: 21] <= adr(2 * ZW + 8 * 8 * (k_ % 4)); c_len[18 +: 9] <= 9'd24; f_v <= 1'b1; f_c <= 16'h5A5A; f_m <= 2'b00; d2_v <= 1'b0;
            for (n = 0; n < 40; n = n + 1) begin @(posedge clk); if (c_ack[2]) c_req[2] <= 1'b0; end
            f_v <= 1'b0;
        end
        @(posedge clk); un_mot(2, x, 32'h22222222); d2_v <= 1'b1; d2_a <= y; d2_d <= 32'hD2D2D2D2;
        t1 = 9999; t2 = -1; p1 = 0;
        for (n = 0; n < 120; n = n + 1) begin
            @(posedge clk);
            if (c_ack[2] && t2 < 0) begin c_req[2] <= 1'b0; t2 = n; end
            if (n == dec && !p1) begin un_mot(1, y, 32'h11111111); p1 = 1; end
            if (c_ack[1]) begin c_req[1] <= 1'b0; if (t1 == 9999) t1 = n; end
            if (retenue && n == 40) tient <= 1'b0;
        end
        for (n = 0; n < 200; n = n + 1) begin @(posedge clk); if (c_ack[1]) c_req[1] <= 1'b0; end
        d2_v <= 1'b0;
        c_req[3] <= 1'b1; c_we[3] <= 1'b0; c_addr[63 +: 21] <= y; c_len[27 +: 9] <= 9'd1; lu = 32'hx;
        for (n = 0; n < 600; n = n + 1) begin @(posedge clk); if (c_ack[3]) c_req[3] <= 1'b0; if (c_rvalid[3]) lu = c_rdata; end
        att = (t2 >= 0 && t1 > t2) ? 32'h11111111 : 32'hD2D2D2D2;       // le dernier acquitte gagne ; sous retenue, le client 1 (prioritaire) peut l'etre avant
        n_ordre = n_ordre + (att === 32'h11111111);
        bon = (lu === att);
        if (!bon) $display("DIRIGE dec=%0d retenue=%0d : relecture de Y = %h (attendu %h ; ack client 1 a %0d, client 2 a %0d)", dec, retenue, lu, att, t1, t2);
    end endtask
    task dirige; integer dec, r, bon, ko; begin
        while (!init_done) @(posedge clk);
        repeat (20) @(posedge clk);
        ko = 0;
        for (r = 0; r < 2; r = r + 1) for (dec = 0; dec < 12; dec = dec + 1) begin tour(r * 12 + dec, dec, r, bon); if (!bon) ko = ko + 1; end
        if (ko == 0) $display("RESULTAT OK dirige (24 cas, dont %0d ou le client 1 est acquitte apres)", n_ordre);
        else begin $display("FAUTE dirige : %0d cas sur 24 : ecriture du client 1 ecrasee par le 2e plan d'une ecriture double acquittee avant", ko); $display("RESULTAT FAUTE dirige"); end
        $finish;
    end endtask

    // ---------------------------------------------------------------- scenario dirige 2 : indice pendant l'effacement des etiquettes
    //  Un seul h_v juste apres le reset (ligne H), puis, des init_done, le client 3 lit la ligne L (meme ensemble, autre etiquette).
    //  A lancer avec +latl=600 (memoire lente, ou calibration DDR3 en retard) : le retour de H arrive apres init_done.
    task dirige2; reg [20:0] h, l; integer n, k2, faux; begin
        h = adr(0); l = adr(ZW);
        repeat (5) @(posedge clk);
        h_v <= 1'b1; h_e <= 2'b01; h_a0 <= {h, 1'b0}; h_a1 <= 0; h_s0 <= 0; h_s1 <= 0; h_w <= 12'd16; h_r <= 12'd1;
        @(posedge clk); h_v <= 1'b0;
        while (!init_done) @(posedge clk);
        c_req[3] <= 1'b1; c_we[3] <= 1'b0; c_addr[63 +: 21] <= l; c_len[27 +: 9] <= 9'd8;
        k2 = 0; faux = 0;
        for (n = 0; n < 3000; n = n + 1) begin @(posedge clk);
            if (c_ack[3]) c_req[3] <= 1'b0;
            if (c_rvalid[3]) begin
                if (c_rdata !== rf[ZW + k2]) begin faux = faux + 1; if (faux == 1) $display("DIRIGE2 mot %0d lu %h, attendu %h (la ligne H contient %h)", k2, c_rdata, rf[ZW + k2], rf[k2]); end
                k2 = k2 + 1; end
        end
        if (faux == 0 && k2 == 8) $display("RESULTAT OK dirige");
        else begin $display("FAUTE dirige2 : %0d mots faux sur %0d lus apres un indice envoye pendant l'effacement", faux, k2); $display("RESULTAT FAUTE dirige"); end
        $finish;
    end endtask

    integer t_reset, nr, calme, o_dirige;
    initial begin
        etiq[0] = 0; etiq[1] = 1; etiq[2] = 2; etiq[3] = 5; etiq[4] = 512; etiq[5] = 1022;
        if (!$value$plusargs("graine=%d", graine)) graine = 1;
        if (!$value$plusargs("cycles=%d", cycles)) cycles = 40000;
        if (!$value$plusargs("reset=%d", o_reset)) o_reset = 1;
        if (!$value$plusargs("abandon=%d", o_abandon)) o_abandon = 1;
        if (!$value$plusargs("reel=%d", o_reel)) o_reel = 0;
        if (!$value$plusargs("ordre_d2=%d", o_ordre_d2)) o_ordre_d2 = 0;
        if (!$value$plusargs("coll=%d", o_coll)) o_coll = 0;
        if (!$value$plusargs("h_tot=%d", o_htot)) o_htot = 0;
        if (!$value$plusargs("trace=%d", o_trace)) o_trace = -1;
        if (!$value$plusargs("stop=%d", o_stop)) o_stop = 3;
        sd = graine * 7919 + 17;
        for (i = 0; i < 4; i = i + 1) begin att_max[i] = 0; n_req[i] = 0; n_mot_lu[i] = 0; n_mot_ec[i] = 0; end
        init_mem; raz;
        // +h_tot=1 : etiquettes a 0 au demarrage, comme apres configuration du FPGA (sinon X en simulation)
        if (o_htot || $test$plusargs("dirige=2")) for (i = 0; i < (1 << `LSV); i = i + 1) begin dut.t0[i] = 0; dut.t1[i] = 0; end
        repeat (20) @(posedge clk); @(negedge clk); rst_n = 1;
        if (!$value$plusargs("dirige=%d", o_dirige)) o_dirige = 0;
        if (o_dirige == 1) dirige;
        if (o_dirige == 2) dirige2;
        actif = 1; gen = 1;                                             // trafic tout de suite, avant init_done
        t_reset = o_reset ? 4000 + rnd(cycles) : cycles * 2;
        nr = 0;
        while (cyc < cycles) begin
            @(posedge clk);
            if (cyc >= t_reset && cycles - cyc > 3000) begin
                @(negedge clk); rst_n = 0; actif = 0; raz; n_reset = n_reset + 1;
                repeat (3000) @(posedge clk);                           // le modele DDR finit de rendre ses lectures
                init_mem; @(negedge clk); rst_n = 1; actif = 1;
                t_reset = cyc + 3000 + rnd(cycles);
            end
        end
        // vidange : plus de nouvelles demandes
        gen = 0; o_abandon = 0; calme = 0;
        while (calme < 2000) begin
            @(posedge clk);
            if (c_req == 0 && qr[1] >= qw[1] && qr[2] >= qw[2] && qr[3] >= qw[3] && s_r >= s_w && !reste(0) && repos && evd && !ev && !mv) calme = calme + 1; else calme = 0;
            if (cyc > cycles + 4 * CHIEN) begin faute("INTERBLOCAGE : la vidange ne finit pas", c_req, {repos, evd, dv}, 7); calme = 2000; end
        end
        calme = 0;                                      // le modele DDR finit (son "vide" est rarement vrai si tref est grand)
        while ((ddr.cv || ddr.fw != ddr.frr) && calme < CHIEN) begin @(posedge clk); calme = calme + 1; end
        if (ddr.cv || ddr.fw != ddr.frr) faute("modele DDR jamais vide", ddr.fw - ddr.frr, ddr.cv, 0);
        actif = 0;
        verif_finale;
        $display("BILAN graine=%0d cycles=%0d demandes=%0d,%0d,%0d,%0d mots_lus=%0d,%0d,%0d,%0d mots_ecrits=%0d,%0d,%0d constantes=%0d doubles=%0d indices=%0d resets=%0d abandons=%0d balayage_non_verifies=%0d",
            graine, cyc, n_req[0], n_req[1], n_req[2], n_req[3], n_mot_lu[0], n_mot_lu[1], n_mot_lu[2], n_mot_lu[3], n_mot_ec[1], n_mot_ec[2], n_mot_ec[3], n_fill, n_d2, n_h, n_reset, n_aband, n_scan_nv);
        $display("ATTENTE max (cycles) : client0=%0d client1=%0d client2=%0d client3=%0d", att_max[0], att_max[1], att_max[2], att_max[3]);
        $display("COLLISIONS dm : %0d avec ecriture, %0d sans demi-mot ecrit", n_coll, n_coll0);
        $display("MAXI wq=%0d vq=%0d on=%0d vf=%0d sf=%0d sm=%0d", m_wq, m_vq, m_on, m_vf, m_sf, m_sm);
        if (nerr == 0) $display("RESULTAT OK graine=%0d", graine); else $display("RESULTAT FAUTE graine=%0d", graine);
        $finish;
    end
endmodule
