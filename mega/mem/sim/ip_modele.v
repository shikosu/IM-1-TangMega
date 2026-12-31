// SIMULATION SEULEMENT : modele de l'interface utilisateur de l'IP DDR3 de Gowin (100 MHz, paquets de 32 octets). Temps de ligne ouverte, de rafraichissement et de lecture d'apres
// les mesures faites sur la carte (mega/test_ddr3) ; cmd_ready et wr_data_rdy tombent au hasard. Verifie le protocole. Memoire « mem » : 512 Ki paquets (16 Mo).
`timescale 1ns/1ps
module ip_modele (input uclk, rst_n, output cmd_ready, input [2:0] cmd, input cmd_en, input [28:0] addr, output wr_data_rdy, input [255:0] wr_data, input wr_data_en, input [31:0] wr_data_mask,
  output reg [255:0] rd_data, output reg rd_data_valid, output reg calib);
  integer cyc = 0, libre = 0, rf = 0, x, c, der = 0, ini = 0, j; reg r1 = 0, r2 = 0; reg [7:0] ouv = 0; reg [14:0] lo [0:7]; reg [7:0] fw = 0, fr = 0; reg [255:0] fd [0:255]; integer ft [0:255];
  reg [255:0] mem [0:524287]; wire [18:0] p = {addr[18:10], addr[27:25], addr[9:3]};
  integer panne = 0; initial if (!$value$plusargs("panne=%d", panne)) panne = 0;                     // +panne=N : la N-ieme ecriture est perdue
  integer pcpu = 0, nec = 0; initial if (!$value$plusargs("panne_cpu=%d", pcpu)) pcpu = 0;            // +panne_cpu=N : la N-ieme ecriture du CPU (moitie basse) est perdue
  integer perdu = 0; initial if (!$value$plusargs("perdu=%d", perdu)) perdu = 0;                     // +perdu=N : toutes les ecritures du GPU dans le paquet N sont perdues
  initial for (j = 0; j < 524288; j = j + 1) mem[j] = {8{32'hDEADBEEF}};                            // pas de X : une comparaison avec X ne compterait pas
  integer ne = 0, vio = 0;
  assign cmd_ready = calib & r1 & (libre - cyc < 8); assign wr_data_rdy = r2;
  always @(posedge uclk) begin
    if (!rst_n) begin ini = 0; calib <= 0; end else if (ini < 500) ini = ini + 1; else calib <= 1;
    cyc = cyc + 1; rd_data_valid <= 0; r1 <= ($urandom % 100) >= 5; r2 <= ($urandom % 100) >= 5; rf = rf + 1; if (rf >= 780) begin rf = 0; if (libre < cyc) libre = cyc; libre = libre + 28; ouv = 0; end
    if (cmd_en & ~cmd_ready || wr_data_en !== (cmd_en & cmd == 0) || (wr_data_en & ~wr_data_rdy) || (cmd_en & (^addr === 1'bx || addr[28] || |addr[2:0] || |addr[24:19]))) begin vio = vio + 1; if (vio < 5) $display("ERREUR protocole de l'IP a %0t", $time); end
    if (cmd_en) begin c = (libre > cyc) ? libre : cyc; x = (ouv[addr[27:25]] && lo[addr[27:25]] == addr[24:10]) ? 1 : (cmd == 0) ? 10 : 7; ouv[addr[27:25]] = 1; lo[addr[27:25]] = addr[24:10]; libre = c + x;
      if (cmd == 0) begin ne = ne + 1; if (!p[18]) nec = nec + 1; if (ne != panne && !(!p[18] && nec == pcpu) && !(perdu != 0 && p == {1'b1, perdu[17:0]})) for (j = 0; j < 32; j = j + 1) if (!wr_data_mask[j]) mem[p][8*j +: 8] = wr_data[8*j +: 8]; end
      else begin fd[fw] = mem[p]; x = libre + 26; if (x <= der) x = der + 1; der = x; ft[fw] = x; fw = fw + 1; end end
    if (fr != fw && ft[fr] <= cyc) begin rd_data_valid <= 1; rd_data <= fd[fr]; fr = fr + 1; end
  end
endmodule
