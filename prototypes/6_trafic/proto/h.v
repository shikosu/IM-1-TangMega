// Banc de mesure de trafic : interpreteur + geometrie + triangles + lecteur de lignes 720p + fenetre du CPU, branches comme dans gfx_ref.v (5.7),
// devant une memoire au choix : MEM_SDRAM (im1gfx_sdram actuel), MEM_IDEAL, MEM_BLOC (intermediaire bloquant de latence L), MEM_DDR (prototype).
// +dir=D : D/cmds.hex (mots), D/mem.bin (2M mots de 32 bits, gros-boutiste, facultatif), D/meta.hex {n_cmd, base de l'image affichee (mot32), largeur, hauteur, x2}
// +scan=0/1  +win=0/1 (fenetre du CPU qui martele)  +trace=0/1  +L=n
`timescale 1ns/1ps
module h;
    reg clk = 0, rst_n = 0, rst_loc_n = 0;
    always #5 clk = ~clk;
    integer cyc = 0; always @(posedge clk) cyc <= cyc + 1;
    // ---- moteur + triangles ----
    reg cmd_we = 0; reg [15:0] cmd_d = 0;
    wire cmd_lost, cmd_unknown, busy, empty; wire [10:0] free; wire [15:0] pix_cnt;
    wire [15:0] st_state, st_key; wire [21:0] o_tb, o_zb; wire [15:0] o_tw, o_th;
    wire geo_rej, tw_we, tri_go, tri_busy, tri_tx; wire [4:0] tw_i; wire [15:0] tw_d;
    wire [1:0] tx_wl, tx_hl; wire lt_start, lt_pd, lt_v, tri_rdy, lt_l; wire [3:0] tx_sl;
    wire swap_wr; wire [5:0] swap_h; wire [15:0] swap_l;
    wire m_req, m_we; wire [20:0] m_addr; wire [8:0] m_len; wire [31:0] m_wdata; wire [1:0] m_wmask;
    wire t_req, t_we; wire [20:0] t_addr; wire [8:0] t_len; wire [31:0] t_wdata; wire [1:0] t_wmask; wire t_rej;
    wire [3:0] sd_ack, sd_wreq, sd_rv; wire [127:0] sd_rd; wire sd_init;
    reg vb_new = 0;
`ifdef INDICES
    wire t_hg, m_hg, m_fill, t_hp, m_hp, t_dz; wire [1:0] t_he, m_he; wire [21:0] t_h0, t_h1, m_h0, m_h1, m_s0, m_s1; wire [11:0] t_hw, t_hr, m_hw, m_hr; wire [15:0] m_fc; wire [1:0] m_fm;
    wire [20:0] t_a2; wire [31:0] t_d2; wire [2:0] tri_pix;
`else
    wire [1:0] tri_pix;
`endif
    im1gfx_moteur #(.BURST_MAX(64), .FONT_HEX("font_ref.hex")) u_moteur (
        .clk(clk), .rst_n(rst_n), .cmd_we(cmd_we), .cmd_d(cmd_d), .cmd_lost(cmd_lost), .cmd_unknown(cmd_unknown),
        .free(free), .busy(busy), .empty(empty), .rd_pix(1'b0), .pix_cnt(pix_cnt),
        .st_state(st_state), .st_key(st_key), .o_tb(o_tb), .o_zb(o_zb), .o_tw(o_tw), .o_th(o_th),
        .tw_we(tw_we), .tw_i(tw_i), .tw_d(tw_d), .tri_tx(tri_tx), .tri_go(tri_go), .tri_busy(tri_busy), .tri_rdy(tri_rdy), .geo_rej(geo_rej), .pix_add(tri_pix),
        .tx_wl(tx_wl), .tx_hl(tx_hl), .tx_sl(tx_sl), .lt_start(lt_start), .lt_pd(lt_pd), .lt_v(lt_v), .lt_l(lt_l),
        .swap_wr(swap_wr), .swap_h(swap_h), .swap_l(swap_l), .swap_pend(1'b0), .vb_new(1'b1),
`ifdef INDICES
        .h_go(m_hg), .h_e(m_he), .h_a0(m_h0), .h_a1(m_h1), .h_s0(m_s0), .h_s1(m_s1), .h_w(m_hw), .h_r(m_hr), .h_pas(m_hp), .fill(m_fill), .fill_c(m_fc), .fill_m(m_fm),
`endif
        .req(m_req), .we(m_we), .addr(m_addr), .len(m_len), .ack(sd_ack[2] & ~tri_busy), .wreq(sd_wreq[2] & ~tri_busy),
        .wdata(m_wdata), .wmask(m_wmask), .rvalid(sd_rv[2] & ~tri_busy), .rdata(sd_rd[95:64]));
    im1gfx_tri #(.BURST_MAX(64)) u_tri (
        .clk(clk), .rst_n(rst_n), .tw_we(tw_we), .tw_i(tw_i), .tw_d(tw_d), .tx(tri_tx), .go(tri_go), .rdy(tri_rdy), .busy(tri_busy),
        .st(st_state), .tb(o_tb), .zb(o_zb), .tW(o_tw), .tH(o_th),
        .tx_wl(tx_wl), .tx_hl(tx_hl), .tx_sl(tx_sl), .lt_start(lt_start), .lt_pd(lt_pd), .lt_v(lt_v), .lt_l(lt_l),
        .rej(t_rej), .pix_add(tri_pix),
