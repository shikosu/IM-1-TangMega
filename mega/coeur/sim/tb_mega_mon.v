// Moniteur + faux clavier USB + UART + GPU + SDRAM dans mega_coeur (tire de prototypes/4_liaison_es/tb_mega_mon.v), puis bouton de reset en marche.
`timescale 1ns/1ps
module tb_mega_mon;
    localparam real BIT = 219 * 39.6826;
    wire es_tx, usb_dp, usb_dm, d2p, d2m, clk, halted; reg btn = 0;
    mega_sys #(.HEX("monitor_uart.hex"), .MST(300)) s (.uart_tx(es_tx), .uart_rx(1'b1), .usb1_dp(usb_dp), .usb1_dm(usb_dm), .usb2_dp(d2p), .usb2_dm(d2m), .sd_miso(1'b1), .btn_rst(btn), .clk(clk), .halted(halted));
    fake_keyboard kb (.dp(usb_dp), .dm(usb_dm));
    // ---------------- réception de l'UART de la carte E/S (port série du Mac, tenu par im1r_core) ----------------
    reg [7:0] txlog [0:8191];
    integer n = 0, b;
    reg [7:0] cur;
    always begin
        wait (es_tx == 0);
        #(BIT/2);
        for (b = 0; b < 8; b = b + 1) begin #(BIT); cur[b] = es_tx; end
        #(BIT);
        txlog[n] = cur; n = n + 1;
    end

    integer err = 0, t, k, n0;
    task wait_prompt; input integer from;              // l'invite « > » du moniteur
        begin
            t = 0;
            while (!(n >= from + 2 && txlog[n-2] == 8'h3E && txlog[n-1] == 8'h20) && t < 60000) begin #(BIT); t = t + 1; end
            if (t >= 60000) begin $display("ECHEC : pas d'invite > apres l'octet %0d", from); err = err + 1; end
        end
    endtask
    // « s » (au plus 16 caractères) se trouve-t-il dans ce qu'a envoyé le moniteur depuis l'octet « from » ?
    function found; input integer from; input [8*16-1:0] s;
        integer p, q, len, ok;
        begin
            len = 0;
            for (p = 0; p < 16; p = p + 1) if (s[8*p +: 8] != 0) len = p + 1;
            found = 1'b0;
            for (q = from; q + len <= n; q = q + 1) begin
                ok = 1;
                for (p = 0; p < len; p = p + 1) if (txlog[q + p] !== s[8*(len-1-p) +: 8]) ok = 0;
                if (ok) found = 1'b1;
            end
        end
    endfunction
    // touches (clavier AZERTY, comme tb_kbd.v et tb_system_ref.v)
    function [15:0] azerty; input [7:0] ch; reg [7:0] l;
        begin
            if (ch >= "A" && ch <= "Z") begin l = ch + 8'd32; azerty[15:8] = 8'h02; end
            else begin l = ch; azerty[15:8] = 8'h00; end
            if (l >= "a" && l <= "z") begin
                case (l)
                    "a": azerty[7:0] = 8'h14; "q": azerty[7:0] = 8'h04; "z": azerty[7:0] = 8'h1A;
                    "w": azerty[7:0] = 8'h1D; "m": azerty[7:0] = 8'h33;
                    default: azerty[7:0] = 8'h04 + (l - "a");
                endcase
            end else if (ch >= "1" && ch <= "9") azerty = {8'h02, 8'h1E + (ch - "1")};
            else if (ch == "0")  azerty = 16'h0227;
            else if (ch == " ")  azerty = 16'h002C;
            else azerty = 16'h0000;
        end
    endfunction
    // tape une ligne + Entrée au clavier de la carte E/S, attend que l'hôte USB ait tout lu, puis l'invite suivante
    task line; input [8*16-1:0] s; integer p, len; reg [15:0] mk;
        begin
            n0 = n;
            len = 0;
            for (p = 0; p < 16; p = p + 1) if (s[8*p +: 8] != 0) len = p + 1;
            for (p = len - 1; p >= 0; p = p - 1) begin mk = azerty(s[8*p +: 8]); kb.tap(mk[15:8], mk[7:0]); end
            kb.tap(8'h00, 8'h28);
            k = 0; while (kb.rq_head != kb.rq_tail && k < 100000) begin #1000; k = k + 1; end
            wait_prompt(n0);
        end
    endtask
    task attends; input [8*16-1:0] s; input [8*48-1:0] what;
        if (found(n0, s)) $display("  %0s : vu", what);
        else begin err = err + 1; $display("  ECHEC %0s : pas vu dans la reponse du moniteur", what); end
    endtask

    integer i, dif;
    reg [15:0] v1, gv; reg [11:0] cp;
    task verifie_ecran; begin dif = 0;
        for (i = 0; i < 2400; i = i + 1) begin gv = i[11:10] == 0 ? s.m.u_gfx.u_vram.m0[i[9:0]] : i[11:10] == 1 ? s.m.u_gfx.u_vram.m1[i[9:0]] : s.m.u_gfx.u_vram.m2[i[9:0]];
            if (s.m.u_cpu.u_vram.mem[i] !== gv) begin dif = dif + 1; if (dif <= 3) $display("  VRAM[%0d] : CPU %h, GPU %h", i, s.m.u_cpu.u_vram.mem[i], gv); end end
        if (dif) begin err = err + 1; $display("  ECHEC : %0d cases d'ecran differentes", dif); end else $display("  ecran : 2400 cases identiques CPU / GPU");
        cp = s.m.u_cpu.cursor_pos; v1 = s.m.u_cpu.u_vram.mem[cp - 12'd2]; if (v1[7:0] !== 8'h3E) begin err = err + 1; $display("  ECHEC : invite pas a l'ecran (%h)", v1); end
    end endtask
    initial begin
        t = 0; while (!s.m.u_es.enum_s[1] && t < 60000) begin #1000; t = t + 1; end
        if (!s.m.u_es.enum_s[1]) begin err = err + 1; $display("ECHEC : clavier non enumere"); end
        wait_prompt(0);
        $display("invite recue apres %0d octets (%0d us)", n, $time / 1000);
        line("w f0a5 1234");
        line("r f0a5");     attends("F0A5: 1234", "GFX_TEST relu 1234");
        line("r f0a0");     attends("F0A0: 6F01", "GFX_ID = 6F01");
        line("r f0f0");     attends("F0F0: 0005", "LINK_STAT = 0005 (E/S et GPU pretes)");
        line("w 2000 1234");
        line("r 2000");     attends("2000: 1234", "RAM[2000] relue = 1234");
        // SDRAM par la fenetre 0xA000 (BANK0) et 0xC000 (BANK1), avec changement de banque : passe par le pont et l'IP
        line("w f060 5");  line("w a010 beef"); line("w f060 6"); line("w a010 cafe"); line("w f060 5");
        line("r a010");     attends("A010: BEEF", "banque 5, mot 10 = BEEF");
        line("w f061 6");  line("r c010"); attends("C010: CAFE", "la meme banque 6 par la fenetre 1 = CAFE");
        if (s.ip.mem[(5*8192 + 16) >> 4][15:0] !== 16'hBEEF || s.ip.mem[(6*8192 + 16) >> 4][15:0] !== 16'hCAFE) begin err = err + 1; $display("  ECHEC : DDR3 %h %h", s.ip.mem[(5*8192+16)>>4][15:0], s.ip.mem[(6*8192+16)>>4][15:0]); end
                // ecran : la VRAM du GPU (miroir) doit etre egale a celle du CPU
        #200000 verifie_ecran;
        // bouton de reset pendant que le moniteur tourne : il doit revenir, et la SDRAM garder son contenu
        n0 = n; btn = 1; #5000 btn = 0; wait_prompt(n0);
        k = 0; while (!s.m.u_es.enum_s[1] && k < 60000) begin #1000; k = k + 1; end
        line("w f060 5"); line("r a010"); attends("A010: BEEF", "apres le reset, banque 5, mot 10 = BEEF"); line("r f0a0"); attends("F0A0: 6F01", "apres le reset, GFX_ID = 6F01");
        #200000 verifie_ecran;
        if (s.ip.vio != 0) begin err = err + 1; $display("  ECHEC : %0d violations du protocole de l'IP", s.ip.vio); end
        if (s.m.n_multi != 0) begin err = err + 1; $display("  ECHEC : %0d instants a deux conducteurs", s.m.n_multi); end
        if (halted) begin err = err + 1; $display("  ECHEC : HALT"); end
        if (err == 0) $display("OK   tb_mega_mon : %0d us simulees", $time / 1000); else $display("ECHEC tb_mega_mon : %0d erreur(s)", err);
        $finish;
    end
    initial begin #600_000_000; $display("ECHEC tb_mega_mon : delai depasse (%0d octets)", n); $finish; end
endmodule
