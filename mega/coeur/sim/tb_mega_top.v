// mega_top au complet (PLL, HDMI et IP simules par bouchons.v) : invite du moniteur sur l'UART, commande tapee par l'UART, broches de repos, LED.
`timescale 1ns/1ps
module tb_mega_top;
    localparam real BIT = 219 * 39.683; reg clk50 = 0; always #10 clk50 = ~clk50;
    reg rx = 1; reg [2:0] btn_n = 3'b111; wire tx, led_n, sck, cmd, cs_n, bck, ws, din, pa_n, dir; wire [7:0] pm; tri1 [31:0] dq; tri1 [3:0] dqs, dqsn; tri0 a1, b1, a2, b2;
    mega_top #(.SELFTEST_WORDS(4096), .USB_MS_TICKS(300), .REBOND(8)) dut (.clk50(clk50), .btn_n(btn_n), .uart_tx(tx), .uart_rx(rx), .led_n(led_n), .pmod_led_n(pm), .sd_clk(sck), .sd_cmd(cmd), .sd_dat3(cs_n), .sd_dat0(1'b1),
        .hp_bck(bck), .hp_ws(ws), .hp_din(din), .pa_en_n(pa_n), .usb1_dp(a1), .usb1_dm(b1), .usb2_dp(a2), .usb2_dm(b2), .hdmi_dir(dir), .tmds_d_p(), .tmds_d_n(), .tmds_clk_p(), .tmds_clk_n(),
        .ddr_addr(), .ddr_bank(), .ddr_cs(), .ddr_ras(), .ddr_cas(), .ddr_we(), .ddr_ck(), .ddr_ck_n(), .ddr_cke(), .ddr_odt(), .ddr_reset_n(), .ddr_dm(), .ddr_dq(dq), .ddr_dqs(dqs), .ddr_dqs_n(dqsn));
    reg [7:0] tl [0:4095], cur; integer n = 0, b, err = 0, t, i, n0;
    always begin wait (tx == 0); #(BIT/2); for (b = 0; b < 8; b = b + 1) begin #(BIT); cur[b] = tx; end #(BIT); tl[n] = cur; n = n + 1; end
    task invite(input integer d); begin t = 0; while (!(n >= d + 2 && tl[n-2] == ">" && tl[n-1] == " ") && t < 20000) begin #(BIT); t = t + 1; end if (t >= 20000) begin err = err + 1; $display("ECHEC : pas d'invite apres l'octet %0d", d); end end endtask
    task tape(input [7:0] c); begin rx = 0; #(BIT); for (i = 0; i < 8; i = i + 1) begin rx = c[i]; #(BIT); end rx = 1; #(BIT*30); end endtask
    task montre(input integer d); for (i = d; i < n; i = i + 1) if (tl[i] >= 32 && tl[i] < 127) $write("%c", tl[i]); else if (tl[i] == 10) $write("\n"); endtask
    function voit(input integer d, input [8*10-1:0] s); integer q, p; reg ok; begin voit = 0; for (q = d; q + 10 <= n; q = q + 1) begin ok = 1; for (p = 0; p < 10; p = p + 1) if (tl[q+p] !== s[8*(9-p) +: 8]) ok = 0; if (ok) voit = 1; end end endfunction
    task ligne(input [8*11-1:0] s, input integer len); integer k; begin n0 = n; for (k = len - 1; k >= 0; k = k - 1) tape(s[8*k +: 8]); tape(8'h0D); invite(n0); end endtask
    initial begin invite(0); montre(0);
        ligne("w f060 7", 8); ligne("w a123 5a5a", 11); ligne("r a123", 6); if (!voit(n0, "A123: 5A5A")) begin err = err + 1; $display("ECHEC : SDRAM"); end
        ligne("r f0a0", 6); if (!voit(n0, "F0A0: 6F01")) begin err = err + 1; $display("ECHEC : GFX_ID"); end
        ligne("r f0f0", 6); if (!voit(n0, "F0F0: 0005")) begin err = err + 1; $display("ECHEC : LINK_STAT"); end montre(n0);
        if (dut.u_ddr3.m.mem[(7*8192 + 'h123) >> 4][16*3 +: 16] !== 16'h5A5A) begin err = err + 1; $display("ECHEC : DDR3"); end
        if (led_n !== 0 || pm[7:6] !== 2'b00 || cs_n !== 1 || pa_n !== 1 || dir !== 1 || dut.u_ddr3.m.vio != 0) begin err = err + 1; $display("ECHEC : led %b pmod %b cs %b pa %b dir %b violations %0d", led_n, pm, cs_n, pa_n, dir, dut.u_ddr3.m.vio); end
        n0 = n; btn_n[0] = 0; #100000 if (!dut.u_im1.cpu_n == 0) begin err = err + 1; $display("ECHEC : le bouton n'agit pas"); end btn_n[0] = 1; invite(n0); ligne("r f0a0", 6); if (!voit(n0, "F0A0: 6F01")) begin err = err + 1; $display("ECHEC : apres le bouton"); end
        if (err == 0) $display("\nOK tb_mega_top : %0d us simulees", $time / 1000); else $display("\nECHEC tb_mega_top : %0d erreur(s)", err); $finish; end
endmodule
