// Son au format du PT8211 (justifie a droite, sans retard) : im1r_audio du portage relu par un modele simple du convertisseur (registre a decalage sur BCK montant, verrouille
// a chaque changement de WS). 600 echantillons 8 bits au hasard, volume 0 puis 3 ; les deux voies doivent rendre la meme valeur signee.
`timescale 1ns/1ps
module tb_son;
    reg clk = 0; always #19.841 clk = ~clk; reg rst_n = 0; reg cw = 0, dw = 0; reg [7:0] cd = 0; reg [15:0] dd = 0; wire b, w, d; wire [15:0] st;
    im1r_audio u (.clk(clk), .rst_clk_n(rst_n), .rst_n(rst_n), .ctrl_we(cw), .ctrl_wdata(cd), .data_we(dw), .data_wdata(dd), .stat_re(1'b0), .ctrl_q(), .stat_q(st), .bclk(b), .ws(w), .din(d), .pa_en());
    reg [15:0] sh = 0, g = 0; reg wp = 0; reg [15:0] at [0:4095]; integer na = 0, nr = 0, err = 0, i, deb = 0, vol; reg [7:0] o;
    always @(posedge b) begin sh = {sh[14:0], d}; end
    always @(w) if (rst_n) begin #1 if (w) g = sh;                                    // fin de la 1re moitie de trame
        else begin if (g !== sh) begin err = err + 1; if (err < 5) $display("voies differentes %h %h", g, sh); end
            if (deb == 0 && na > 0 && sh === at[0] && sh !== 0) deb = 1;
            if (deb && nr < na) begin if (sh !== at[nr]) begin err = err + 1; if (err < 5) $display("echantillon %0d : %h, attendu %h", nr, sh, at[nr]); end nr = nr + 1; end end end
    task mot(input [15:0] v); begin @(negedge clk) dd = v; dw = 1; @(negedge clk) dw = 0; for (i = 0; i < 2; i = i + 1) begin o = i ? v[7:0] : v[15:8]; at[na] = $signed({~o[7], o[6:0], 8'h00}) >>> vol; na = na + 1; end end endtask
    initial begin #200 rst_n = 1; vol = 0; mot(16'hC040); repeat (149) mot($random); @(negedge clk) cd = 8'h03; cw = 1; @(negedge clk) cw = 0; wait (nr == 300); #1000;
        @(negedge clk) cd = 8'h80; cw = 1; @(negedge clk) cw = 0; na = 0; nr = 0; deb = 0; vol = 3; #400000 mot(16'hC040); repeat (149) mot($random); @(negedge clk) cd = 8'h33; cw = 1; @(negedge clk) cw = 0; wait (nr == 300);
        if (err == 0) $display("OK tb_son : 600 echantillons justes au format du PT8211"); else $display("ECHEC tb_son : %0d erreurs", err); $finish; end
    initial begin #200_000_000 $display("ECHEC tb_son : bloque, %0d sur %0d", nr, na); $finish; end
endmodule
