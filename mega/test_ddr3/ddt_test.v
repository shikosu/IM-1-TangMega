// =============================================================================
//  ddt_test.v : auto-test et mesure de la DDR3 de la Tang Mega 138K
// =============================================================================
//  Branché sur l'interface utilisateur de l'IP Gowin (guide IPUG281, § 4.4), à la place du CPU et du GPU.
//  Tout tourne sur clk = clk_out de l'IP : 100 MHz, donc 1 cycle = 10 ns.
//  Unité d'accès : le « paquet » = 1 commande = 32 octets (rafale de 8 sur un bus de 32 bits).
//
//      séquenceur ──► émetteur ──► motif ──► file 16 ──► IP ──► DDR3
//      (table t)      (adresses)   (3 étages)                    │
//          ▲                                                     ▼
//          └── statistiques ◄── comparaison ◄── motif attendu ◄── réponses
//          └── imprimeur ──► UART 115 200 bauds
//
//  Les réponses de l'IP arrivent dans l'ordre des commandes. Une file « info » garde donc, pour chaque lecture
//  en vol, son adresse et sa date de départ. La donnée attendue est recalculée à partir de l'adresse : une
//  donnée juste mais venue de la mauvaise adresse est vue comme une erreur.
//
//  Numéro de paquet a[24:0] -> adresse DDR3 :   a[24:10] ligne | a[9:7] banque | a[6:0] colonne (x 8)
//  La banque est placée SOUS la ligne : un balayage suivi change de banque tous les 4 Ko, sans attendre la
//  fermeture d'une ligne.
//
//  LATENCE = nombre de cycles entre le cycle où la commande est présentée à l'IP et le cycle où rd_data_valid
//  vaut 1. L'attente éventuelle de cmd_ready est comprise (c'est ce que verrait le CPU ou le GPU).
// =============================================================================

