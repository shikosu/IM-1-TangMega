// SIMULATION SEULEMENT : passage clk_core -> horloge utilisateur (deux FIFO asynchrones, pointeurs de Gray, 2 bascules) et modele de l'IP DDR3.
// Memes regles que gfxsim/modele_ip.v de l'agent « memoire » : ordre strict, 1 paquet de 256 bits par cycle a 100 MHz si la ligne est ouverte,
// LIGN sinon, donnees LATL cycles apres, TREF tous les 780, file de 8. Reglable : +latl +lign +tref +cpup (une demande du CPU toutes les cpup periodes).
`timescale 1ns/1ps
module fifo_as #(parameter integer W = 8, parameter integer A = 4) (input wclk, input rclk, input rst_n, input we, input [W-1:0] d, output pleine, output pres, input re, output [W-1:0] q);
    reg [W-1:0] m [0:(1<<A)-1]; reg [A:0] wb = 0, rb = 0, wg = 0, rg = 0, wg1 = 0, wg2 = 0, rg1 = 0, rg2 = 0;
    wire [A:0] wn = wb + (we & ~pleine), rn = rb + (re & pres);
    assign pleine = (wg == {~rg2[A:A-1], rg2[A-2:0]}), pres = (rg != wg2), q = m[rb[A-1:0]];
    always @(posedge wclk) if (!rst_n) begin wb <= 0; wg <= 0; rg1 <= 0; rg2 <= 0; end else begin if (we & ~pleine) m[wb[A-1:0]] <= d; wb <= wn; wg <= wn ^ (wn >> 1); rg1 <= rg; rg2 <= rg1; end
    always @(posedge rclk) if (!rst_n) begin rb <= 0; rg <= 0; wg1 <= 0; wg2 <= 0; end else begin rb <= rn; rg <= rn ^ (rn >> 1); wg1 <= wg; wg2 <= wg1; end
endmodule
// BANC : la memoire est celle de la puce du banc officiel (instance m plus haut), les bancs restent inchanges ; sinon un tableau local.
`ifdef BANC
 `define MDDR(w) m.mem[{w[9:8], w[20:10], w[7:0]}]
 `define DEMI 5.0
`else
 `define MDDR(w) mem[w]
 `define DEMI 3.7125
`endif
module ddr_modele (input clk, input rst_n, output reg pret, input m_v, input m_we, input [17:0] m_a, input [255:0] m_d, input [15:0] m_m, output m_r, output r_v, output [255:0] r_d, input r_r, output vide);
    reg uclk = 0; initial begin #3.3; forever #`DEMI uclk = ~uclk; end                 // clk = 10 ns ici pour 74,25 MHz : 100 MHz = 7,425 ns
    integer LATL, LIGN, LIGE, TREF, CPUP, HACH, GPA; integer gp = 0; initial begin if (!$value$plusargs("gpa=%d", GPA)) GPA = 0; if (!$value$plusargs("hach=%d", HACH)) HACH = 0; if (!$value$plusargs("latl=%d", LATL)) LATL = 30; if (!$value$plusargs("lign=%d", LIGN)) LIGN = 12; if (!$value$plusargs("lige=%d", LIGE)) LIGE = LIGN; if (!$value$plusargs("tref=%d", TREF)) TREF = 35; if (!$value$plusargs("cpup=%d", CPUP)) CPUP = 0; end
`ifndef BANC
    reg [31:0] mem [0:2097151];
`endif
    reg [20:0] aw; reg [31:0] vv;
    wire cp, cv; wire cw; wire [17:0] ca; wire [255:0] cd; wire [15:0] cm; wire cre;
    fifo_as #(.W(291), .A(4)) fc (.wclk(clk), .rclk(uclk), .rst_n(rst_n), .we(m_v), .d({m_we, m_a, m_d, m_m}), .pleine(cp), .pres(cv), .re(cre), .q({cw, ca, cd, cm}));
    assign m_r = ~cp;
    reg rv = 0; reg [255:0] rd; wire rp;
    fifo_as #(.W(256), .A(6)) fr (.wclk(uclk), .rclk(clk), .rst_n(rst_n), .we(rv), .d(rd), .pleine(rp), .pres(r_v), .re(r_r), .q(r_d));
    always @(posedge uclk) if (rv & rp) $display("ERREUR file de retour pleine");
    integer cyc = 0, libre = 0, rf = 0, c, x, der = 0, cn = 0, j, n_lu = 0, n_ec = 0, n_miss = 0; reg [7:0] ouv = 0; reg [15:0] lo [0:7];
    reg [255:0] fd [0:255]; integer ft [0:255]; reg [7:0] fw = 0, frr = 0; reg [255:0] t; reg cpv = 0; reg [17:0] cpa = 0; integer ini = 0;
    initial pret = 0;
    wire ok = (libre - cyc < 8) & pret;
    wire cps = cpv & (~cv | gp >= GPA);                                                  // +gpa=3 : arbitrage de mem_arb, 3 paquets GPU au plus apres chaque paquet CPU
    assign cre = cv & ok & ~cps; assign vide = ~cv & (libre <= cyc) & (fw == frr) & ~r_v;
    task ligne; input [2:0] b; input [15:0] l; input e; begin c = (libre > cyc) ? libre : cyc; x = (ouv[b] && lo[b] == l) ? 1 : e ? LIGE : LIGN; if (x != 1) n_miss = n_miss + 1; ouv[b] = 1; lo[b] = l; libre = c + x; end endtask
    always @(posedge uclk) begin
        cyc = cyc + 1; rv <= 0; if (ini < 200) ini = ini + 1; else pret <= rst_n;
        rf = rf + 1; if (rf >= 780) begin rf = 0; if (libre < cyc) libre = cyc; libre = libre + TREF; ouv = 0; end
        cn = cn + 1; if (CPUP != 0 && cn >= CPUP && !cpv) begin cn = 0; cpv <= 1; cpa <= $random; end
        if (cps & ok) begin cpv <= 0; gp = 0; ligne(cpa[9:7], {8'd1, cpa[17:10]}, 1'b0); end
        else if (cre) begin gp = gp + 1;
            ligne(HACH ? ca[9:7] ^ ca[12:10] ^ ca[15:13] : ca[9:7], {8'd0, ca[17:10]}, cw);
            if (cw) begin n_ec = n_ec + 1;
`ifdef BANC
                m.n_wrw = m.n_wrw + 1;                          // tb_g2dswap guette les ecritures dans la puce
`endif
                for (j = 0; j < 8; j = j + 1) begin aw = {ca, j[2:0]}; vv = `MDDR(aw); if (!cm[2*j]) vv[15:0] = cd[32*j +: 16]; if (!cm[2*j+1]) vv[31:16] = cd[32*j+16 +: 16]; `MDDR(aw) = vv; end end
            else begin n_lu = n_lu + 1; for (j = 0; j < 8; j = j + 1) begin aw = {ca, j[2:0]}; t[32*j +: 32] = `MDDR(aw); end fd[fw] = t; x = libre + LATL; if (x <= der) x = der + 1; der = x; ft[fw] = x; fw = fw + 1; end
        end
        if (frr != fw && ft[frr] <= cyc) begin rv <= 1; rd <= fd[frr]; frr = frr + 1; end
    end
endmodule
