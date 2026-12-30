`timescale 1ns/1ps
module tb_ptr; wire tx, dp, dm, clk, halted; integer i, err = 0;
    mega_sys #(.HEX("build/ptr.hex")) s (.uart_tx(tx), .usb1_dp(dp), .usb1_dm(dm), .clk(clk), .halted(halted));
    initial begin for (i = 0; i < 256; i = i + 1) s.m.u_es.sbuf[i] = 16'hA500 + i; #2000 wait (halted === 1'b1);
        for (i = 0; i < 64; i = i + 1) if (s.m.u_cpu.u_ram.mem[16'h0F00 + i] !== 16'hA500 + ((3*i) & 255)) begin err = err + 1; if (err < 3) $display("  k=%0d lu %h attendu %h", i, s.m.u_cpu.u_ram.mem[16'h0F00+i], 16'hA500 + ((3*i)&255)); end
        if (err) $display("ECHEC tb_ptr [%0s] : %0d mots faux sur 64", `TB_NAME, err); else $display("OK tb_ptr [%0s] : 64 mots", `TB_NAME); $finish; end
    initial begin #5_000_000 $display("ECHEC tb_ptr : delai"); $finish; end
endmodule
