// im1m_pont_cpu seul : acces au hasard (lignes, lectures simples, ecritures) dans peu de paquets et beaucoup d'etiquettes en conflit, resets du CPU en plein acces, latence de
// l'IP au hasard. Chaque donnee est comparee a une memoire de reference. +graine=N +n=N +reset=0 : sans reset
`timescale 1ns/1ps
module tb_pont_cpu;
    parameter integer LI = 4;
    reg clk = 0, uclk = 0; always #19.841 clk = ~clk; initial begin #3; forever #5 uclk = ~uclk; end
    reg mr = 0, rst_n = 0, cal = 0; reg req = 0, we = 0, ln = 0; reg [21:0] ad = 0; reg [15:0] wd = 0;
    wire busy, ini, lw, lf; wire [15:0] rd; wire [1:0] lnn; wire [31:0] ld; wire qv, qw; wire [17:0] qa; wire [255:0] qd; wire [31:0] qm; reg re; reg prv = 0; reg [255:0] prd;
    im1m_pont_cpu #(.LI(LI)) u (.clk(clk), .mrst_n(mr), .rst_n(rst_n), .calib(cal), .req(req), .req_we(we), .req_addr(ad), .req_wdata(wd), .busy(busy), .rdata(rd), .init_done(ini), .req_ln(ln), .ln_we(lw), .ln_n(lnn), .ln_data(ld), .ln_fin(lf),
        .uclk(uclk), .urst_n(mr), .q_v(qv), .q_we(qw), .q_a(qa), .q_d(qd), .q_m(qm), .q_re(re & qv), .p_rv(prv), .p_rd(prd));
    // memoire simple : lectures dans l'ordre, latence 5 a 60
    reg [255:0] mem [0:262143]; reg [15:0] rf [0:4194303]; reg [255:0] f [0:63]; integer ft [0:63]; reg [5:0] fw = 0, fr = 0; integer uc = 0, j, lat = 20, dl = 0;
    always @(posedge uclk) begin uc = uc + 1; prv <= 0; re <= ($urandom % 100) < 70; if ($urandom % 200 == 0) lat = 5 + $urandom % 56;
        if (re & qv) if (qw) for (j = 0; j < 32; j = j + 1) begin if (!qm[j]) mem[qa][8*j +: 8] = qd[8*j +: 8]; end else begin f[fw] = mem[qa]; dl = (uc + lat > dl) ? uc + lat : dl + 1; ft[fw] = dl; fw = fw + 1; end
        if (fr != fw && ft[fr] <= uc) begin prv <= 1; prd <= f[fr]; fr = fr + 1; end end
    integer gr = 1, gu, n = 100000, i, e = 0, t, nl = 0, ne = 0, nr = 0, nrst = 0, sr = 1, h, sl = 0; reg [17:0] pk [0:15]; reg [3:0] vu; reg [21:0] x; reg stop; reg [1:0] k0; reg fin;
    task faute(input [8*30-1:0] s); begin e = e + 1; if (e < 6) $display("FAUTE %0s a %h (%0t)", s, x, $time); end endtask
    initial begin if ($value$plusargs("graine=%d", gr)) ; if ($value$plusargs("n=%d", n)) ; if ($value$plusargs("reset=%d", sr)) ; gu = gr; i = $urandom(gu);
        for (i = 0; i < 262144; i = i + 1) begin mem[i] = {8{$urandom}}; for (j = 0; j < 16; j = j + 1) begin mem[i][16*j +: 16] = mem[i][16*j +: 16] ^ (i * 7 + j * 4099); rf[i*16+j] = mem[i][16*j +: 16]; end end
        #100 mr = 1; rst_n = 1; #3000 cal = 1; for (i = 0; i < 16; i = i + 1) pk[i] = $urandom;
        for (i = 0; i < n; i = i + 1) begin
            if ($urandom % 50 == 0) begin h = $urandom % 16; pk[h] = ($urandom % 3 == 0) ? 18'h3FFFF : ($urandom % 2) ? pk[$urandom % 16] + 18'd1 : pk[$urandom % 16] ^ (18'd1 << (LI + $urandom % (18 - LI))); end
            if ($urandom % 3 == 0) repeat ($urandom % 12) @(posedge clk);
            #1 x = {pk[$urandom % 16], 4'd0} + $urandom % 40; we = ($urandom % 10) < 4; ln = ~we & ($urandom % 4 != 0); ad = x; wd = $urandom; req = 1; if (busy) faute("busy avant la demande");
            @(posedge clk); #1 req = 0; ad = $urandom; wd = we ? wd : 0; if (!busy) faute("busy ne monte pas"); if (we) rf[x] = wd; wd = $urandom;
            stop = sr && ($urandom % 100 == 0); h = $urandom % 20; vu = 0; t = 0; k0 = x[2:1]; fin = 0;
            while (busy && !(stop && t == h && !(we))) begin @(posedge clk); #1 t = ini ? t + 1 : 0; if (t > 400) begin faute("bloque"); $display("ECHEC tb_pont_cpu : bloque"); $finish; end
                if (lw) begin if (!ln) faute("ln_we sans ligne"); if (lnn !== k0) faute("ordre des morceaux"); k0 = k0 + 1; vu[lnn] = 1; if (ld !== {rf[{x[21:3], lnn, 1'b1}], rf[{x[21:3], lnn, 1'b0}]}) faute("ligne"); end
                if (lf) begin fin = 1; if (vu != 4'hF) faute("ln_fin trop tot"); end end
            if (busy) begin rst_n = 0; nrst = nrst + 1; repeat (1 + $urandom % 6) @(posedge clk); #1 rst_n = 1; @(posedge clk); #1; if (busy) faute("busy apres reset"); end
            else if (we) ne = ne + 1; else if (ln) begin nl = nl + 1; sl = sl + t; if (!fin || vu != 4'hF) faute("ligne incomplete"); end else begin nr = nr + 1; if (rd !== rf[x]) faute("lecture simple"); end
        end
        repeat (400) @(posedge clk); for (i = 0; i < 4194304; i = i + 1) if (mem[i >> 4][16*(i & 15) +: 16] !== rf[i]) begin x = i; faute("DDR3 a la fin"); end
        if (e == 0) $display("OK tb_pont_cpu graine %0d : %0d lignes (%0.1f cycles), %0d lectures, %0d ecritures, %0d resets", gr, nl, 1.0*sl/nl, nr, ne, nrst); else $display("ECHEC tb_pont_cpu graine %0d : %0d fautes", gr, e); $finish; end
endmodule
