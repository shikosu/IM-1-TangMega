`timescale 1ns/1ps
module tb_boucles; wire tx, dp, dm, clk, halted; integer cyc = 0, t [0:15], n = 0;
    mega_sys #(.HEX("build/boucles.hex")) s (.uart_tx(tx), .usb1_dp(dp), .usb1_dm(dm), .clk(clk), .halted(halted));
    always @(posedge clk) begin cyc = cyc + 1; if (s.m.u_cpu.d_we && s.m.u_cpu.d_addr[15:4] == 12'h0F0) begin t[s.m.u_cpu.d_addr[3:0]] = cyc; n = n + 1; end end
    initial begin #2000 wait (halted === 1'b1); $display("[%0s] cycles par tour : defilement VRAM %0.2f | RAM->fenetre GPU %0.2f | lecture KBD_STATUS %0.2f | lecture fenetre GPU %0.2f  (%0d marques)", `TB_NAME,
        (t[1]-t[0])/2000.0, (t[2]-t[1])/2000.0, (t[3]-t[2])/500.0, (t[4]-t[3])/500.0, n); $finish; end
    initial begin #30_000_000 $display("ECHEC tb_boucles : delai"); $finish; end
endmodule
