// =============================================================================
//  modele_ip.v : modèle de l'interface utilisateur de l'IP DDR3 (SIMULATION seulement)
// =============================================================================
//  Ce n'est PAS l'IP de Gowin : la latence est choisie ici, elle ne prédit rien sur la vraie.
//  Le modèle sert à vérifier que ddt_test mesure juste et qu'il voit les pannes (paramètre FAUTE).
//  La mémoire est « creuse » : deux tables de hachage, une par moitié du bus (une puce chacune).
// =============================================================================
module modele_ip #(
    parameter integer LAT   = 24,        // page ouverte : cycles entre la commande prise et rd_data_valid
    parameter integer FERME = 3,         // en plus si la ligne n'est pas ouverte
    parameter integer BLOC  = 10,        // % de cycles où cmd_ready ou wr_data_rdy tombe au hasard
    parameter integer PETIT = 0,         // bit 0 : la puce basse ignore A14 ; bit 1 : la puce haute
    parameter integer FAUTE = 0,
    parameter integer REPOS = 20000      // FAUTE 10 : durée sans accès qui fait perdre un bit
) (
    input  wire         clk, rst_n,
    output wire         cmd_ready, wr_data_rdy,
    input  wire         cmd_en,
    input  wire [2:0]   cmd,
    input  wire [28:0]  addr,
    input  wire [255:0] wr_data,
    input  wire         wr_data_en,
    input  wire [31:0]  wr_data_mask,
    output reg  [255:0] rd_data,
    output reg          rd_data_valid
);
    localparam integer N = 65536;
    reg [127:0] mb [0:N-1], mh [0:N-1];
    reg [24:0]  tb [0:N-1], th [0:N-1];
    reg         ob [0:N-1], oh [0:N-1];
    reg [255:0] qd [0:255];
    integer     qt [0:255];
    reg [7:0]   qe, ql;
    integer     cyc, dernier, k, x, lat, nw, nr, dern_acces, h;
    integer     nb_viol;
    reg [14:0]  ligne [0:7];
    reg         ouverte [0:7];
    reg         rdy, wdy, refr;
    reg [255:0] d, avant, ancien;
    reg [31:0]  m;
    reg [24:0]  a, ab, ah, a_ecr;
    reg         dern_ecr;
    initial begin
        for (k = 0; k < N; k = k + 1) begin ob[k] = 0; oh[k] = 0; end
        for (k = 0; k < 8; k = k + 1) begin ouverte[k] = 0; ligne[k] = 0; end
        qe = 0; ql = 0; cyc = 0; dernier = 0; nw = 0; nr = 0; dern_acces = 0; nb_viol = 0; dern_ecr = 0; a_ecr = 0; ancien = 0;
    end
    assign cmd_ready   = rdy && !refr && ((qe - ql) & 8'hFF) < 8'd60;
    assign wr_data_rdy = wdy && !refr;

    function integer hache; input [24:0] c; hache = (c ^ (c >> 9) * 40503) & (N-1); endfunction
    task cherche_b; input [24:0] c; begin x = hache(c); while (ob[x] && tb[x] !== c) x = (x + 1) & (N-1); end endtask
    task cherche_h; input [24:0] c; begin x = hache(c); while (oh[x] && th[x] !== c) x = (x + 1) & (N-1); end endtask

    // Fils d'adresse vus par une puce : c = {banque, ligne, colonne}
    function [24:0] fils; input [24:0] c; input integer haute;
        begin
            fils = c;
            if ((PETIT >> haute) & 1) fils[21] = 1'b0;                                     // A14 non branchée
            if (FAUTE == 2) fils[12] = 1'b0;                                               // ligne A5 coupée, deux puces
            if (FAUTE == 3 && haute == 1) fils[23] = 1'b0;                                 // BA1 coupée, puce haute
            if (FAUTE == 11) begin fils[10] = c[10] & c[11]; fils[11] = c[10] & c[11]; end // A3 et A4 en court-circuit
        end
    endfunction

    integer b;
    always @(posedge clk) begin
        cyc <= cyc + 1;
        rd_data_valid <= 1'b0;
        rd_data <= 256'hx;
        if (!rst_n) begin rdy <= 0; wdy <= 0; refr <= 0; end
        else begin
            rdy  <= ($urandom % 100) >= BLOC;
            wdy  <= ($urandom % 100) >= BLOC;
            refr <= (cyc % 780) < 28;
            if ((cyc % 780) == 0) for (k = 0; k < 8; k = k + 1) ouverte[k] = 0;            // le rafraîchissement ferme tout
            if (cmd_en && !cmd_ready) begin nb_viol = nb_viol + 1; $display("VIOLATION : commande alors que cmd_ready = 0"); end
            if (wr_data_en && !wr_data_rdy) begin nb_viol = nb_viol + 1; $display("VIOLATION : donnee alors que wr_data_rdy = 0"); end
            if (wr_data_en !== (cmd_en && cmd == 3'b000)) begin nb_viol = nb_viol + 1; $display("VIOLATION : ecriture sans donnee"); end
            if (cmd_en && (cmd > 3'd1 || addr[2:0] !== 3'd0 || addr[28] !== 1'b0 || ^addr === 1'bx)) begin nb_viol = nb_viol + 1; $display("VIOLATION : commande %h adresse %h", cmd, addr); end
            if (cmd_en) begin
                a = addr[27:3]; ab = fils(a, 0); ah = fils(a, 1);
                lat = LAT; if (!ouverte[a[24:22]] || ligne[a[24:22]] != a[21:7]) lat = LAT + FERME;
                if (FAUTE == 10 && cyc - dern_acces > REPOS) begin                         // un bit s'est vidé pendant l'attente
                    cherche_b(25'd77); mb[x] = mb[x] ^ 128'h100; end
                dern_acces = cyc;
                if (cmd == 3'b000) begin
                    nw = nw + 1; m = wr_data_mask; d = wr_data;
                    if (FAUTE == 4) m = 32'd0;                                             // masques ignorés
                    if (FAUTE == 5) m[7] = m[6];                                           // masque de l'octet 7 relié au 6
                    if (FAUTE == 12) d[200] = d[200] & d[201];                             // deux fils DQ couplés
                    if (FAUTE == 13 && !ouverte[a[24:22]]) begin ab[0] = ~ab[0]; ah[0] = ~ah[0]; end   // mauvaise colonne après un rafraîchissement
                    if (!(FAUTE == 6 && nw % 5003 == 0)) begin                             // FAUTE 6 : une écriture perdue de temps en temps
                        cherche_b(ab); if (!ob[x]) begin ob[x] = 1; tb[x] = ab; mb[x] = {4{32'hDEAD_BEEF}}; end
                        for (b = 0; b < 8; b = b + 1) begin avant[32*b +: 16] = mb[x][16*b +: 16];
                            if (!m[4*b]) mb[x][16*b +: 8] = d[32*b +: 8]; if (!m[4*b+1]) mb[x][16*b+8 +: 8] = d[32*b+8 +: 8]; end
                        cherche_h(ah); if (!oh[x]) begin oh[x] = 1; th[x] = ah; mh[x] = {4{32'hDEAD_BEEF}}; end
                        for (b = 0; b < 8; b = b + 1) begin avant[32*b+16 +: 16] = mh[x][16*b +: 16];
                            if (!m[4*b+2]) mh[x][16*b +: 8] = d[32*b+16 +: 8]; if (!m[4*b+3]) mh[x][16*b+8 +: 8] = d[32*b+24 +: 8]; end
                    end
                    dern_ecr = 1; a_ecr = a; ancien = avant;
                end else begin
                    nr = nr + 1;
                    cherche_b(ab); for (b = 0; b < 8; b = b + 1) d[32*b +: 16]    = ob[x] ? mb[x][16*b +: 16] : 16'hBAD0;
                    cherche_h(ah); for (b = 0; b < 8; b = b + 1) d[32*b+16 +: 16] = oh[x] ? mh[x][16*b +: 16] : 16'hBAD1;
                    if (FAUTE == 1) d[32*3 + 13] = 1'b0;                                   // DQ13 collé à 0 au 4e temps
                    if (FAUTE == 7 && nr == 30011) d[100] = ~d[100];                       // un seul bit faux, une seule fois
                    if (FAUTE == 9 && dern_ecr && a == a_ecr) d = ancien;                  // lecture qui double l'écriture
                    dern_ecr = 0;
                    if (!(FAUTE == 8 && nr == 40009)) begin                                // FAUTE 8 : une réponse perdue
                        dernier = (cyc + lat > dernier + 1) ? cyc + lat : dernier + 1;
                        qd[qe] = d; qt[qe] = dernier; qe = qe + 1;
                        if (FAUTE == 14 && nr == 40009) begin dernier = dernier + 1; qd[qe] = d; qt[qe] = dernier; qe = qe + 1; end   // une réponse en trop
                        if (FAUTE == 15 && nr % 20011 == 0 && qe - ql > 1) begin avant = qd[qe-8'd1]; qd[qe-8'd1] = qd[qe-8'd2]; qd[qe-8'd2] = avant; end  // deux réponses échangées
                    end
                end
                ouverte[a[24:22]] = 1; ligne[a[24:22]] = a[21:7];
            end
            if (qe != ql && qt[ql] <= cyc + 1) begin rd_data_valid <= 1'b1; rd_data <= qd[ql]; ql = ql + 1; end
        end
    end
endmodule
