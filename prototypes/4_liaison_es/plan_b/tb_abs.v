`timescale 1ns/1ps
module tb_planb_abs; wire tx, dp, dm, clk, halted; integer n = 0;  // carte E/S debranchee : la Mega ne doit pas se bloquer
    mega_sys #(.HEX("monitor_uart.hex")) s (.uart_tx(tx), .usb1_dp(dp), .usb1_dm(dm), .clk(clk), .halted(halted)); reg [11:0] cp, c1; reg [15:0] v;
    always @(negedge tx) n = n + 1;
    initial begin #7_000_000 cp = s.m.u_cpu.cursor_pos; v = s.m.u_cpu.u_vram.mem[cp - 12'd2]; #1_000_000 c1 = s.m.u_cpu.cursor_pos;
        if (v[7:0] === 8'h3E && c1 === cp && !halted && n > 20 && s.m.u_cpu.br_stat === 2'b00 && s.m.u_cpu.gb_stat[0] === 1'b1) $display("OK tb_planb_abs : invite a l'ecran et sur l'UART de la Mega, curseur immobile, E/S pas prete, GPU pret");
        else $display("ECHEC tb_planb_abs : v=%h cp=%0d c1=%0d halted=%b n=%0d br=%b gb=%b", v, cp, c1, halted, n, s.m.u_cpu.br_stat, s.m.u_cpu.gb_stat); $finish; end
endmodule
