// =============================================================================
//  tb_ddt.v : banc de ddt_test. Affiche le texte reçu sur l'UART et contre-vérifie les mesures.
// =============================================================================
`timescale 1ns/1ps
module tb_ddt;
    parameter integer LAT = 24, FERME = 3, BLOC = 10, PETIT = 0, FAUTE = 0, PASSES = 1, REGION = 13;
    localparam integer CPB = 4;
    reg clk = 0; always #5 clk = ~clk;
    reg rst_n = 0; initial begin repeat (20) @(posedge clk); #1 rst_n = 1; end
    wire cr, wr, ce, we, v, tx, faute, bat;
    wire [2:0] cmd; wire [28:0] ad; wire [255:0] wd, rd; wire [31:0] wm;
    ddt_test #(.REGION(REGION), .N_ALEA(13), .N_ISO(9), .RET_CYC(30000), .SEC_CYC(100000), .UART_CPB(CPB), .CHIEN(12)) dut (
        .clk(clk), .rst_n(rst_n), .calib_us(32'd14321), .cmd_ready(cr), .wr_data_rdy(wr), .cmd_en(ce), .cmd(cmd), .addr(ad),
        .wr_data(wd), .wr_data_en(we), .wr_data_mask(wm), .rd_data(rd), .rd_data_valid(v), .uart_tx(tx), .faute(faute), .bat(bat));
    modele_ip #(.LAT(LAT), .FERME(FERME), .BLOC(BLOC), .PETIT(PETIT), .FAUTE(FAUTE)) ip (
        .clk(clk), .rst_n(rst_n), .cmd_ready(cr), .wr_data_rdy(wr), .cmd_en(ce), .cmd(cmd), .addr(ad), .wr_data(wd), .wr_data_en(we),
        .wr_data_mask(wm), .rd_data(rd), .rd_data_valid(v));

    // ---- récepteur série ----
    reg [7:0] c; integer j;
    always @(negedge tx) if (rst_n) begin
        repeat (CPB/2) @(posedge clk);
        for (j = 0; j < 8; j = j + 1) begin repeat (CPB) @(posedge clk); #1 c[j] = tx; end
        repeat (CPB) @(posedge clk); #1 if (tx !== 1'b1) $display("\nUART : bit de stop faux");
        if (c != 8'h0D) $write("%c", c);
    end

    // ---- contre-mesure : dates prises sur les fils de l'interface, sans rien reprendre du calcul de ddt_test ----
    integer cyc = 0, dep [0:1023], we_i = 0, rd_i = 0, l, lmin, lmax, lsom, ln, n1, nf, prem, der, mes_ko = 0, mes_ok = 0;
    reg vu_o = 0;
    integer t_pres = 0;
    always @(posedge clk) begin
        cyc <= cyc + 1;
        if (dut.go) begin lmin = 1 << 30; lmax = 0; lsom = 0; ln = 0; prem = -1; der = -1; n1 = 0; end
        // le cycle où la commande est présentée est celui où elle apparaît, prête ou non
        if (dut.o_v && !vu_o) t_pres = cyc;
        vu_o = dut.o_v && !ce;
        if (dut.o_v && prem < 0) prem = cyc;
        if (ce) begin der = cyc; n1 = n1 + 1; if (cmd == 3'd1) begin dep[we_i % 1024] = t_pres; we_i = we_i + 1; end end
        if (v) begin
            der = cyc; l = cyc - dep[rd_i % 1024]; rd_i = rd_i + 1;
            if (dut.p_q == 3'd4) begin ln = ln + 1; lsom = lsom + l; if (l < lmin) lmin = l; if (l > lmax) lmax = l; end
        end
        if (dut.s == 4'd5 && !dut.bloque && dut.p_q != 3'd7 && FAUTE == 0) begin                      // S_NOM : tout est calculé
            if (dut.cyc_fin !== der - prem + 1 || n1 !== dut.r_n || dut.v_debit !== (n1 * 3200) / (der - prem + 1)) begin
                mes_ko = mes_ko + 1; $display("\nMESURE FAUSSE essai %0d : duree %0d contre %0d, commandes %0d contre %0d", dut.t, dut.cyc_fin, der - prem + 1, n1, dut.r_n); end
            else mes_ok = mes_ok + 1;
            if (dut.p_q == 3'd4) begin
                if (dut.l_min !== lmin || dut.l_max !== lmax || dut.v_lat !== (lsom * 10) / ln || ln !== dut.n_grp) begin
                    mes_ko = mes_ko + 1; $display("\nMESURE FAUSSE essai %0d : latence %0d %0d %0d contre %0d %0d %0d", dut.t, dut.l_min, dut.v_lat, dut.l_max, lmin, (lsom*10)/ln, lmax); end
                else mes_ok = mes_ok + 1;
            end
        end
        if ((dut.s == 4'd8 && dut.t == 5'd29 && dut.passage == PASSES) || dut.s == 4'd10) begin
            repeat (CPB*14) @(posedge clk);
            $display("\nFIN erreurs=%0d bloque=%0d parasite=%0d violations=%0d mesures_ok=%0d mesures_fausses=%0d ecritures=%0d lectures=%0d",
                     dut.tot_err, dut.bloque, dut.parasite, ip.nb_viol, mes_ok, mes_ko, ip.nw, ip.nr);
            $finish;
        end
    end
    initial begin #200_000_000 $display("\nFIN delai depasse"); $finish; end
endmodule
