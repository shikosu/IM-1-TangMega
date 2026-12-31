`timescale 1ns/1ps
// ---- 1. gfx_link_sim.asm : memes valeurs attendues que tb_glink_sys ----
module tb_mega_glink;
    wire tx, dp, dm, d2p, d2m, clk, halted;
    mega_sys #(.HEX("gfx_link_prog.hex")) s (.uart_tx(tx), .uart_rx(1'b1), .usb1_dp(dp), .usb1_dm(dm), .usb2_dp(d2p), .usb2_dm(d2m), .sd_miso(1'b1), .btn_rst(1'b0), .clk(clk), .halted(halted));
    integer err = 0;
    task chk(input [15:0] a, input [15:0] exp, input [15:0] mask, input [8*48-1:0] what);
        if ((s.m.u_cpu.u_ram.mem[a] & mask) !== (exp & mask)) begin err = err + 1; $display("  ERREUR %0s (%h) : %h, attendu %h", what, a, s.m.u_cpu.u_ram.mem[a], exp); end
    endtask
    initial begin
        #2000 wait (halted === 1'b1);
        chk(16'h0F80, 16'h0005, 16'hFFFF, "LINK_STAT"); chk(16'h0F81, 16'h6F01, 16'hFFFF, "GFX_ID"); chk(16'h0F82, 16'h0021, 16'hFFFF, "GFX_STAT");
        chk(16'h0F83, 0, 16'hFFFF, "err GFX_TEST"); chk(16'h0F84, 0, 16'hFFFF, "err LINK_TEST"); chk(16'h0F85, 16'hE501, 16'hFFFF, "LINK_ID");
        chk(16'h0F86, 16'hA5CE, 16'hFFFF, "GFX_TEST rafale"); chk(16'h0F87, 16'h02B7, 16'h03FF, "GWIN_BANK"); chk(16'h0F88, 16'h000A, 16'h000F, "GFX_DISP");
        chk(16'h0F89, 0, 16'hFFFF, "GFX_ERR"); chk(16'h0F8A, 223, 16'hFFFF, "GFX_CNT"); chk(16'h0F8B, 202, 16'hFFFF, "LINK_CNT"); chk(16'h0F8C, 0, 16'hFFFF, "LINK_ERR");
        chk(16'h0F8D, 16'h0005, 16'hFFFF, "LINK_STAT fin"); chk(16'h0F8E, 16'hD0E5, 16'hFFFF, "fin"); chk(16'h0F90, 0, 16'hFFFF, "mots faux fenetre"); chk(16'h0F91, 16'h6AAA + 63, 16'hFFFF, "dernier mot");
        if (s.m.n_multi != 0) begin err = err + 1; $display("  ERREUR : %0d instants avec deux conducteurs de AD", s.m.n_multi); end
        if (err == 0) $display("OK tb_mega_glink : %0d us", $time / 1000); else $display("ECHEC tb_mega_glink : %0d erreur(s)", err);
        $finish;
    end
    initial begin #30_000_000; $display("ECHEC tb_mega_glink : pas de HALT, pc=%h", s.m.u_cpu.u_cpu.pc); $finish; end
endmodule

// ---- 2. cout de chaque acces, en cycles de clk_sys ----
module tb_mega_cout;
    wire tx, dp, dm, d2p, d2m, clk, halted;
    mega_sys #(.HEX("cout.hex")) s (.uart_tx(tx), .uart_rx(1'b1), .usb1_dp(dp), .usb1_dm(dm), .usb2_dp(d2p), .usb2_dm(d2m), .sd_miso(1'b1), .btn_rst(1'b0), .clk(clk), .halted(halted));
    integer cyc = 0, t [0:15], n = 0;
    always @(posedge clk) begin
        cyc = cyc + 1;
        if (s.m.u_cpu.d_we && s.m.u_cpu.d_addr[15:4] == 12'h0F0) begin t[s.m.u_cpu.d_addr[3:0]] = cyc; n = n + 1; end
    end
    task aff(input integer k, input integer nb, input [8*46-1:0] what);
        $display("  %0s : %0d acces, %0d cycles, %0.2f par acces", what, nb, t[k]-t[k-1]-1, (t[k]-t[k-1]-1.0)/nb);
    endtask
    initial begin
        #2000 wait (halted === 1'b1);
        aff(1,16,"LW RAM"); aff(2,16,"LW registre E/S"); aff(3,16,"SW registre E/S"); aff(4,16,"LW GFX_TEST (domaine bus)");
        aff(5,16,"LW GFX_STAT (domaine coeur)"); aff(6,8,"SW GPU, 8 postees"); aff(7,1,"vidange FIFO + 1 LW"); aff(8,64,"SW GPU, 64 de suite");
        aff(9,1,"vidange + 1 LW"); aff(10,16,"LW fenetre 0xE000"); aff(11,64,"SW fenetre 0xE000"); aff(12,1,"vidange + 1 LW");
        if (n == 13) $display("OK tb_mega_cout"); else $display("ECHEC tb_mega_cout : %0d marqueurs", n);
        $finish;
    end
    initial begin #30_000_000; $display("ECHEC tb_mega_cout : pas de HALT, pc=%h", s.m.u_cpu.u_cpu.pc); $finish; end
endmodule
