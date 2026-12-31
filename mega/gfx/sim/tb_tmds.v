// Compare le codeur TMDS du portage a l'original (module renomme im1gfx_tmds_orig) : 256 octets x toutes les disparites atteignables, puis 2 millions de cycles au hasard.
//   sed 's/module im1gfx_tmds_encoder/module im1gfx_tmds_orig/' coeurs/gfx/tmds_gfx.v > o.v ; iverilog -g2012 -o t mega/gfx/tmds_gfx.v mega/gfx/sim/tb_tmds.v o.v && vvp t
`timescale 1ns/1ps
module tb_tmds;
    reg clk = 0; always #5 clk = ~clk; reg rst_n = 0, de = 0; reg [7:0] d = 0; reg [1:0] c = 0; wire [9:0] qa, qb;
    im1gfx_tmds_orig o(.clk(clk), .rst_n(rst_n), .d(d), .c(c), .de(de), .q(qa)); im1gfx_tmds_encoder n(.clk(clk), .rst_n(rst_n), .d(d), .c(c), .de(de), .q(qb));
    reg vu [-16:15]; integer k, i, err = 0, essais = 0, nk = 0, neuf = 1; reg signed [4:0] ck;
    initial begin for (k = -16; k < 16; k = k + 1) vu[k] = 0; vu[0] = 1; #22 rst_n = 1; @(negedge clk);
        while (neuf) begin neuf = 0;
            for (k = -16; k < 16; k = k + 1) if (vu[k]) for (i = 0; i < 256; i = i + 1) begin
                ck = k; o.cnt = ck; n.cnt = ck; de = 1; d = i; @(negedge clk); essais = essais + 1;
                if (qa !== qb || o.cnt !== n.cnt) begin err = err + 1; if (err < 5) $display("ECART k %0d d %h : %b %0d / %b %0d", k, d, qa, o.cnt, qb, n.cnt); end
                if (!vu[o.cnt]) begin vu[o.cnt] = 1; neuf = 1; end end end
        for (k = -16; k < 16; k = k + 1) nk = nk + vu[k];
        for (i = 0; i < 2000000; i = i + 1) begin d = $random; c = $random; de = ($random & 31) != 0; @(negedge clk); if (qa !== qb) err = err + 1; end
        if (err == 0) $display("OK tb_tmds : %0d disparites atteignables, %0d cas, 2000000 cycles au hasard", nk, essais); else $display("ECHEC tb_tmds : %0d ecarts", err); $finish; end
endmodule