// -----------------------------------------------------------------------------
//  Motif : 256 bits qui dépendent de l'adresse et de la graine (xorshift), en 3 étages.
//  mode 0 = A ; 1 = ~A ; 2 = commutation maximale ; 3 = mélange attendu après l'écriture masquée
// -----------------------------------------------------------------------------
module ddt_motif (
    input  wire         clk,
    input  wire [24:0]  a,
    input  wire [31:0]  graine,
    input  wire [1:0]   mode,
    output reg  [255:0] d,
    output reg  [31:0]  m                  // masque d'essai : 1 = octet NON écrit
);
    reg  [31:0] x1, x2;
    reg  [24:0] a1, a2;
    wire [31:0] e0 = {7'h55, a} ^ graine;
    wire [31:0] e1 = x1 ^ (x1 >> 17);
    always @(posedge clk) begin
        x1 <= e0 ^ (e0 << 13);  a1 <= a;
        x2 <= e1 ^ (e1 << 5);   a2 <= a1;
    end
    // Masques : un seul octet écrit (a[5] = 0), masque quelconque (a[5] = 1), ou rien d'écrit (a[7:5] = 7)
    wire [31:0] masque = (a2[7:5] == 3'd7) ? 32'hFFFF_FFFF :
                         a2[5]             ? {x2[15:0], x2[31:16]} : ~(32'd1 << a2[4:0]);
    function [31:0] cte; input [2:0] i;
        case (i)
            3'd0: cte = 32'h0000_0000;  3'd1: cte = 32'h9E37_79B9;  3'd2: cte = 32'h3C6E_F372;  3'd3: cte = 32'hDAA6_6D2B;
            3'd4: cte = 32'h78DD_E6E4;  3'd5: cte = 32'h1715_609D;  3'd6: cte = 32'hB54C_DA56;  default: cte = 32'h5384_540F;
        endcase
    endfunction
    integer i, b;
    reg [31:0] w, s;
    always @(posedge clk) begin
        m <= masque;
        for (i = 0; i < 8; i = i + 1) begin
            w = (i == 0) ? x2 : ((x2 << (4*i)) | (x2 >> (32 - 4*i)));      // rotation : chaque temps est différent
            w = w ^ cte(i[2:0]);
            s = (a2[3] ? 32'h5555_5555 : 32'h0000_0000) ^ {32{i[0] ^ a2[0]}};
            for (b = 0; b < 4; b = b + 1)
                case (mode)
                    2'd0:    d[32*i + 8*b +: 8] <= w[8*b +: 8];
                    2'd1:    d[32*i + 8*b +: 8] <= ~w[8*b +: 8];
                    2'd2:    d[32*i + 8*b +: 8] <= s[8*b +: 8];
                    default: d[32*i + 8*b +: 8] <= masque[4*i + b] ? w[8*b +: 8] : ~w[8*b +: 8];
                endcase
        end
    end
endmodule

// -----------------------------------------------------------------------------
//  Émetteur série 8N1
// -----------------------------------------------------------------------------
module ddt_uart_tx #(parameter integer CPB = 868) (
    input  wire       clk, rst_n,
    input  wire [7:0] data,
    input  wire       start,
    output wire       pret,
    output reg        tx
);
    reg [15:0] div;
    reg [3:0]  nb;
    reg [8:0]  sr;
    assign pret = (nb == 4'd0);
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin tx <= 1'b1; div <= 16'd0; nb <= 4'd0; sr <= 9'h1FF; end
        else if (nb == 4'd0) begin
            tx <= 1'b1;
            if (start) begin tx <= 1'b0; sr <= {1'b1, data}; nb <= 4'd10; div <= CPB - 1; end
        end else if (div != 16'd0) div <= div - 16'd1;
        else begin div <= CPB - 1; nb <= nb - 4'd1; tx <= (nb == 4'd1) ? 1'b1 : sr[0]; sr <= {1'b1, sr[8:1]}; end
endmodule

// -----------------------------------------------------------------------------
module ddt_test #(
    parameter integer REGION   = 25,               // log2 du nombre de paquets balayés (25 = 1 Go)
    parameter integer N_ALEA   = 22,               // log2 du nombre de commandes des essais de débit dispersé
    parameter integer N_ISO    = 16,               // log2 du nombre de groupes des essais de latence
    parameter integer RET_CYC  = 1_000_000_000,    // attente sans accès avant la relecture de rétention (10 s)
    parameter integer SEC_CYC  = 100_000_000,      // 1 s
    parameter integer UART_CPB = 868,              // 100 MHz / 115 200
    parameter integer CHIEN    = 20                // blocage déclaré après 2^CHIEN cycles sans rien
) (
    input  wire         clk,
    input  wire         rst_n,                     // relâché quand la calibration est finie
    input  wire [31:0]  calib_us,
    // ---- interface utilisateur de l'IP ----
    input  wire         cmd_ready,
    input  wire         wr_data_rdy,
    output wire         cmd_en,
    output wire [2:0]   cmd,
    output wire [28:0]  addr,
    output wire [255:0] wr_data,
    output wire         wr_data_en,
    output wire [31:0]  wr_data_mask,
    input  wire [255:0] rd_data,
    input  wire         rd_data_valid,
    // ---- vers la carte ----
    output wire         uart_tx,
    output wire         faute,                     // une erreur a été vue
    output reg          bat                        // change à chaque essai fini
);
    // =========================================================================
    //  1. Table des essais
    // =========================================================================
    localparam [1:0] LIT = 2'd0, ECR = 2'd1, ALT = 2'd2;                       // ALT : écriture (i pair), lecture (i impair)
    localparam [2:0] SUIVI = 3'd0, FILS = 3'd1, ALEA = 3'd2, PAGE = 3'd3, CONFL = 3'd4;
    localparam [1:0] MA = 2'd0, MN = 2'd1, MC = 2'd2, MM = 2'd3;               // motifs
    localparam [2:0] Q_RIEN = 3'd0, Q_ADR = 3'd1, Q_LEC = 3'd2, Q_ECR = 3'd3, Q_LAT = 3'd4, Q_GRP = 3'd5, Q_ERR = 3'd6, Q_BIL = 3'd7;

    reg  [4:0]  t;
    reg         petit;                             // la ligne A14 est ignorée par la puce : moitié de capacité
    reg  [1:0]  p_op, p_mot, p_g;
    reg  [2:0]  p_am, p_q;
    reg         p_colle, p_iso, p_msk, p_att;
    reg  [25:0] p_n;
    wire [25:0] n_reg = (petit && REGION == 25) ? 26'h100_0000 : (26'd1 << REGION);
    localparam [25:0] NA = 26'd1 << N_ALEA, NI = 26'd1 << N_ISO;
    always @* begin
        p_op = LIT; p_mot = MA; p_g = 2'd0; p_am = SUIVI; p_q = Q_RIEN;
        p_colle = 1'b1; p_iso = 1'b0; p_msk = 1'b0; p_att = 1'b0; p_n = n_reg;
        case (t)
            5'd0:  begin p_op = ECR; p_am = FILS; p_n = 26'd26; end
            5'd1:  begin p_am = FILS; p_n = 26'd26; p_q = Q_ADR; end
            5'd2:  begin p_op = ECR; p_q = Q_ECR; end
            5'd3:  begin p_q = Q_LEC; end
            5'd4:  begin p_op = ECR; p_mot = MN; p_q = Q_ECR; end
            5'd5:  begin p_mot = MN; p_q = Q_LEC; end
            5'd6:  begin p_op = ECR; p_mot = MC; p_q = Q_ECR; end
            5'd7:  begin p_mot = MC; p_q = Q_LEC; end
            5'd8:  begin p_op = ECR; end
            5'd9:  begin p_op = ECR; p_mot = MN; p_msk = 1'b1; end
            5'd10: begin p_mot = MM; p_q = Q_ERR; end
            5'd11: begin p_op = ECR; end
            5'd12: begin p_am = PAGE;  p_iso = 1'b1; p_n = NI; p_q = Q_LAT; end
            5'd13: begin p_am = CONFL; p_iso = 1'b1; p_n = NI; p_q = Q_LAT; end
            5'd14: begin p_am = ALEA;  p_iso = 1'b1; p_n = NI; p_q = Q_LAT; end
            5'd15: begin p_op = ALT; p_am = ALEA; p_g = 2'd1; p_iso = 1'b1; p_n = NI << 1; p_q = Q_LAT; end
            5'd16: begin p_am = ALEA; p_g = 2'd1; p_iso = 1'b1; p_n = NI << 1; p_q = Q_GRP; end
            5'd17: begin p_am = ALEA; p_g = 2'd2; p_iso = 1'b1; p_n = NI << 2; p_q = Q_GRP; end
            5'd18: begin p_am = ALEA; p_g = 2'd3; p_iso = 1'b1; p_n = NI << 3; p_q = Q_GRP; end
            5'd19: begin p_am = ALEA; p_n = NA; p_q = Q_LEC; end
            5'd20: begin p_am = ALEA; p_g = 2'd1; p_n = NA; p_q = Q_LEC; end
            5'd21: begin p_am = ALEA; p_g = 2'd2; p_n = NA; p_q = Q_LEC; end
            5'd22: begin p_am = ALEA; p_g = 2'd3; p_n = NA; p_q = Q_LEC; end
            5'd23: begin p_op = ECR; p_am = ALEA; p_n = NA; p_q = Q_ECR; end
            5'd24: begin p_op = ALT; p_am = ALEA; p_n = NA; p_q = Q_LEC; end
            5'd25: begin p_q = Q_ERR; end
            5'd26: begin p_op = ALT; p_mot = MN; p_am = ALEA; p_g = 2'd1; p_colle = 1'b0; p_n = NA; p_q = Q_ERR; end
            5'd27: begin p_op = ECR; end
            5'd28: begin p_att = 1'b1; p_q = Q_ERR; end
            default: begin p_n = 26'd0; p_q = Q_BIL; end
        endcase
    end

    // =========================================================================
    //  2. Émetteur de commandes
    // =========================================================================
    reg  [1:0]  r_op, r_mot, r_g;
    reg  [2:0]  r_am;
    reg         r_colle, r_iso, r_msk;
    reg  [25:0] r_n;
    reg  [31:0] graine;                            // change à chaque passage
    reg  [15:0] temps;                             // horodatage
    always @(posedge clk or negedge rst_n) if (!rst_n) temps <= 16'd0; else temps <= temps + 16'd1;

    function [31:0] xs; input [31:0] x; reg [31:0] y;
        begin y = x ^ (x << 13); y = y ^ (y >> 17); xs = y ^ (y << 5); end
    endfunction

    reg         go, actif, fini_em, pause;
    reg  [25:0] i;
    reg  [31:0] rnd;
    reg  [5:0]  trou;
    reg  [4:0]  dans_tuyau;                        // commandes émises, pas encore prises par l'IP
    reg  [7:0]  lec_dues;                          // lectures émises, pas encore revenues
    reg  [3:0]  vidange;
    reg         fin;                               // 1 cycle : l'essai est terminé
    reg         bloque;
    wire        prise;                             // l'IP prend la commande présentée
    reg         rv1;                               // réponse reçue (1 cycle après rd_data_valid)

    wire [2:0]  gm      = (3'd1 << r_g) - 3'd1;    // r_g = 3 : 8 - 1 = 7 (dépassement voulu sur 3 bits)
    wire        fin_grp = ((i[2:0] & gm) == gm);
    wire        deb_grp = ((i[2:0] & gm) == 3'd0);
    wire        em      = actif && !fini_em && !pause && (dans_tuyau < 5'd14) && (lec_dues < 8'd120);
    wire        em_we   = (r_op == ECR) || (r_op == ALT && !i[0]);
    wire [24:0] zone    = (REGION == 25) ? {~petit, 24'hFF_FFFF} : ((25'd1 << REGION) - 25'd1);
    wire [2:0]  bas     = r_colle ? ((rnd[2:0] & ~gm) | (i[2:0] & gm)) : rnd[2:0];

    reg         e_v, e_we, e_prem, e_der;
    reg  [24:0] e_a;
    reg  [4:0]  e_ix;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            actif <= 1'b0; fini_em <= 1'b0; pause <= 1'b0; i <= 26'd0; rnd <= 32'd1; trou <= 6'd0;
            dans_tuyau <= 5'd0; lec_dues <= 8'd0; vidange <= 4'd0; fin <= 1'b0;
            e_v <= 1'b0; e_we <= 1'b0; e_prem <= 1'b0; e_der <= 1'b0; e_a <= 25'd0; e_ix <= 5'd0;
        end else begin
            fin <= 1'b0;
            e_v <= em;
            dans_tuyau <= dans_tuyau + {4'd0, em} - {4'd0, prise};
            lec_dues   <= lec_dues + {7'd0, em && !em_we} - {7'd0, rv1};
            if (go) begin
                actif <= 1'b1; fini_em <= 1'b0; pause <= 1'b0; i <= 26'd0; vidange <= 4'd0;
                rnd <= xs(graine ^ {t, 27'h1234567});
            end
            if (em) begin
                e_we <= em_we; e_ix <= i[4:0]; e_der <= fin_grp;
                e_prem <= (r_op == ALT) ? i[0] : deb_grp;
                case (r_am)
                    FILS:    e_a <= (i[4:0] == 5'd25) ? 25'd0 : (25'd1 << i[4:0]);       // un seul fil à 1, puis l'adresse 0
                    ALEA:    e_a <= {rnd[24:3], bas} & zone;
                    PAGE:    e_a <= {graine[24:7], i[6:0]} & zone;                       // toujours la même ligne
                    CONFL:   e_a <= {i[14:0], graine[2:0], rnd[6:0]} & zone;             // même banque, autre ligne
                    default: e_a <= i[24:0];
                endcase
                i <= i + 26'd1;
                if (i + 26'd1 == r_n) fini_em <= 1'b1;
                if (fin_grp) begin
                    rnd <= xs(rnd);
                    if (r_iso) begin pause <= 1'b1; trou <= 6'd16 + {1'b0, rnd[31:27]}; end
                end
            end
            // Essai isolé : tout doit être revenu, puis 16 à 47 cycles de repos avant le groupe suivant
            if (pause && dans_tuyau == 5'd0 && lec_dues == 8'd0) begin
                if (trou != 6'd0) trou <= trou - 6'd1; else pause <= 1'b0;
            end
            if (actif && fini_em && dans_tuyau == 5'd0 && lec_dues == 8'd0) begin
                vidange <= vidange + 4'd1;                                               // laisse finir la comparaison
                if (vidange == 4'd15) begin actif <= 1'b0; fin <= 1'b1; end
            end
            if (bloque) actif <= 1'b0;
        end
    end

    // ---- donnée à écrire (3 étages), puis file de 16 et registre de sortie ----
    wire [255:0] mo_d;
    wire [31:0]  mo_m;
    ddt_motif u_ecr (.clk(clk), .a(e_a), .graine(graine), .mode(r_mot), .d(mo_d), .m(mo_m));
    localparam integer LC = 1 + 25 + 5 + 2;
    reg  [LC-1:0] c1, c2, c3;
    reg           v1, v2, v3;
    always @(posedge clk or negedge rst_n) if (!rst_n) {v1, v2, v3} <= 3'd0; else {v1, v2, v3} <= {e_v, v1, v2};
    always @(posedge clk) begin c1 <= {e_we, e_a, e_ix, e_prem, e_der}; c2 <= c1; c3 <= c2; end

    localparam integer LF = LC + 32 + 256;
    (* ram_style = "distributed", syn_ramstyle = "distributed_ram" *) reg [LF-1:0] file [0:15];
    reg  [3:0]    f_e, f_l;
    reg  [4:0]    f_nb;
    reg           o_v, o_we, o_prem, o_der;
    reg  [24:0]   o_a;
    reg  [4:0]    o_ix;
    reg  [31:0]   o_m;
    reg  [255:0]  o_d;
    reg  [15:0]   o_t;
    wire          ok     = cmd_ready && (!o_we || wr_data_rdy);
    assign        prise  = o_v && ok;
    wire          charge = (!o_v || ok) && (f_nb != 5'd0);
    always @(posedge clk) if (v3) file[f_e] <= {c3, (r_msk ? mo_m : 32'd0), mo_d};
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin f_e <= 4'd0; f_l <= 4'd0; f_nb <= 5'd0; o_v <= 1'b0; end
        else begin
            f_e  <= f_e + {3'd0, v3};
            f_l  <= f_l + {3'd0, charge};
            f_nb <= f_nb + {4'd0, v3} - {4'd0, charge};
            if (charge) o_v <= 1'b1; else if (ok) o_v <= 1'b0;
        end
    always @(posedge clk) if (charge) begin
        {o_we, o_a, o_ix, o_prem, o_der, o_m, o_d} <= file[f_l];
        o_t <= temps + 16'd1;                                                            // cycle où la commande devient visible
    end
    assign cmd_en       = prise;
    assign cmd          = {2'b00, ~o_we};                                                // 0 = écrire, 1 = lire
    assign addr         = {1'b0, o_a[9:7], o_a[24:10], o_a[6:0], 3'b000};                // rang, banque, ligne, colonne
    assign wr_data      = o_d;
    assign wr_data_mask = o_m;
    assign wr_data_en   = prise && o_we;

    // =========================================================================
    //  3. Réponses : info de la lecture, comparaison, statistiques
    // =========================================================================
    localparam integer LI = 25 + 5 + 2 + 16 + 16;
    (* ram_style = "distributed", syn_ramstyle = "distributed_ram" *) reg [LI-1:0] info [0:127];
    reg  [6:0]  n_e, n_l;
    reg  [7:0]  en_vol;                                                                  // lectures dans l'IP
    reg  [15:0] t_grp;
    wire        pr_lec = prise && !o_we;
    wire [15:0] t_grp1 = o_prem ? o_t : t_grp;
    always @(posedge clk) if (pr_lec) begin info[n_e] <= {o_a, o_ix, o_prem, o_der, o_t, t_grp1}; t_grp <= t_grp1; end

    reg          parasite;                                                               // réponse que personne n'attendait
    reg  [255:0] rd1, rd2, rd3, rd4, rd5, di5, rd6, di6, rd7, di7;
    reg  [LI-1:0] in1;
    reg  [15:0]  t1;
    reg  [8:2]   rv;
    reg  [24:0]  a2, a3, a4, a5, a6, a7, a8;
    reg  [4:0]   ix2, ix3, ix4, ix5, ix6, ix7;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin n_e <= 7'd0; n_l <= 7'd0; en_vol <= 8'd0; rv1 <= 1'b0; parasite <= 1'b0; rv <= 7'd0; end
        else begin
            n_e    <= n_e + {6'd0, pr_lec};
            rv1    <= rd_data_valid && (en_vol != 8'd0);
            if (rd_data_valid && en_vol == 8'd0) parasite <= 1'b1;
            if (rd_data_valid && en_vol != 8'd0) n_l <= n_l + 7'd1;
            en_vol <= en_vol + {7'd0, pr_lec} - {7'd0, rd_data_valid && en_vol != 8'd0};
            rv     <= {rv[7:2], rv1};
        end
    wire [24:0] in1_a;  wire [4:0] in1_ix;  wire in1_prem, in1_der;  wire [15:0] in1_t, in1_tg;
    assign {in1_a, in1_ix, in1_prem, in1_der, in1_t, in1_tg} = in1;
    wire [255:0] att4;
    ddt_motif u_att (.clk(clk), .a(in1_a), .graine(graine), .mode(r_mot), .d(att4), .m());
    always @(posedge clk) begin
        rd1 <= rd_data;  in1 <= info[n_l];  t1 <= temps;
        rd2 <= rd1;  rd3 <= rd2;  rd4 <= rd3;                                            // attend le motif (3 étages)
        rd5 <= rd4;  di5 <= rd4 ^ att4;
        rd6 <= rd5;  di6 <= di5;
        rd7 <= rd6;  di7 <= di6;
        {a2, a3, a4, a5, a6, a7, a8} <= {in1_a, a2, a3, a4, a5, a6, a7};
        {ix2, ix3, ix4, ix5, ix6, ix7} <= {in1_ix, ix2, ix3, ix4, ix5, ix6};
    end
    // étage 6 : mots faux ; 7 : verdict et numéro du premier mot faux ; 8 : ce mot, lu et attendu
    reg  [7:0]  voie6;                                                                   // mots de 32 bits faux
    reg  [31:0] fil6;                                                                    // fils DQ faux
    reg         faux7, faux8;
    reg  [2:0]  sel7;
    reg  [31:0] fil7, lu8, at8;
    integer k, q;
    always @(posedge clk) begin
        faux7 <= rv[6] && (voie6 != 8'd0);  fil7 <= fil6;
        for (q = 7; q >= 0; q = q - 1) if (voie6[q]) sel7 <= q[2:0];
        faux8 <= faux7;  lu8 <= rd7[32*sel7 +: 32];  at8 <= rd7[32*sel7 +: 32] ^ di7[32*sel7 +: 32];
        for (k = 0; k < 8; k = k + 1) voie6[k] <= |di5[32*k +: 32];
        fil6 <= di5[31:0] | di5[63:32] | di5[95:64] | di5[127:96] | di5[159:128] | di5[191:160] | di5[223:192] | di5[255:224];
    end

    reg  [31:0]  n_err, dq_ou, l_som, f_som, cyc, cyc_fin;
    reg  [15:0]  l_min, l_max;
    reg  [25:0]  fil_b, fil_h;                                                           // essai FILS : index faux, par moitié du bus
    reg          c_ok, cyc_on;
    reg  [31:0]  c_lu, c_att;                                                             // première erreur
    reg  [24:0]  c_a;
    reg  [7:0]   vol_max;
    reg          l_v, f_v;
    reg  [15:0]  l_d, f_d;
    reg  [CHIEN:0] chien;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            n_err <= 32'd0; dq_ou <= 32'd0; l_som <= 32'd0; f_som <= 32'd0; cyc <= 32'd0; cyc_fin <= 32'd0;
            l_min <= 16'hFFFF; l_max <= 16'd0; fil_b <= 26'd0; fil_h <= 26'd0; c_ok <= 1'b0; cyc_on <= 1'b0;
            c_lu <= 32'd0; c_att <= 32'd0; c_a <= 25'd0; vol_max <= 8'd0;
            l_v <= 1'b0; f_v <= 1'b0; l_d <= 16'd0; f_d <= 16'd0; chien <= 0; bloque <= 1'b0;
        end else begin
            l_v <= rv1 && in1_prem;  l_d <= t1 - in1_t;
            f_v <= rv1 && in1_der;   f_d <= t1 - in1_tg;
            if (go) begin
                n_err <= 32'd0; dq_ou <= 32'd0; l_som <= 32'd0; f_som <= 32'd0; cyc <= 32'd0; cyc_fin <= 32'd0; cyc_on <= 1'b0;
                l_min <= 16'hFFFF; l_max <= 16'd0; fil_b <= 26'd0; fil_h <= 26'd0; c_ok <= 1'b0; vol_max <= 8'd0;
            end else begin
                // durée : de la première commande présentée au dernier échange avec l'IP
                if (actif && (cyc_on || o_v)) begin
                    cyc_on <= 1'b1; cyc <= cyc + 32'd1;
                    if (prise || rd_data_valid) cyc_fin <= cyc + 32'd1;
                end
                if (en_vol > vol_max) vol_max <= en_vol;
                if (l_v) begin
                    l_som <= l_som + {16'd0, l_d};
                    if (l_d < l_min) l_min <= l_d;
                    if (l_d > l_max) l_max <= l_d;
                end
                if (f_v) f_som <= f_som + {16'd0, f_d};
                if (faux7) begin
                    n_err <= n_err + 32'd1;
                    dq_ou <= dq_ou | fil7;
                    if (|fil7[15:0])  fil_b[ix7] <= 1'b1;
                    if (|fil7[31:16]) fil_h[ix7] <= 1'b1;
                end
                if (faux8 && !c_ok) begin c_ok <= 1'b1; c_lu <= lu8; c_att <= at8; c_a <= a8; end
            end
            // chien de garde
            if (!actif || prise || rd_data_valid) chien <= 0; else if (!chien[CHIEN]) chien <= chien + 1'b1;
            if (chien[CHIEN] || parasite) bloque <= 1'b1;
        end

    // =========================================================================
    //  4. Séquenceur
    // =========================================================================
    `include "ddt_textes.vh"
    localparam [3:0] S_TITRE = 4'd0, S_PARAM = 4'd1, S_ATT = 4'd2, S_COURS = 4'd3, S_DIV = 4'd4, S_NOM = 4'd5, S_QUEUE = 4'd6,
                     S_DETAIL = 4'd7, S_SUIV = 4'd8, S_BLOQUE = 4'd9, S_MORT = 4'd10, S_IMPR = 4'd11;
    reg  [3:0]  s, s_ret;
    reg  [31:0] attente, sec_div, secondes, passage, tot_err;
    reg  [31:0] v_debit, v_lat, v_fin;
    reg         im_go, im_fin;
    reg  [10:0] im_ptr;
    // division : 48 bits / 32 bits, un bit par cycle
    reg  [47:0] dv_n;
    reg  [31:0] dv_d, dv_r, dv_q;
    reg  [5:0]  dv_c;
    reg  [1:0]  dv_k;
    wire [32:0] dv_e = {dv_r, dv_n[47]};
    wire        dv_g = (dv_e >= {1'b0, dv_d});
    wire [31:0] n_grp = {6'd0, r_n >> r_g};
    // essai FILS : toute erreur ailleurs que sur A14 (bit 24) est un vrai défaut
    wire [25:0] fil_faux = (fil_b | fil_h) & 26'h2FF_FFFF;
    wire [31:0] capacite = (fil_b[24] ? 32'd256 : 32'd512) + (fil_h[24] ? 32'd256 : 32'd512);
    reg  [31:0] cap_mo;
    assign      faute = (tot_err != 32'd0) || bloque;

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            s <= S_TITRE; s_ret <= S_PARAM; t <= 5'd0; petit <= 1'b0; go <= 1'b0; graine <= 32'h1D3A_5C97;
            attente <= 32'd0; sec_div <= 32'd0; secondes <= 32'd0; passage <= 32'd1; tot_err <= 32'd0;
            v_debit <= 32'd0; v_lat <= 32'd0; v_fin <= 32'd0; im_go <= 1'b0; im_ptr <= 11'd0; cap_mo <= 32'd0; bat <= 1'b0;
            r_op <= LIT; r_mot <= MA; r_g <= 2'd0; r_am <= SUIVI; r_colle <= 1'b1; r_iso <= 1'b0; r_msk <= 1'b0; r_n <= 26'd0;
            dv_n <= 48'd0; dv_d <= 32'd1; dv_r <= 32'd0; dv_q <= 32'd0; dv_c <= 6'd0; dv_k <= 2'd0;
        end else begin
            go <= 1'b0; im_go <= 1'b0;
            if (sec_div == SEC_CYC - 1) begin sec_div <= 32'd0; secondes <= secondes + 32'd1; end else sec_div <= sec_div + 32'd1;
            case (s)
                S_TITRE: begin im_ptr <= TX_TITRE; im_go <= 1'b1; s <= S_IMPR; s_ret <= S_PARAM; end
                S_PARAM: begin
                    r_op <= p_op; r_mot <= p_mot; r_g <= p_g; r_am <= p_am; r_colle <= p_colle; r_iso <= p_iso; r_msk <= p_msk; r_n <= p_n;
                    attente <= p_att ? RET_CYC : 32'd2;
                    s <= (p_q == Q_BIL) ? S_NOM : S_ATT;
                end
                S_ATT: if (attente != 32'd0) attente <= attente - 32'd1; else begin go <= 1'b1; s <= S_COURS; end
                S_COURS:
                    if (bloque) s <= S_BLOQUE;
                    else if (fin) begin
                        bat <= ~bat;
                        tot_err <= tot_err + ((r_am == FILS) ? {31'd0, fil_faux != 26'd0} : n_err);
                        if (r_am == FILS && r_op == LIT) begin petit <= fil_b[24] | fil_h[24]; cap_mo <= capacite; end
                        dv_k <= 2'd0; dv_c <= 6'd0; dv_r <= 32'd0;
                        dv_n <= ({22'd0, r_n} << 11) + ({22'd0, r_n} << 10) + ({22'd0, r_n} << 7);      // paquets x 3200 / cycles = Mo/s
                        dv_d <= cyc_fin;
                        s <= (p_q == Q_RIEN) ? S_SUIV : S_DIV;
                    end
                S_DIV:
                    if (dv_c != 6'd48) begin
                        dv_r <= dv_g ? (dv_e[31:0] - dv_d) : dv_e[31:0];
                        dv_q <= {dv_q[30:0], dv_g};  dv_n <= dv_n << 1;  dv_c <= dv_c + 6'd1;
                    end else begin
                        dv_c <= 6'd0; dv_r <= 32'd0; dv_k <= dv_k + 2'd1; dv_d <= n_grp;
                        case (dv_k)
                            2'd0:    begin v_debit <= dv_q; dv_n <= ({16'd0, l_som} << 3) + ({16'd0, l_som} << 1); end   // moyenne x 10
                            2'd1:    begin v_lat   <= dv_q; dv_n <= ({16'd0, f_som} << 3) + ({16'd0, f_som} << 1); end
                            default: begin v_fin   <= dv_q; s <= S_NOM; end
                        endcase
                    end
                S_NOM:   begin im_ptr <= tx_nom(t); im_go <= 1'b1; s <= S_IMPR; s_ret <= S_QUEUE; end
                S_QUEUE: begin
                    im_go <= 1'b1; s <= S_IMPR; s_ret <= (n_err != 32'd0 && r_am != FILS && p_q != Q_BIL) ? S_DETAIL : S_SUIV;
                    case (p_q)
                        Q_ADR:   im_ptr <= TX_ADR;
                        Q_LEC:   im_ptr <= TX_LEC;
                        Q_ECR:   im_ptr <= TX_ECR;
                        Q_LAT:   im_ptr <= TX_LAT;
                        Q_GRP:   im_ptr <= TX_GRP;
                        Q_ERR:   im_ptr <= TX_ERR;
                        default: im_ptr <= TX_BIL;
                    endcase
                end
                S_DETAIL: begin im_ptr <= TX_DETAIL; im_go <= 1'b1; s <= S_IMPR; s_ret <= S_SUIV; end
                S_SUIV: begin
                    s <= S_PARAM;
                    if (p_q == Q_BIL) begin t <= 5'd2; passage <= passage + 32'd1; graine <= xs(graine); end
                    else t <= t + 5'd1;
                end
                S_BLOQUE: begin im_ptr <= TX_BLOQUE; im_go <= 1'b1; s <= S_IMPR; s_ret <= S_MORT; end
                S_IMPR:   if (im_fin) s <= s_ret;
                default:  s <= S_MORT;                                                   // arrêt : attendre le reset
            endcase
        end

    // =========================================================================
    //  5. Imprimeur : lit un texte (fini par 0) ; un octet >= 80h = un nombre à écrire
    //     octet = 1 ff ccccc : ff = 0 décimal, 1 décimal avec un chiffre après la virgule, 2 hexadécimal ; c = champ
    // =========================================================================
    localparam [2:0] I_REPOS = 3'd0, I_LIT = 3'd1, I_DEC = 3'd2, I_CONV = 3'd3, I_CHIF = 3'd4, I_LIT2 = 3'd5;
    reg  [2:0]  im;
    reg  [10:0] ptr;
    reg  [7:0]  car_m, car;
    reg  [31:0] val;
    reg  [39:0] bcd;
    reg  [1:0]  fmt;
    reg  [5:0]  nb;
    reg  [3:0]  pos;
    reg         vu, virg;
    reg  [7:0]  u_data;
    reg         u_start;
    wire        u_pret;
    ddt_uart_tx #(.CPB(UART_CPB)) u_tx (.clk(clk), .rst_n(rst_n), .data(u_data), .start(u_start), .pret(u_pret), .tx(uart_tx));
    wire        libre = u_pret && !u_start;
    always @(posedge clk) begin car_m <= texte(ptr); car <= car_m; end                   // 2e registre : la sortie d'une BSRAM est lente

    reg  [31:0] champ;
    always @* case (car[4:0])
        5'd0:  champ = n_err;                 5'd1:  champ = v_debit;             5'd2:  champ = {16'd0, l_min};
        5'd3:  champ = v_lat;                 5'd4:  champ = {16'd0, l_max};      5'd5:  champ = v_fin;
        5'd6:  champ = passage;               5'd7:  champ = tot_err;             5'd8:  champ = calib_us;
        5'd9:  champ = {6'd0, fil_b};         5'd10: champ = {6'd0, fil_h};       5'd11: champ = cap_mo;
        5'd12: champ = dq_ou;                 5'd13: champ = {7'd0, c_a};         5'd14: champ = c_att;
        5'd15: champ = c_lu;                  5'd16: champ = {24'd0, vol_max};    5'd17: champ = secondes;
        5'd18: champ = {24'd0, en_vol};       default: champ = {27'd0, t};
    endcase
    wire [3:0]  chif = bcd[4*pos +: 4];
    function [39:0] plus3; input [39:0] b; integer j;                                    // double dabble : +3 si le chiffre vaut 5 ou plus
        begin plus3 = b; for (j = 0; j < 10; j = j + 1) if (b[4*j +: 4] >= 4'd5) plus3[4*j +: 4] = b[4*j +: 4] + 4'd3; end
    endfunction
    wire [39:0] bcd3 = plus3(bcd);
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            im <= I_REPOS; ptr <= 11'd0; val <= 32'd0; bcd <= 40'd0; fmt <= 2'd0; nb <= 6'd0; pos <= 4'd0; vu <= 1'b0; virg <= 1'b0;
            u_data <= 8'd0; u_start <= 1'b0; im_fin <= 1'b0;
        end else begin
            u_start <= 1'b0; im_fin <= 1'b0;
            case (im)
                I_REPOS: if (im_go) begin ptr <= im_ptr; im <= I_LIT; end
                I_LIT:   im <= I_LIT2;
                I_LIT2:  im <= I_DEC;
                I_DEC:
                    if (car == 8'd0) begin if (libre) begin im_fin <= 1'b1; im <= I_REPOS; end end
                    else if (!car[7]) begin if (libre) begin u_data <= car; u_start <= 1'b1; ptr <= ptr + 11'd1; im <= I_LIT; end end
                    else begin val <= champ; fmt <= car[6:5]; bcd <= 40'd0; nb <= 6'd32; ptr <= ptr + 11'd1; vu <= 1'b0; virg <= 1'b0; im <= I_CONV; end
                I_CONV:
                    if (fmt == 2'd2) begin bcd <= {8'd0, val}; pos <= 4'd7; vu <= 1'b1; im <= I_CHIF; end
                    else if (nb != 6'd0) begin {bcd, val} <= {bcd3[38:0], val, 1'b0}; nb <= nb - 6'd1; end
                    else begin pos <= 4'd9; im <= I_CHIF; end
                default:                                                                 // I_CHIF : un chiffre à la fois, sans zéros en tête
                    if (!vu && chif == 4'd0 && pos > ((fmt == 2'd1) ? 4'd1 : 4'd0)) pos <= pos - 4'd1;
                    else if (libre) begin
                        vu <= 1'b1; u_start <= 1'b1;
                        if (fmt == 2'd1 && pos == 4'd0 && !virg) begin u_data <= ","; virg <= 1'b1; end
                        else begin
                            u_data <= (chif < 4'd10) ? (8'h30 + {4'd0, chif}) : (8'h37 + {4'd0, chif});
                            if (pos == 4'd0) im <= I_LIT; else pos <= pos - 4'd1;
                        end
                    end
            endcase
        end
endmodule
