// =============================================================================
//  im1m_arb (portage Tang Mega 138K) : arbitre à 2 entrées (0 = CPU, 1 = GPU) devant l'interface utilisateur de l'IP DDR3 de Gowin.
//  Repris de prototypes/3_memoire/adapt_gfx.v (module mem_arb), même règle de choix. Différence : deux places de sortie, pour que « IP prête » (cmd_ready)
//  n'entre plus dans le choix ni dans les FIFO (chemin trop long à 100 MHz, synthèse du 30/12/2026).
//  Un paquet = 32 octets. Adresse d'une entrée : 19 bits, le bit 18 sépare la moitié du CPU (0) et celle du GPU (1).
//  Priorité BORNÉE : le CPU passe d'abord, puis le GPU a droit à GPA paquets s'il attend. Une priorité absolue du CPU rend l'écran faux (REPRISE.md § 4).
//  Lectures : l'IP les rend dans l'ordre ; tg retient à qui chacune appartient. 56 en vol, plus celles des 2 cycles où « plein » n'est pas encore vu.
// =============================================================================
`timescale 1ns/1ps
module im1m_arb #(parameter [1:0] GPA = 2'd3) (
    input  wire         uclk, urst_n,
    input  wire         pret,                      // calibration finie
    input  wire [1:0]   p_v, p_we,
    input  wire [37:0]  p_a,
    input  wire [511:0] p_d,
    input  wire [63:0]  p_m,                       // 1 = octet non écrit
    output wire [1:0]   p_re,
    output wire [1:0]   p_rv,
    output wire [255:0] p_rd,
    // ---- IP DDR3 ----
    input  wire         cmd_ready, wr_data_rdy,
    output wire [2:0]   cmd,                       // 0 écriture, 1 lecture
    output wire         cmd_en,
    output wire [28:0]  addr,
    output wire [255:0] wr_data,
    output wire         wr_data_en,
    output wire [31:0]  wr_data_mask,
    input  wire [255:0] rd_data,
    input  wire         rd_data_valid
);
    // ---- commande présentée à l'IP : la tête (v, w, a, d, k), et une réserve (rs, r_w, ...) quand l'IP attend ----
    reg          v, w; reg [18:0] a; reg [255:0] d; reg [31:0] k;
    reg          rs; reg r_w; reg [18:0] r_a; reg [255:0] r_d; reg [31:0] r_k;
    wire         ok = cmd_ready & (~w | wr_data_rdy);
    wire         avance = ~v | ok;                                                  // la tête se libère, ou est vide
    assign cmd_en = v & ok; assign wr_data_en = v & w & ok; assign cmd = {2'b00, ~w};
    assign addr = {1'b0, a[9:7], 6'd0, a[18:10], a[6:0], 3'd0};                     // rang, banque, ligne (bits hauts à 0), colonne
    assign wr_data = d; assign wr_data_mask = k;
    // ---- choix ----
    reg          tg [0:63]; reg [5:0] tw, tr; reg [6:0] en; reg plein;               // lectures en vol
    reg  [1:0]   tour;                                                               // paquets GPU encore permis avant le prochain paquet CPU
    wire         s  = p_v[1] & (~p_v[0] | (tour != 2'd0));
    wire         go = pret & (|p_v) & ~rs & ~plein;                                  // rs, plein, p_v : des bascules
    assign p_re = {go & s, go & ~s};
    wire [18:0]  c_a = p_a[s*19 +: 19]; wire [255:0] c_d = p_d[s*256 +: 256]; wire [31:0] c_k = p_m[s*32 +: 32]; wire c_w = p_we[s];
    always @(posedge uclk) begin
        if (avance) begin w <= rs ? r_w : c_w; a <= rs ? r_a : c_a; d <= rs ? r_d : c_d; k <= rs ? r_k : c_k; end
        if (~rs)    begin r_w <= c_w; r_a <= c_a; r_d <= c_d; r_k <= c_k; end
    end
    always @(posedge uclk or negedge urst_n) if (!urst_n) begin
        v <= 1'b0; rs <= 1'b0; tw <= 6'd0; tr <= 6'd0; tour <= 2'd0; en <= 7'd0; plein <= 1'b0;
    end else begin
        if (go) tour <= s ? tour - {1'b0, tour != 2'd0} : GPA;
        if (avance) begin v <= rs | go; rs <= 1'b0; end else if (go) rs <= 1'b1;
        if (go && !c_w) tw <= tw + 6'd1;
        en <= en + {6'd0, go & ~p_we[s]} - {6'd0, rd_data_valid}; plein <= (en >= 7'd56);
        if (rd_data_valid) tr <= tr + 6'd1;
    end
    always @(posedge uclk) if (go && !c_w) tg[tw] <= s;
    // ---- retour ----
    assign p_rv = {rd_data_valid & tg[tr], rd_data_valid & ~tg[tr]}; assign p_rd = rd_data;
endmodule
