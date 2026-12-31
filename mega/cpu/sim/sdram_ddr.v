// SIMULATION SEULEMENT : im1r_sdram remplace par le vrai pont du portage + le vrai arbitre + un modele de l'IP DDR3. La memoire est celle de la puce du banc
// (« chip », em638325_model), pour que les bancs officiels de coeurs/ (tb_cpu_rapide.v) lisent et comparent comme avant. Les rafraichissements sont comptes dedans.
//   macros : GPUR = N : charge du GPU, 8 paquets toutes les N periodes de 100 MHz (0 : aucune) ; LATL = latence de lecture ; LIC = log2 des paquets du cache
`timescale 1ns/1ps
`ifndef GPUR
 `define GPUR 0
`endif
`ifndef LATL
 `define LATL 26
`endif
`ifndef LIC
 `define LIC 11
`endif
`ifndef AVANCE
 `define AVANCE 1
`endif
module im1r_sdram #(parameter integer LIGNE = 0, CLK_HZ = 25_200_000, CAS_LAT = 2, SDCLK_INV = 1) (
    input wire clk, rst_n, req, req_we, input wire [21:0] req_addr, input wire [15:0] req_wdata, output busy, output [15:0] rdata, output init_done, input wire [1:0] rd_extra,
    input wire req_ln, output ln_we, output [1:0] ln_n, output [31:0] ln_data, output ln_fin,
    output sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, output [10:0] sd_addr, output [1:0] sd_ba, output [3:0] sd_dqm, input wire [31:0] sd_dq_i, output [31:0] sd_dq_o, output sd_dq_oe);
    assign {sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n} = 5'b10111; assign sd_addr = 0; assign sd_ba = 0; assign sd_dqm = 15; assign sd_dq_o = 0; assign sd_dq_oe = 0;
    reg uclk = 0; initial begin #3.3; forever #5 uclk = ~uclk; end
    reg mrst_n = 0; initial begin #1; mrst_n = 0; #200 mrst_n = 1; end                                      // mise en marche
    reg cal = 0, c1 = 0, c2 = 0; initial #20000 cal = 1; always @(posedge clk) begin c1 <= cal; c2 <= c1; end
    wire gv, gw; wire [17:0] ga; wire [255:0] gd, prd; wire [31:0] gm; wire [1:0] prv, pre;
    im1m_pont_cpu #(.LI(`LIC), .AVANCE(`AVANCE)) u_pont (.clk(clk), .mrst_n(mrst_n), .rst_n(rst_n), .calib(c2), .req(req), .req_we(req_we), .req_addr(req_addr), .req_wdata(req_wdata), .busy(busy), .rdata(rdata),
        .init_done(init_done), .req_ln(req_ln), .ln_we(ln_we), .ln_n(ln_n), .ln_data(ln_data), .ln_fin(ln_fin), .uclk(uclk), .urst_n(mrst_n), .q_v(gv), .q_we(gw), .q_a(ga), .q_d(gd), .q_m(gm),
        .q_re(pre[0]), .p_rv(prv[0]), .p_rd(prd));
    reg xv = 0; reg [17:0] xa = 0; integer xn = 0, xk = 0;                                                  // charge du GPU
    always @(posedge uclk) if (cal) begin xn = xn + 1; if (xv && pre[1]) begin xa <= xa + 1; xk = xk - 1; if (xk == 0) xv <= 0; end else if (`GPUR != 0 && !xv && xn >= `GPUR) begin xn = 0; xv <= 1; xk = 8; xa <= $random; end end
    wire ce, we_; wire [2:0] cmd; wire [28:0] ad; wire [255:0] wd; wire [31:0] wm; reg [255:0] rd = 0; reg rv = 0, h1 = 0, h2 = 0;
    im1m_arb u_arb (.uclk(uclk), .urst_n(mrst_n), .pret(cal), .p_v({xv, gv}), .p_we({1'b0, gw}), .p_a({1'b1, xa, 1'b0, ga}), .p_d({256'd0, gd}), .p_m({32'd0, gm}), .p_re(pre), .p_rv(prv), .p_rd(prd),
        .cmd_ready(cal & h1 & (libre - cyc < 8)), .wr_data_rdy(h2), .cmd(cmd), .cmd_en(ce), .addr(ad), .wr_data(wd), .wr_data_en(we_), .wr_data_mask(wm), .rd_data(rd), .rd_data_valid(rv));
    integer cyc = 0, libre = 0, rf = 0, c, x, der = 0, j; reg [14:0] lo [0:7]; reg [7:0] ouv = 0; reg [255:0] fd [0:255]; integer ft [0:255]; reg [7:0] fw = 0, fr = 0;
    wire [18:0] b = {ad[18:10], ad[27:25], ad[9:3]}; reg [20:0] w; reg [255:0] t; reg [31:0] v;
    always @(posedge uclk) begin cyc = cyc + 1; rv <= 0; h1 <= ($urandom % 100) >= 5; h2 <= ($urandom % 100) >= 5;
        rf = rf + 1; if (rf >= 780) begin rf = 0; if (libre < cyc) libre = cyc; libre = libre + 28; ouv = 0; chip.n_ref = chip.n_ref + 1; end
        if (ce) begin c = (libre > cyc) ? libre : cyc; x = (ouv[ad[27:25]] && lo[ad[27:25]] == ad[24:10]) ? 1 : (cmd == 0) ? 10 : 7; ouv[ad[27:25]] = 1; lo[ad[27:25]] = ad[24:10]; libre = c + x; t = 0;
            if (!b[18]) for (j = 0; j < 8; j = j + 1) begin w = {b[17:0], j[2:0]}; v = chip.mem[{w[9:8], w[20:10], w[7:0]}];
                if (cmd == 0) begin if (!wm[j*4]) v[15:0] = wd[j*32 +: 16]; if (!wm[j*4+2]) v[31:16] = wd[j*32+16 +: 16]; if (wm[j*4 +: 4] != 4'hF) chip.mem[{w[9:8], w[20:10], w[7:0]}] = v; end else t[j*32 +: 32] = v; end
            if (cmd != 0) begin fd[fw] = t; x = libre + `LATL; if (x <= der) x = der + 1; der = x; ft[fw] = x; fw = fw + 1; end end
        if (fr != fw && ft[fr] <= cyc) begin rv <= 1; rd <= fd[fr]; fr = fr + 1; end end
    // duree de busy par type de demande
    integer nl = 0, sl = 0, xl = 0, ne = 0, se = 0, nr = 0, sr = 0, tm = 0, cp = 0, cp0 = 0; reg [1:0] ty = 0; reg bq = 0;
    always @(posedge clk) begin cp = cp + 1; bq <= busy; if (req) begin if (cp0 == 0) cp0 = cp; tm = 0; ty = req_we ? 2 : req_ln ? 0 : 1; end else if (busy) tm = tm + 1;
        if (bq && !busy) case (ty) 0: begin nl = nl + 1; sl = sl + tm; if (tm > xl) xl = tm; end 2: begin ne = ne + 1; se = se + tm; end default: begin nr = nr + 1; sr = sr + tm; end endcase end
    final $display("BILAN CPU : %0d cycles depuis la 1re demande ; %0d lignes, %0.1f cycles (max %0d) ; %0d ecritures %0.1f ; %0d lectures simples %0.1f", cp - cp0, nl, nl ? 1.0*sl/nl : 0.0, xl, ne, ne ? 1.0*se/ne : 0.0, nr, nr ? 1.0*sr/nr : 0.0);
endmodule