`ifdef INDICES
        .h_go(t_hg), .h_e(t_he), .h_a0(t_h0), .h_a1(t_h1), .h_w(t_hw), .h_r(t_hr), .h_pas(t_hp), .dz2(t_dz), .addr2(t_a2), .wdata2(t_d2),
`endif
        .req(t_req), .we(t_we), .addr(t_addr), .len(t_len), .ack(sd_ack[2]), .wreq_in(sd_wreq[2]),
        .wdata(t_wdata), .wmask(t_wmask), .rvalid_in(sd_rv[2]), .rdata(sd_rd[95:64]));
    // ---- balayage 720p : le vrai lecteur de lignes, et une cadence de lignes de 1 650 cycles (clk_pix = clk_core = 74,25 MHz) ----
    reg scan_on = 0, go_tgl = 0, snap = 0; wire b_req; wire [20:0] b_addr; wire [8:0] b_len; wire b_bsy, b_done; wire [43:0] geo; wire geo_ok;
    wire lb_we; wire [31:0] lb_data; wire [9:0] lb_idx; wire lb_buf;
    reg [31:0] meta [0:15];
    im1gfx_fetch #(.H_ACT(1280), .H_TOT(1650), .V_ACT(720), .V_TOT(750)) u_fetch (
        .clk(clk), .rst_n(rst_n), .r_disp({1'b0, meta[4][0], 2'b01}), .r_base_h(meta[1][20:15]), .r_base_l({meta[1][14:0], 1'b0}), .r_w(meta[2][15:0]), .r_h(meta[3][15:0]),
        .snap(snap), .geo(geo), .geo_ok(geo_ok), .go_tgl(go_tgl), .done_tgl(b_done), .hold(1'b0), .bsy(b_bsy),
        .req(b_req), .addr(b_addr), .len(b_len), .ack(sd_ack[0]), .rvalid(sd_rv[0]), .rdata(sd_rd[31:0]),
        .lb_we(lb_we), .lb_buf(lb_buf), .lb_idx(lb_idx), .lb_data(lb_data));
    integer hc = 0, vc = 0, ndone = 0, late = 0, sline; reg done_d = 0; reg [63:0] hscan = 64'hcbf29ce484222325;
    wire x2 = meta[4][0];
    always @(posedge clk) if (scan_on) begin
        snap <= 0; done_d <= b_done;
        if (lb_we) hscan <= (hscan ^ lb_data) * 64'h100000001b3;
        if (b_done != done_d) ndone = ndone + 1;
        if (hc == 1649) begin
            hc <= 0; vc <= (vc == 749) ? 0 : vc + 1;
            // vc 0-29 : blanking ; snap a la ligne 0 ; 1re ligne affichee : 25 (5 lignes de porche)
            if (vc == 749) begin snap <= 1; ndone = 0; end
            if (vc + 1 >= 25 && vc + 1 < 745) begin
                sline = (vc + 1 - 25) >> x2;
                if (sline < meta[3] && (!x2 || !((vc + 1 - 25) & 1))) begin
                    if (sline != 0) go_tgl <= ~go_tgl;
                    if (ndone <= sline) begin late = late + 1; end
                end
            end
        end else hc <= hc + 1;
    end
    // ---- fenetre du CPU : la logique de gfx_ref.v ; source : martelement (rafales d'ecritures puis une lecture, au rythme du CPU) ----
    reg win_on = 0, win_req = 0, win_we = 0, win_busy = 0; reg [20:0] win_a = 0; reg [15:0] win_d = 0; reg [1:0] win_m = 3;
    integer wk = 0, wt = 0, nww = 0, nwr = 0, sww = 0, swr = 0, mww = 0, mwr = 0, wt0 = 0, wgap = 9; reg [31:0] lfsr = 32'h1234567;
    reg [63:0] hwin = 64'hcbf29ce484222325;
    always @(posedge clk) begin
        if (win_on && !win_busy && !win_req) begin
            if (wt >= wgap) begin                                     // un acces toutes les ~3 periodes du CPU a 25,2 MHz
                wt <= 0; lfsr <= {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
                win_req <= 1; win_busy <= 1; win_we <= (wk % 8 != 7);
                win_a <= 21'h1F0000 + ((wk % 8 != 7) ? (wk & 4095) >> 1 : ((wk - 4) & 4095) >> 1); win_m <= wk[0] ? 2'b01 : 2'b10; win_d <= lfsr[15:0];
                wk <= wk + 1; wt0 <= cyc;
            end else wt <= wt + 1;
        end
        if (sd_ack[1]) win_req <= 0;
        if (win_busy && (win_we ? sd_wreq[1] : sd_rv[1])) begin
            win_busy <= 0;
            if (win_we) begin nww = nww + 1; sww = sww + cyc - wt0; if (cyc - wt0 > mww) mww = cyc - wt0; end
            else begin nwr = nwr + 1; swr = swr + cyc - wt0; if (cyc - wt0 > mwr) mwr = cyc - wt0; hwin <= (hwin ^ sd_rd[63:32]) * 64'h100000001b3; end
        end
    end
    // ---- la memoire ----
    wire [3:0]   c_req   = {1'b0, tri_busy ? t_req : m_req, win_req, b_req};
    wire [3:0]   c_we    = {1'b0, tri_busy ? t_we : m_we, win_we, 1'b0};
    wire [83:0]  c_addr  = {21'd0, tri_busy ? t_addr : m_addr, win_a, b_addr};
    wire [35:0]  c_len   = {9'd1, tri_busy ? t_len : m_len, 9'd1, b_len};
    wire [127:0] c_wdata = {32'd0, tri_busy ? t_wdata : m_wdata, {win_d, win_d}, 32'd0};
    wire [7:0]   c_wmask = {2'b00, tri_busy ? t_wmask : m_wmask, win_m, 2'b00};
    integer LAT = 0;
    reg vide = 0; wire vide_ok;                              // fin de mesure : vider les caches (MEM_DDR)
`ifdef MEM_SDRAM
    assign vide_ok = 1;
    wire [31:0] rd1; assign sd_rd = {4{rd1}};
    wire cke, cs_n, ras_n, cas_n, we_n, oe; wire [10:0] sa; wire [1:0] sba; wire [3:0] dqm; wire [31:0] dqo, dqi;
    im1gfx_sdram #(.CLK_HZ(74_250_000), .INIT_US(1)) u_mem (.clk(clk), .rst_n(rst_loc_n), .cal(3'b100), .init_done(sd_init), .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_len(c_len),
        .c_ack(sd_ack), .c_wreq(sd_wreq), .c_wdata(c_wdata), .c_wmask(c_wmask), .c_rvalid(sd_rv), .c_rdata(rd1),
        .sd_cke(cke), .sd_cs_n(cs_n), .sd_ras_n(ras_n), .sd_cas_n(cas_n), .sd_we_n(we_n), .sd_addr(sa), .sd_ba(sba), .sd_dqm(dqm), .sd_dq_i(dqi), .sd_dq_o(dqo), .sd_dq_oe(oe));
    puce_legere u_puce (.clk(clk), .cs_n(cs_n), .ras_n(ras_n), .cas_n(cas_n), .we_n(we_n), .a(sa), .ba(sba), .dqm(dqm), .d(dqo), .q(dqi));
    `define MEMOIRE u_puce.mem
`endif
`ifdef MEM_IDEAL
    assign vide_ok = 1;
    mem_ideal u_mem (.clk(clk), .rst_n(rst_loc_n), .init_done(sd_init), .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_len(c_len), .c_ack(sd_ack), .c_wreq(sd_wreq),
        .c_wdata(c_wdata), .c_wmask(c_wmask), .c_rvalid(sd_rv), .c_rdata4(sd_rd));
    `define MEMOIRE u_mem.mem
`endif
`ifdef MEM_DDR
    `include "tb/mem_ddr_inst.v"
`endif
    // ---- trace : une ligne par rafale acceptee : client cyc_demande cyc_ack we adresse longueur genre no_commande ; puis les masques des ecritures ----
    integer ft = 0, trace = 0, ncmdx = 0; reg [3:0] rq_d = 0; integer t_dem [0:3]; integer ip; reg wq_d = 0; reg [7:0] wn = 0;
    function [3:0] genre; input x; reg [7:0] hc8; begin hc8 = u_moteur.hdr[15:8];
        if (tri_busy) genre = {2'b00, u_tri.rq};             // 0 Z lu, 1 couleur lue, 2 couleur ecrite, 3 Z ecrit
        else if (u_moteur.lact) genre = 13;                  // liste de CALL
        else case (hc8)
            8'h02: genre = u_moteur.cl_z ? 5 : 4;  8'h03: genre = 6;  8'h0B: genre = 7;  8'h04, 8'h1F: genre = 8;
            8'h05: genre = m_we ? 11 : u_moteur.bx_dst ? 10 : 9;  8'h15: genre = 12; default: genre = 15; endcase end endfunction
    // ---- comptes de cycles (moteur occupe) ----
    integer n_busy = 0, n_tri = 0, n_att = 0, n_att0 = 0, n_att1 = 0, n_attr = 0, n_dat = 0, n_xfer = 0, n_raf = 0, n_lu = 0, n_ec = 0, n_dem0 = 0;
    reg mesure = 0; integer cyc0 = 0;
    integer kn [0:15], km [0:15]; integer npix = 0;
    initial for (ip = 0; ip < 16; ip = ip + 1) begin kn[ip] = 0; km[ip] = 0; end
    always @(posedge clk) begin
        rq_d <= c_req & ~sd_ack;
        for (ip = 0; ip < 4; ip = ip + 1) if (c_req[ip] & ~rq_d[ip]) t_dem[ip] = cyc;
        wq_d <= sd_wreq[2];
        if (mesure) begin
            if (u_moteur.sh[2] && u_moteur.ishdr) begin ncmdx = ncmdx + 1; if (trace) $fdisplay(ft, "H %0d %h %0d %0d %0d", cyc, u_moteur.fqm, o_tb, o_zb, o_tw); end
            if (busy) begin
                n_busy = n_busy + 1; if (tri_busy) n_tri = n_tri + 1;
                if (sd_rv[2] | sd_wreq[2]) n_dat = n_dat + 1;
                else if (c_req[2]) begin
                    n_att = n_att + 1;
`ifdef MEM_SDRAM
                    if (u_mem.st == 5 && u_mem.b_port == 0) n_att0 = n_att0 + 1;            // la memoire sert le balayage
                    else if (u_mem.st == 5 && u_mem.b_port == 1) n_att1 = n_att1 + 1;       // la fenetre
                    else if (u_mem.st == 6) n_attr = n_attr + 1;                           // rafraichissement
`endif
                end
            end
            if (sd_wreq[2]) begin n_ec = n_ec + 1; end
            if (sd_rv[2]) n_lu = n_lu + 1;
            for (ip = 0; ip < 4; ip = ip + 1) if (sd_ack[ip]) begin
                if (ip == 2) begin n_raf = n_raf + 1; kn[genre(0)] = kn[genre(0)] + 1; km[genre(0)] = km[genre(0)] + c_len[18 +: 9]; end
                if (trace) $fdisplay(ft, "%0d %0d %0d %0d %h %0d %0d %0d", ip, t_dem[ip], cyc, c_we[ip], c_addr[ip*21+:21], c_len[ip*9+:9], ip == 2 ? genre(0) : 14, ncmdx);
            end
            if (trace && wq_d) $fdisplay(ft, "M%0d", tri_busy ? t_wmask : m_wmask);
            if (wq_d) npix = npix + (tri_busy ? (!t_wmask[0]) + (!t_wmask[1]) : (!m_wmask[0]) + (!m_wmask[1]));
        end
        if (cmd_lost) $display("ERREUR mot perdu");
    end
    // ---- deroulement ----
    reg [15:0] cmds [0:1048575]; integer ncmd, i, fd, r; reg [1023:0] dir; reg [2047:0] fn; reg [63:0] hh; integer scan = 0, win = 0, maxc = 0, npro = 0;
    initial begin
        if (!$value$plusargs("dir=%s", dir)) $finish;
        if (!$value$plusargs("scan=%d", scan)) scan = 0;
        if (!$value$plusargs("win=%d", win)) win = 0;
        if (!$value$plusargs("trace=%d", trace)) trace = 0;
        if (!$value$plusargs("wgap=%d", wgap)) wgap = 9;
        if (!$value$plusargs("L=%d", LAT)) LAT = 20;
        for (i = 0; i < 16; i = i + 1) meta[i] = 0;
        $sformat(fn, "%0s/meta.hex", dir); $readmemh(fn, meta);
        $sformat(fn, "%0s/cmds.hex", dir); $readmemh(fn, cmds);
        ncmd = meta[0]; npro = meta[5];
        for (i = 0; i < 2097152; i = i + 1) `MEMOIRE[i] = {i[15:0], ~i[20:5]};
        if ($test$plusargs("nomem")) ; else $sformat(fn, "%0s/mem.bin", dir); fd = $fopen(fn, "rb"); if (fd) begin r = $fread(`MEMOIRE, fd); $fclose(fd); end
        if (trace) begin if (!$value$plusargs("tf=%s", fn)) $sformat(fn, "%0s/trace.txt", dir); ft = $fopen(fn, "w"); end
        #1000 rst_loc_n = 1; rst_n = 1;
        while (!sd_init) @(posedge clk);
        repeat (400) @(posedge clk);
        i = 0;
        while (i < npro) begin @(negedge clk); if (free > 2) begin cmd_we = 1; cmd_d = cmds[i]; i = i + 1; end else cmd_we = 0; end   // prologue (etat), pas mesure
        @(negedge clk); cmd_we = 0; repeat (6) @(posedge clk); while (busy || !empty) @(posedge clk);
        scan_on = scan; win_on = win; vc = 20; hc = 1600; if (scan) begin @(negedge clk) ; force snap = 1; @(negedge clk); release snap; end
        repeat (2 * 1650) @(posedge clk);
        mesure = 1; cyc0 = cyc;
        while (i < ncmd) begin @(negedge clk); if (free > 2) begin cmd_we = 1; cmd_d = cmds[i]; i = i + 1; end else cmd_we = 0; end
        @(negedge clk); cmd_we = 0; repeat (6) @(posedge clk);
        while (busy || !empty) @(posedge clk);
        if (trace) $fdisplay(ft, "F %0d", cyc);
        mesure = 0; win_on = 0; scan_on = 0;
        $display("CYC %0d occupe %0d tri %0d donnees %0d attente %0d dont_balayage %0d dont_fenetre %0d dont_rafr %0d rafales %0d lus %0d ecrits %0d pixels16 %0d cmds %0d late %0d",
                 cyc - cyc0, n_busy, n_tri, n_dat, n_att, n_att0, n_att1, n_attr, n_raf, n_lu, n_ec, npix, ncmdx, late);
        for (ip = 0; ip < 16; ip = ip + 1) if (kn[ip]) $display("  GENRE %0d rafales %0d mots %0d", ip, kn[ip], km[ip]);
        if (win) $display("  FENETRE ecr n %0d moy %0d max %0d ; lect n %0d moy %0d max %0d ; h %h", nww, sww / (nww + (nww == 0)), mww, nwr, swr / (nwr + (nwr == 0)), mwr, hwin);
        repeat (2000) @(posedge clk);
        vide = 1; @(posedge clk); while (!vide_ok) @(posedge clk); repeat (3000) @(posedge clk);
        hh = 64'hcbf29ce484222325;
        for (i = 0; i < 2097152; i = i + 1) if (!(win && i >= 21'h1F0000 && i < 21'h1F0800)) hh = {hh[62:0], hh[63]} + `MEMOIRE[i];
        $display("HASH %h", hh);
        if (trace) $fclose(ft);
        $finish;
    end
    initial begin if (!$value$plusargs("maxc=%d", maxc)) maxc = 60_000_000; #1; while (cyc < maxc) @(posedge clk); $display("ECHEC trop long ; sh %h", u_moteur.sh); $finish; end
endmodule
