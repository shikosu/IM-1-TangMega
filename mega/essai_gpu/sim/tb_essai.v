// SIMULATION : essai_top en entier (reglages reduits), l'UART est decode et affiche. +images=N : arret apres N images jugees ; +trop=ms : garde-fou.
`timescale 1ns/1ps
module tb_essai;
  reg clk50 = 0; always #10 clk50 = ~clk50; reg btn_n = 1; wire tx, led; wire [31:0] dq; wire [3:0] dqs, dqsn;
  essai_top #(.SELFTEST_WORDS(4096), .PERIODE_UART(60000), .CPU_LN(8)) dut (.clk50(clk50), .btn_n(btn_n), .uart_tx(tx), .led_n(led), .ddr_dq(dq), .ddr_dqs(dqs), .ddr_dqs_n(dqsn));
  integer im = 2, trop = 60, k; reg [8*110:1] l = 0; reg [7:0] c;
  initial begin forever begin @(negedge tx); #(8680 * 1.5); for (k = 0; k < 8; k = k + 1) begin c[k] = tx; #8680; end if (c == 13) begin $display("%0t us | %0s", $time / 1000000, l); l = 0; end else if (c != 10) l = {l, c}; end end
  initial begin if ($value$plusargs("images=%d", im)); if ($value$plusargs("trop=%d", trop)); force dut.rc = 17'h10000;
    fork begin wait (dut.n_ok + dut.n_faux >= im); #100000; end begin repeat (trop) #1000000; $display("ECHEC : trop long (instruction %0d)", dut.u_seq.pc); end join_any
    $display("autotest %0d images justes %0d fausses %0d registres %0d retard %0d lien %0d ; CPU %0d lus %0d faux ; ecritures IP %0d violations %0d ; somme %h", dut.autotest, dut.n_ok, dut.n_faux, dut.n_reg, dut.n_tard, dut.n_lien, dut.n_lu, dut.c_faux, dut.u_ddr3.m.ne, dut.u_ddr3.m.vio, dut.somme);
    if (dut.n_ok >= im && dut.autotest == 1 && !dut.faute && dut.c_faux == 0 && dut.n_lu > 100 && dut.u_ddr3.m.vio == 0) $display("OK essai_top"); else $display("ECHEC essai_top");
    $finish; end
endmodule
