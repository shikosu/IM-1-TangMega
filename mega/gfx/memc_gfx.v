// =============================================================================
//  im1gfx_memc (version de portage, Tang Mega 138K) : cache commun a tous les clients de la memoire de la carte graphique, devant une memoire a gros debit
//  et a latence elevee (DDR3). Memes ports de clients qu'im1gfx_sdram (en-tete de sdram_gfx.v), plus : donnees du balayage a part (c_rdata0),
//  ecriture constante (f_*), indices de prechargement (h_*).
// =============================================================================
//  Cache : 2 voies x 2^LS ensembles x 32 octets (LS = 8 : 16 Kio, 8 BSRAM), ecriture differee, SANS lecture lors d'une ecriture : chaque ligne garde
//  un bit par demi-mot ecrit (D). Tous les clients passent par la meme recherche (etage X) : c'est le point de coherence, aucun vidage n'est
//  necessaire (SWAP, GFX_STAT[1], fenetre du CPU, CALL). Le balayage ne range rien dans le cache : s'il trouve une ligne modifiee, elle est d'abord
//  recopiee en memoire (sans changer d'etat), puis lue ; les commandes partent dans l'ordre, donc il lit la bonne valeur.
//  Etats d'une ligne : V valide ; F complete ; P remplissage demande ; D[15:0] demi-mots ecrits. Un demi-mot est bon si F ou son bit D.
//  Recherche en 3 etages : S choisit l'operation, T lit les etiquettes, X agit. Jusqu'a une operation par cycle. L'etat d'une source n'avance qu'en X :
//  S ajoute au numero de ligne le nombre d'operations de cette source deja dans T et X. Une operation qui ne peut pas se faire (les 2 voies fermees) ou
//  dont l'ensemble vient d'etre modifie est jetee et recommencee. Priorite : retour de remplissage > balayage > ligne des clients 1-3 > prechargement.
//  Y : envoie 0, 1 ou 2 commandes a la memoire (l'ecriture d'abord).
//  Lectures en vol : file d'ordre de 2^OQ lignes ; les mots sont rendus dans l'ordre ; plusieurs rafales peuvent etre en vol.
//  Une ecriture attend que toutes les lectures d'avant soient rendues ; une lecture attend que les ecritures d'avant soient dans le cache.
`timescale 1ns/1ps
module im1gfx_memc #(parameter integer LS = 8, parameter integer OQ = 4, parameter integer HINTS = 1, parameter integer FILL = 1) (
    input  wire         clk, rst_n,
    input  wire         mem_pret,                 // calibration de la DDR3 finie
    output reg          init_done,
    input  wire [3:0]   c_req, c_we,
    input  wire [83:0]  c_addr,
    input  wire [35:0]  c_len,
    output reg  [3:0]   c_ack, c_wreq,
    input  wire [127:0] c_wdata,
    input  wire [7:0]   c_wmask,
    output reg  [3:0]   c_rvalid,
    output reg  [31:0]  c_rdata,                  // clients 1 a 3
    output reg  [31:0]  c_rdata0,                 // client 0 (balayage)
    // ecriture constante du client 2 : avec c_req[2] et c_we[2] ; pas de c_wreq ; f_m[0] : 1re moitie du 1er mot non ecrite, f_m[1] : 2e moitie du dernier mot
    input  wire         f_v,
    input  wire [15:0]  f_c,
    input  wire [1:0]   f_m,
    // prechargement (impulsion ; un nouveau descripteur remplace le precedent)
    input  wire         h_v,                      // descripteur : h_r lignes de h_w demi-mots, a partir de h_a0 (pas h_s0) et de h_a1 (pas h_s1), plans h_e
    input  wire [1:0]   h_e,
    input  wire [21:0]  h_a0, h_a1, h_s0, h_s1,
    input  wire [11:0]  h_w, h_r,
    input  wire         h_pas,                    // le client a fini une ligne : le prechargement garde une avance bornee
    // ecriture double du client 2 : les memes mots, avec les memes masques, vont aussi a partir de d2_a, donnees d2_d
    input  wire         d2_v,
    input  wire [20:0]  d2_a,
    input  wire [31:0]  d2_d,
    // memoire : commandes dans l'ordre ; un paquet = 32 octets ; m_m : 1 = demi-mot non ecrit
    output reg          m_v, m_we,
    output reg  [17:0]  m_a,
    output reg  [255:0] m_d,
    output reg  [15:0]  m_m,
    input  wire         m_r,
    input  wire         r_v,
    input  wire [255:0] r_d,
    output wire         r_r,
    output wire         repos                     // rien en cours (mesures)
);
    localparam integer NS = 1 << LS, TW = 18 - LS, NQ = 1 << OQ;
    // ---------------- etiquettes : {V, F, P, D[15:0], tag} (RAM distribuee, lecture asynchrone) ----------------
    reg  [TW+18:0] t0 [0:NS-1] /* synthesis syn_ramstyle = "distributed_ram" */;
    reg  [TW+18:0] t1 [0:NS-1] /* synthesis syn_ramstyle = "distributed_ram" */;
    reg  [NS-1:0]  lru = {NS{1'b0}};             // voie a jeter ; valeur de depart obligatoire : le prechargement remplit les 2 voies sans la mettre a jour
    reg  [LS:0]    ini;                            // effacement des etiquettes au depart
    // ---------------- donnees : 8 BSRAM de 2 x NS mots de 32 bits, port A ecriture par demi-mot, port B lecture ----------------
    reg  [255:0] dm [0:2*NS-1];
    reg          a_we; reg [LS:0] a_a; reg [255:0] a_d; reg [15:0] a_be;
    reg          b_re; reg [LS:0] b_a; reg [255:0] qb;
    integer k;
    // L'ecriture part un cycle apres X : la ligne evincee est lue par le port B pendant X. Lire et ecrire le meme mot dans le meme cycle est interdit
    // (UG300) ; l'operation suivante vise toujours un autre ensemble, et une ligne remplie n'est rendue aux clients qu'un cycle plus tard (fr_d).
    reg          ar_we; reg [LS:0] ar_a; reg [255:0] ar_d; reg [15:0] ar_be; reg fr_d; reg [LS:0] fr_l;
    always @(posedge clk or negedge rst_n) if (!rst_n) ar_we <= 1'b0; else ar_we <= a_we;
    always @(posedge clk) begin
        ar_a <= a_a; ar_d <= a_d; ar_be <= a_be;
        if (ar_we) for (k = 0; k < 16; k = k + 1) if (ar_be[k]) dm[ar_a][16*k +: 16] <= ar_d[16*k +: 16];
        if (b_re) qb <= dm[b_a];
    end
    // ---------------- demandes de lecture en vol vers la memoire : {balayage, ensemble, voie} ----------------
    reg  [LS+1:0] vf [0:63]; reg [5:0] vfw, vfr; reg [6:0] vfn;
    // vh : la plus ancienne demande, dans une bascule (elle est rangee bien avant que sa donnee revienne) ; vf_nz : il y en a une (un cycle de retard, meme raison)
    reg  [LS+1:0] vh; reg vf_nz; wire [5:0] vfr1 = vfr + 6'd1;
    always @(posedge clk) vh <= r_r ? vf[vfr1] : vf[vfr];
    always @(posedge clk or negedge rst_n) if (!rst_n) vf_nz <= 1'b0; else vf_nz <= (vfn != 7'd0);
    // ---------------- file d'ordre des lignes a rendre aux clients 1-3 ----------------
    reg  [NQ-1:0] ov, ordy; reg [LS:0] oa [0:NQ-1]; reg [2:0] of_ [0:NQ-1], ol [0:NQ-1]; reg [1:0] oc [0:NQ-1];
    reg  [OQ-1:0] ow, or_; reg [OQ:0] on;
    // ---------------- lignes ecrites en attente de X ----------------
    // 8 places : une ecriture n'est demandee que si wqn <= 3, et 4 lignes au plus sont deja en route (mot demande ce cycle, w1, w2, w3).
    reg  [17:0]  wq_l [0:7]; reg [255:0] wq_d [0:7]; reg [15:0] wq_m [0:7]; reg [2:0] wqw, wqr; reg [3:0] wqn;
    reg  [17:0]  vq_l [0:7]; reg [255:0] vq_d [0:7]; reg [15:0] vq_m [0:7]; reg [2:0] vqw, vqr; reg [3:0] vqn;      // 2e plan (ecriture double)
    // ---------------- facade des clients 1 a 3 ----------------
    localparam [1:0] F_ID = 0, F_WR = 1, F_RD = 2, F_FL = 3;
    reg  [1:0]  fs, fp;                            // etat, client servi
    reg  [20:0] fa; reg [8:0] fn;                  // mot courant, mots restants
    reg          lv;                               // un mot de lecture sort ce cycle
    reg  [9:0]  rdo;                               // mots de lecture pas encore rendus
    reg  [15:0] fc; reg [1:0] fm; reg ffirst;
    reg         w1, w1l; reg [20:0] w1a; reg [1:0] w1p;                                // mot demande : c_wreq = 1 pendant ce cycle
    reg         w2, w2l; reg [20:0] w2a; reg [1:0] w2p;                                // sa donnee est sur c_wdata
    reg         w3, w3l; reg [20:0] w3a; reg [31:0] w3_d, w3_d2; reg [1:0] w3_m;       // sa donnee est ici, dans un registre : l'assemblage part de la (chemin A)
    reg         fd, w1d, w2d, w3d; reg [20:0] fb, w1b, w2b, w3b; reg [255:0] va_d; reg [15:0] va_m;      // 2e plan
    reg [255:0] wa_d; reg [15:0] wa_m;                                                 // ligne en cours d'assemblage
    wire [3:0]  rq = c_req & ~c_ack;
    // Ecritures de la fenetre du CPU groupees : apres chacune, la place reste a la fenetre res1 cycles (la suivante met 4 cycles a arriver). Sans cela, chacune des 16
    // ecritures en attente laissait passer une rafale entiere du moteur, et la lecture derriere elles depassait 768 cycles du bus (tb_g2d54). 4 de suite au plus : sinon un CPU
    // qui martele la fenetre affamerait le moteur.
    reg  [2:0]  res1; reg [2:0] ns1; wire res = (res1 != 3'd0);
    wire [1:0]  gp = rq[1] ? 2'd1 : (rq[2] & ~res) ? 2'd2 : 2'd3;
    wire        gany = rq[1] | (|rq[3:2] & ~res);
    wire [20:0] ga = c_addr[gp*21 +: 21]; wire [8:0] gn = c_len[gp*9 +: 9]; wire gw = c_we[gp];
    wire        gd2 = gw & (gp == 2'd2) & d2_v;
    wire        gf = gw & (gp == 2'd2) & f_v & (FILL != 0);
    wire        place_w = ~|wqn[3:2] & ~|vqn[3:2];
    // Demande choisie, dans des bascules (chemin B) : c_ack part quand elle y entre, la rafale commence au plus tot un cycle apres. Pour ne pas perdre ce cycle, elle est
    // choisie des qu'il reste au plus 7 mots a la rafale en cours ; pas avant, sinon la fenetre du CPU (client 1) attendrait une rafale de plus.
    reg         p_v, p_w, p_d2, p_f; reg [1:0] p_c; reg [20:0] p_a, p_a2; reg [8:0] p_n; reg [15:0] p_fc; reg [1:0] p_fm;
    wire        prend = ~p_v & gany & init_done & ((fs == F_ID) | (fn[8:3] == 6'd0));
    // Une ecriture attend aussi que le 2e plan des ecritures doubles d'avant soit dans le cache : l'etage S sert wq avant vq, elle passerait devant (faute F1 de sim/attaque).
    wire        vq_fini = (vqn == 4'd0) & ~(w1 & w1d) & ~(w2 & w2d) & ~(w3 & w3d);
    // ecr_ok : une ecriture peut commencer au prochain cycle ; calcule un cycle avant. Sans danger : une lecture ne peut pas s'intercaler (p_v retombe apres chaque depart),
    // un mot de plus en route tient dans les 8 places des files, et la fin d'une ecriture double est attendue par ~(fs == F_WR & fd).
    reg         ecr_ok; always @(posedge clk or negedge rst_n) if (!rst_n) ecr_ok <= 1'b0;
        else ecr_ok <= (rdo[9:1] == 9'd0) & (~rdo[0] | lv) & place_w & vq_fini & ~(fs == F_WR & fd);
    wire        pick = (fs == F_ID) & p_v & (~p_w | ecr_ok);
    wire [9:0]  nlg_p = {1'b0, p_n} + {7'd0, p_a[2:0]} + 10'd7;                     // [8:3] : lignes de cache de la demande (33 au plus)
    reg         p_libre /* synthesis syn_preserve = 1 */;                          // copie de ~p_v, pour les autorisations des bascules p_*
    always @(posedge clk or negedge rst_n) if (!rst_n) p_libre <= 1'b1; else p_libre <= prend ? 1'b0 : pick ? 1'b1 : ~p_v;
    always @(posedge clk) if (p_libre) begin p_c <= gp; p_w <= gw; p_d2 <= gd2; p_f <= gf; p_a <= ga; p_n <= gn; p_a2 <= d2_a; p_fc <= f_c; p_fm <= f_m; end
    // ---------------- balayage ----------------
    reg  [255:0] sf [0:31]; reg [4:0] sfw, sfr; reg [5:0] sfn, sfres;                // FIFO de paquets ; sfres : places reservees
    reg          ss; reg [17:0] sl; reg [5:0] sn;                                   // rafale en cours de demande
    reg  [11:0]  sm [0:3]; reg [1:0] smw, smr; reg [2:0] smn;                       // {1er mot, longueur}
    reg          so; reg [2:0] sow; reg [8:0] son;                                  // rafale en cours de sortie
    wire [20:0]  sa0 = c_addr[20:0]; wire [8:0] sl0 = c_len[8:0];
    wire         s_pick = rq[0] & ~ss & init_done & (smn < 3'd4);
    wire [9:0]   s_nl = ({7'd0, sa0[2:0]} + {1'b0, sl0} + 10'd7) >> 3;
    // ---------------- prechargement ----------------
    reg  [17:0]  hl; reg [7:0] hn;                                                  // lignes de cache a demander
    reg  [21:0]  ha0, ha1, hs0, hs1; reg [11:0] hw, hr0, hr1; reg [1:0] he; reg hp; // descripteur (hr0, hr1 : lignes d'image restantes) ; hp : plan
    reg  signed [12:0] hav0, hav1; reg [1:0] hk;                                    // lignes d'image d'avance ; hk : par groupes de 4 lignes d'un meme plan
    wire [21:0]  hax = hp ? ha1 : ha0;
    wire [12:0]  hnl = ({9'd0, hax[3:0]} + {1'b0, hw} + 13'd15) >> 4;
    reg  signed [12:0] hmax;                                                        // avance permise, selon la largeur (registre)
    wire         hc0 = he[0] & (hr0 != 0) & (hav0 < hmax), hc1 = he[1] & (hr1 != 0) & (hav1 < hmax);
    wire         hcx = hp ? hc1 : hc0, hcy = hp ? hc0 : hc1;
    wire         hnv = (hn == 0) & hcx;                                             // ligne d'image suivante du plan hp
    // ================= etage X =================
    localparam [2:0] O_NO = 0, O_FR = 1, O_SC = 2, O_RD = 3, O_WR = 4, O_FL = 5, O_HI = 6;
    reg          y_w, y_r, y_c; reg [17:0] y_wa, y_ra; reg [15:0] y_m; reg [LS+1:0] y_t; reg [255:0] y_d; reg y_k;     // y_k : la donnee a ecrire est dans y_d (sinon qb)
    wire         y_libre = ~m_v | m_r;                                              // le registre de sortie peut etre charge ce cycle
    wire         y_fin = (~y_w & ~y_r) | (y_libre & (y_w ^ y_r));                   // Y sera vide au cycle suivant
    wire         fr_v  = r_v & vf_nz & ~vh[LS+1];
    // ---- S : choix ----
    reg          tv, tq2, q2; reg [2:0] top, op; reg [17:0] txl, xl;                 // etages T et X ; op : ce que X fait ce cycle (O_NO : rien), sort d'une bascule
    reg  [2:0]   op_s; reg [17:0] xl_s; reg q2_s;
    wire         vol_ok = (vfn < 7'd60);
    // Operations de chaque source deja en T (t*) et en X (x*) : R lecture ou constante, S balayage, W file wq, V file vq, H prechargement, F retour. Bascules chargees et
    // videes avec tv et op (avant : decodees ici, chemin q2 -> tv de la synthese du 30/12/2026).
    reg          tR, tS, tW, tV, tH, tF, xR, xS, xW, xV, xH, xF;
    wire [1:0]   kR = {1'b0, tR} + {1'b0, xR}, kS = {1'b0, tS} + {1'b0, xS}, kH = {1'b0, tH} + {1'b0, xH};
    wire [1:0]   kW = {1'b0, tW} + {1'b0, xW}, kV = {1'b0, tV} + {1'b0, xV};
    wire         kF = tF | xF;
    wire [9:0]   fz = {1'b0, fn} + {7'd0, fa[2:0]};                                  // mots jusqu'a la fin, depuis le debut de la ligne
    reg  [5:0]   nlg;                                                                // lignes de cache encore a traiter par la lecture ou la constante en cours
    wire         enc = (|nlg[5:2]) | (nlg[1:0] > kR);                                // il en reste au-dela de celles qui sont en T et en X (evite l'addition fn + fa)
    wire         pret_w = (wqn == 0) & (vqn == 0) & ~w1 & ~w2 & ~w3;
    wire [2:0]   wqk = wqr + {1'b0, kW}, vqk = vqr + {1'b0, kV};
    always @* begin
        op_s = O_NO; xl_s = {{TW{1'b0}}, vh[LS:1]}; q2_s = 1'b0;
        if (fr_v & ~kF) op_s = O_FR;
        else if (ss & (sn > {4'd0, kS}) & ({1'b0, sfres} + {5'd0, kS} < 7'd32) & vol_ok) begin op_s = O_SC; xl_s = sl + {16'd0, kS}; end
        else if (wqn > {2'b00, kW}) begin op_s = O_WR; xl_s = wq_l[wqk]; end
        else if (vqn > {2'b00, kV}) begin op_s = O_WR; xl_s = vq_l[vqk]; q2_s = 1'b1; end
        else if (fs == F_RD & pret_w & enc & (on + kR < NQ) & vol_ok) begin op_s = O_RD; xl_s = fa[20:3] + {16'd0, kR}; end
        else if (fs == F_FL & pret_w & enc) begin op_s = O_FL; xl_s = fa[20:3] + {16'd0, kR}; end
        else if (ini[LS] & (hn > {6'd0, kH}) & vol_ok & (vfn < 7'd40)) begin           // ini : pas de prechargement tant que les etiquettes s'effacent (faute F2)
            op_s = O_HI; xl_s = hl + {16'd0, kH}; end
    end
    // Copies du numero d'ensemble de T : chaque voie lit une RAM de 256 lignes, une seule bascule en pilotait trop. syn_preserve : l'outil ne doit pas les refondre.
    reg  [LS-1:0] ts0 /* synthesis syn_preserve = 1 */;
    reg  [LS-1:0] ts1 /* synthesis syn_preserve = 1 */;
    reg  [LS-1:0] tsl /* synthesis syn_preserve = 1 */;
    wire [LS-1:0] xs = xl[LS-1:0], ts = txl[LS-1:0];
    wire [TW-1:0] xt = xl[17:LS];
    // ---- T : etiquettes, lignes attendues par la file d'ordre, voie la plus ancienne ----
    wire [TW+18:0] tl0 = t0[ts0], tl1 = t1[ts1];
    reg  [TW+18:0] e0, e1; reg lruq, sal0, sal1, lk0, lk1, vlk;                      // sal : a recopier ; lk : voie fermee ; vlk : les deux le sont
    reg  [3:0]   pin0_n, pin1_n; always @* begin pin0_n = 0; pin1_n = 0; for (k = 0; k < NQ; k = k + 1) if (ov[k] && oa[k][LS:1] == ts) begin if (oa[k][0]) pin1_n[k & 3] = 1'b1; else pin0_n[k & 3] = 1'b1; end end
    // voie fermee : remplissage attendu, ou ligne attendue par la file d'ordre. Calcule en T (avant : en X, trop long)
    wire         lk0_n = tl0[TW+18] & (tl0[TW+16] | (|pin0_n)), lk1_n = tl1[TW+18] & (tl1[TW+16] | (|pin1_n));
    wire         gel, rate, tue;                                                     // X attend (T aussi) ; X jete ; T jete
    always @(posedge clk) if (~gel | rate) begin e0 <= tl0; e1 <= tl1; lk0 <= lk0_n; lk1 <= lk1_n; vlk <= lk0_n & lk1_n; lruq <= lru[tsl]; sal0 <= tl0[TW+18] & (|tl0[TW +: 16]); sal1 <= tl1[TW+18] & (|tl1[TW +: 16]); end
    // comparaison des etiquettes faite en T, dans le meme cycle que leur lecture : X part de deux bascules
    reg          h0, h1; always @(posedge clk) if (~gel | rate) begin h0 <= tl0[TW+18] & (tl0[TW-1:0] == txl[17:LS]); h1 <= tl1[TW+18] & (tl1[TW-1:0] == txl[17:LS]); end
    wire         hit = h0 | h1;
    wire [TW+18:0] eh = h1 ? e1 : e0;
    wire         eF = eh[TW+17], eP = eh[TW+16]; wire [15:0] eD = eh[TW +: 16];
    wire         vp = ~e0[TW+18] ? 1'b0 : ~e1[TW+18] ? 1'b1 : lruq;
    wire         vw = vp ? ~lk1 : lk0;                                              // la voie preferee, sinon l'autre
    wire [TW+18:0] ev = vw ? e1 : e0;
    wire         v_sale = vw ? sal1 : sal0;
    // demi-mots demandes par une lecture ou par une ecriture constante : calcules en T. La ligne qui est en T est la suivante si X en sert deja une.
    wire [2:0]   rf_n = xR ? 3'd0 : fa[2:0]; wire [9:0] fzt = xR ? fz - 10'd8 : fz;  // fzt : mots restants depuis le debut de cette ligne
    wire         der_n = (fzt <= 10'd8); wire [2:0] rl_n = der_n ? fzt[2:0] - 3'd1 : 3'd7;
    wire [7:0]   mots = (8'hFF << rf_n) & (8'hFF >> (3'd7 - rl_n));
    wire [15:0]  bes_n = {{2{mots[7]}}, {2{mots[6]}}, {2{mots[5]}}, {2{mots[4]}}, {2{mots[3]}}, {2{mots[2]}}, {2{mots[1]}}, {2{mots[0]}}};
    wire         fd_n = ffirst & ~xR & fm[0], ff_n = der_n & fm[1];                  // premier demi-mot, dernier demi-mot non ecrits
    wire [15:0]  flm_n = bes_n & ~(fd_n ? (16'd1 << {rf_n, 1'b0}) : 16'd0) & ~(ff_n ? (16'd2 << {rl_n, 1'b0}) : 16'd0);
    reg  [2:0]   rf, rl; reg der; reg [15:0] besoin, fl_m; reg f_part0;
    always @(posedge clk) if (~gel | rate) begin rf <= rf_n; rl <= rl_n; der <= der_n; besoin <= bes_n; fl_m <= flm_n; f_part0 <= ~(&flm_n); end
    wire [3:0]   rn_ = {1'b0, rl} - {1'b0, rf} + 4'd1;
    // tout est deja la : calcule pour les deux voies a la fois, la voie (h0, h1) ne choisit qu'a la fin (chemin X ; meme fonction qu'avec eF et eD)
    wire         ok0 = e0[TW+17] | ((besoin & ~e0[TW +: 16]) == 16'd0), ok1 = e1[TW+17] | ((besoin & ~e1[TW +: 16]) == 16'd0);
    wire         r_ok = h1 ? ok1 : (h0 & ok0);
    // ce que l'operation fait
    wire         is_w = (op == O_WR) | (op == O_FL & (hit | f_part0));              // ecriture dans le cache
    wire         byp  = (op == O_FL) & ~hit & ~f_part0;                             // ligne constante entiere : directement en memoire
    wire         rempl = (op == O_RD & ~r_ok & ~(hit & eP)) | (op == O_HI & (hit ? (~eF & ~eP) : ~vlk));                        // lire la ligne en memoire
    wire         neuf  = ((op == O_RD) | is_w | (op == O_HI & ~vlk)) & ~hit;        // prendre une voie
    wire         sc_wb = (op == O_SC) & (h1 ? sal1 : (h0 & sal0));                  // sal : V et au moins un bit D, calcule en T
    wire         besB  = (neuf & v_sale) | sc_wb;                                   // lire une ligne du cache pour l'ecrire en memoire
    wire         b_veut;                                                            // l'etage de sortie veut le port B
    // X attend des que Y ou le port B est pris, sans chercher si l'operation en aura besoin (sauf un retour de remplissage, qui ne s'en sert jamais). Un cycle est perdu
    // de temps en temps, mais l'autorisation d'avancer ne depend plus ni de « ligne complete ? » ni de la voie a evincer : c'etaient les chemins les plus longs.
    reg          b_pre;                                                              // la sortie des lectures va prendre le port B (voir plus bas)
    // Decodages de op, dans des bascules chargees et videes avec lui : opv = op != O_NO ; opx = ni O_NO ni O_FR ; opa = lecture, ecriture ou constante partielle (il lui
    // faut une voie) ; derx = derniere ligne d'une lecture ou d'une ecriture constante.
    reg          opv, opx, opa, derx;
    assign       gel  = opx & (~y_fin | b_pre);
    assign       rate = opa & vlk & ~h0 & ~h1;                                       // = neuf & vlk
    wire         x_go = opv & ~rate & ~gel;
    assign       tue  = rate | (tv & x_go & (xs == ts));
    wire         op_k = ~tv | tue | (top == O_HI & h_v);                             // rien n'entre en X (tv = 1 : top n'est jamais O_NO)
    wire         xw = hit ? h1 : vw;
    wire [15:0]  xm = (op == O_WR) ? (q2 ? vq_m[vqr] : wq_m[wqr]) : fl_m;
    assign       r_r = r_v & vf_nz & (vh[LS+1] | (op == O_FR));
    // ================= etage de sortie (lectures des clients 1-3) =================
    reg          q1v; reg [2:0] q1f, q1l; reg [1:0] q1c;                             // lecture du port B au cycle d'avant : la ligne est dans qb
    reg [255:0] lr; reg [2:0] li, ll; reg [1:0] lc;                 // ligne en cours de sortie
    reg          nv; reg [255:0] nr; reg [2:0] nf, nl; reg [1:0] nc;                 // ligne suivante
    wire         fin_l = lv & (li == ll);
    // b_pre : au prochain cycle, la ligne en tete de la file d'ordre sera lisible et la sortie pourra la prendre. Calcule un cycle avant, pour que la decision de bloquer X
    // parte d'une bascule. Deux raccourcis evitent de perdre ce cycle : lecture reussie dans une file vide, et remplissage attendu qui vient d'etre ecrit (fr_d).
    // Rien n'est lu au cycle qui suit un retour de remplissage (op = O_FR) : c'est celui ou ar_we ecrit la ligne, et lire le meme mot de BSRAM est interdit (UG300).
    wire         tete_n = (op != O_FR) & ((ov[or_] & (ordy[or_] | (fr_d & (oa[or_] == fr_l)))) | (x_go & (op == O_RD) & r_ok & (on == 0)));
    wire         nv_n   = (~lv | fin_l) ? (nv & q1v) : (nv | q1v);                   // nv au prochain cycle
    always @(posedge clk or negedge rst_n) if (!rst_n) b_pre <= 1'b0; else b_pre <= tete_n & ~b_veut & ~nv_n;
    assign       b_veut = b_pre & ~(y_w & ~y_k);                                     // la donnee qb de Y ne doit pas etre ecrasee
    always @* begin
        b_re = 0; b_a = b_veut ? oa[or_] : {xs, sc_wb ? h1 : vw};
        if (b_veut) b_re = 1;
        else if (x_go & besB) b_re = 1;
        a_we = 0; a_a = {xs, xw}; a_d = (op == O_WR) ? (q2 ? vq_d[vqr] : wq_d[wqr]) : {16{fc}}; a_be = xm;
        if (op == O_FR) begin a_we = 1; a_a = vh[LS:0]; a_d = r_d; a_be = ~(vh[0] ? e1[TW +: 16] : e0[TW +: 16]); end
        else if (x_go & is_w) a_we = 1;
    end
    // ligne prise par la sortie : de la reserve, sinon directement de qb
    integer i;
    wire [2:0] w_pos = w3a[2:0];
    reg  [255:0] wd_n; reg [15:0] wm_n;
    always @* begin wd_n = wa_d; wm_n = wa_m; wd_n[32*w_pos +: 32] = w3_d; wm_n[2*w_pos +: 2] = ~w3_m; end
    wire       w_fin   = w3 & (w3l | (w_pos == 3'd7));
    reg        wa_nz, va_nz;                                                        // la ligne en cours d'assemblage a deja un demi-mot ecrit
    wire       w3_nz   = ~(&w3_m);
    wire       wq_push = w_fin & (wa_nz | w3_nz);
    wire       wq_pop  = x_go & (op == O_WR) & ~q2, vq_pop = x_go & (op == O_WR) & q2;
    wire [2:0] v_pos   = w3b[2:0];
    reg  [255:0] vd_n; reg [15:0] vm_n;
    always @* begin vd_n = va_d; vm_n = va_m; vd_n[32*v_pos +: 32] = w3_d2; vm_n[2*v_pos +: 2] = ~w3_m; end
    wire       v_fin   = w3 & w3d & (w3l | (v_pos == 3'd7));
    wire       vq_push = v_fin & (va_nz | w3_nz);
    wire       w_go = (fs == F_WR) & place_w;
    reg  [TW+18:0] tn;
    always @* begin                                                                 // nouvelle etiquette
        tn = {1'b1, 1'b0, 1'b0, 16'd0, xt};
        if (hit) tn = eh;
        if (op == O_FR) begin tn = vh[0] ? e1 : e0; tn[TW+17] = 1'b1; tn[TW+16] = 1'b0; end
        else begin if (rempl) tn[TW+16] = 1'b1; if (is_w) tn[TW +: 16] = tn[TW +: 16] | xm; end
    end
    // l'etiquette est ecrite des que l'operation avance, meme inchangee : inutile d'attendre « ligne complete ? ». Sauf : balayage, ligne constante directe,
    // prechargement sans voie libre.
    wire       t_x  = (op == O_RD) | (op == O_WR) | ((op == O_FL) & (hit | f_part0)) | ((op == O_HI) & (hit | ~vlk));
    wire       t_we = ini[LS] ? ((op == O_FR) | (x_go & t_x)) : 1'b1;
    wire       t_w  = (op == O_FR) ? vh[0] : xw;
    always @(posedge clk) begin
        if (t_we & (~ini[LS] | ~t_w)) t0[ini[LS] ? xs : ini[LS-1:0]] <= ini[LS] ? tn : {(TW+19){1'b0}};
        if (t_we & (~ini[LS] |  t_w)) t1[ini[LS] ? xs : ini[LS-1:0]] <= ini[LS] ? tn : {(TW+19){1'b0}};
        if (x_go & (op == O_RD | op == O_WR | op == O_FL)) lru[xs] <= ~xw;
    end
    assign repos = (fs == F_ID) & ~p_v & ~w1 & ~w2 & ~w3 & (wqn == 0) & (vqn == 0) & (on == 0) & (vfn == 0) & ~y_w & ~y_r & ~m_v & ~ar_we & (hn == 0);
    always @(posedge clk or negedge rst_n) if (!rst_n) begin
        ini <= 0; init_done <= 0; fr_d <= 1'b0; fr_l <= 0; tv <= 1'b0; top <= O_NO; op <= O_NO; opv <= 1'b0; opx <= 1'b0; opa <= 1'b0; derx <= 1'b0; nlg <= 6'd0; {tR, tS, tW, tV, tH, tF, xR, xS, xW, xV, xH, xF} <= 12'd0; txl <= 18'd0; ts0 <= 0; ts1 <= 0; tsl <= 0; xl <= 18'd0; tq2 <= 1'b0; q2 <= 1'b0; c_ack <= 0; c_wreq <= 0; c_rvalid <= 0; fs <= F_ID; p_v <= 1'b0; res1 <= 3'd0; ns1 <= 3'd0; fp <= 0; fa <= 0; fn <= 0; rdo <= 0; fc <= 0; fm <= 0; ffirst <= 0;
        w1 <= 0; w1l <= 0; w1a <= 0; w1p <= 0; w2 <= 0; w2l <= 0; w2a <= 0; w2p <= 0; w3 <= 0; w3l <= 0; w3a <= 0; w3d <= 0; w3b <= 0; wa_nz <= 1'b0; va_nz <= 1'b0; wa_m <= 0; fd <= 0; fb <= 0; w1d <= 0; w2d <= 0; w1b <= 0; w2b <= 0; va_m <= 0; vqw <= 0; vqr <= 0; vqn <= 0; wqw <= 0; wqr <= 0; wqn <= 0; ov <= 0; ordy <= 0; ow <= 0; or_ <= 0; on <= 0; vfw <= 0; vfr <= 0; vfn <= 0;
        ss <= 0; sl <= 0; sn <= 0; smw <= 0; smr <= 0; smn <= 0; so <= 0; sow <= 0; son <= 0; sfw <= 0; sfr <= 0; sfn <= 0; sfres <= 0; hn <= 0; hl <= 0; ha0 <= 0; ha1 <= 0; hs0 <= 0; hs1 <= 0; hw <= 0; hr0 <= 0; hr1 <= 0; he <= 0; hp <= 0; hav0 <= 0; hav1 <= 0; hk <= 0; hmax <= 13'sd8;
        y_w <= 0; y_r <= 0; y_k <= 0; m_v <= 0; m_we <= 0; q1v <= 0; lv <= 0; nv <= 0; li <= 0; ll <= 0; lc <= 0; c_rdata <= 0; c_rdata0 <= 0;
    end else begin
        if (!ini[LS]) ini <= ini + 1'b1; else if (mem_pret) init_done <= 1'b1;
        c_ack <= 0; c_wreq <= 0; c_rvalid <= 0;
        // ---- facade : choix du client, mots des ecritures ----
        w1 <= 0;
        if (prend) begin c_ack[gp] <= 1'b1; p_v <= 1'b1; end else if (pick) p_v <= 1'b0;
        if (prend & (gp != 2'd1)) ns1 <= 3'd0; else if (pick & p_w & (p_c == 2'd1) & (ns1 != 3'd3)) ns1 <= ns1 + 3'd1;
        if (pick & p_w & (p_c == 2'd1) & (ns1 != 3'd3)) res1 <= 3'd5; else if (res) res1 <= res1 - 3'd1;
        if (pick) begin
            fp <= p_c; fa <= p_a; fn <= p_n; ffirst <= 1'b1; nlg <= nlg_p[8:3];
            if (p_f) begin fs <= F_FL; fc <= p_fc; fm <= p_fm; end
            else if (p_w) begin c_wreq[p_c] <= 1'b1; fa <= p_a + 21'd1; fn <= p_n - 9'd1; if (p_n != 9'd1) fs <= F_WR; w1 <= 1'b1; w1a <= p_a; w1p <= p_c; w1l <= (p_n == 9'd1); fd <= p_d2; w1d <= p_d2; w1b <= p_a2; fb <= p_a2 + 21'd1; end
            else fs <= F_RD;
        end
        if (w_go) begin c_wreq[fp] <= 1'b1; fa <= fa + 21'd1; fn <= fn - 9'd1; if (fn == 9'd1) fs <= F_ID; w1 <= 1'b1; w1a <= fa; w1p <= fp; w1l <= (fn == 9'd1); w1d <= fd; w1b <= fb; fb <= fb + 21'd1; end
        // ---- lignes ecrites : assemblage, puis petite file ----
        w2 <= w1; w2l <= w1l; w2a <= w1a; w2p <= w1p; w2d <= w1d; w2b <= w1b;
        w3 <= w2; w3l <= w2l; w3a <= w2a; w3d <= w2d; w3b <= w2b;
        if (w3 & w3d) begin va_m <= v_fin ? 16'd0 : vm_n; va_nz <= ~v_fin & (va_nz | w3_nz); end
        vqw <= vqw + {2'd0, vq_push}; vqr <= vqr + {2'd0, vq_pop}; vqn <= vqn + vq_push - vq_pop;
        if (w3) begin wa_m <= w_fin ? 16'd0 : wm_n; wa_nz <= ~w_fin & (wa_nz | w3_nz); end
        wqw <= wqw + {2'd0, wq_push}; wqr <= wqr + {2'd0, wq_pop}; wqn <= wqn + wq_push - wq_pop;
        // ---- lecture : une ligne par cycle ----
        if (op == O_RD) begin oa[ow] <= {xs, xw}; of_[ow] <= rf; ol[ow] <= rl; oc[ow] <= fp; end    // place libre (ov[ow] = 0) : ecrite sans attendre x_go
        if (x_go & op == O_RD) begin
            fa <= {fa[20:3] + 18'd1, 3'd0}; fn <= fn - {5'd0, rn_};
            ow <= ow + 1'b1;
        end
        if (x_go & op == O_FL) begin fa <= {fa[20:3] + 18'd1, 3'd0}; fn <= fn - {5'd0, rn_}; ffirst <= 1'b0; end
        if (x_go & derx) fs <= F_ID;
        if (x_go & xR) nlg <= nlg - 6'd1;
        rdo <= rdo + ((pick & ~p_w) ? {1'b0, p_n} : 10'd0) - {9'd0, lv};
        fr_d <= (op == O_FR); fr_l <= vh[LS:0];
        for (i = 0; i < NQ; i = i + 1) begin
            if (x_go && op == O_RD && ow == i) begin ov[i] <= 1'b1; ordy[i] <= r_ok; end
            else if (fr_d && ov[i] && oa[i] == fr_l) ordy[i] <= 1'b1;
            if (b_veut && or_ == i) ov[i] <= 1'b0;
        end
        if (b_veut) or_ <= or_ + 1'b1;
        on <= on + (x_go & op == O_RD) - b_veut;
        // ---- sortie des mots ----
        q1v <= b_veut; if (b_veut) begin q1f <= of_[or_]; q1l <= ol[or_]; q1c <= oc[or_]; end
        if (lv) begin c_rvalid[lc] <= 1'b1; c_rdata <= lr[32*li +: 32]; li <= li + 3'd1; end
        if (~lv | fin_l) begin
            if (nv) begin lv <= 1'b1; lr <= nr; li <= nf; ll <= nl; lc <= nc; nv <= q1v; end
            else if (q1v) begin lv <= 1'b1; lr <= qb; li <= q1f; ll <= q1l; lc <= q1c; end
            else lv <= 1'b0;
        end else if (q1v) nv <= 1'b1;
        if (q1v) begin nr <= qb; nf <= q1f; nl <= q1l; nc <= q1c; end                  // nv dit si cette reserve compte
        // ---- balayage ----
        if (s_pick) begin c_ack[0] <= 1'b1; ss <= 1'b1; sl <= sa0[20:3]; sn <= s_nl[5:0]; sm[smw] <= {sa0[2:0], sl0}; smw <= smw + 2'd1; end
        if (x_go & op == O_SC) begin sl <= sl + 18'd1; sn <= sn - 6'd1; if (sn == 6'd1) ss <= 1'b0; end
        if (r_v & vf_nz & vh[LS+1]) begin sf[sfw] <= r_d; sfw <= sfw + 5'd1; end
        if (~so & (smn != 0)) begin so <= 1'b1; {sow, son} <= sm[smr]; smr <= smr + 2'd1; end
        if (so & (sfn != 0)) begin
            c_rvalid[0] <= 1'b1; c_rdata0 <= sf[sfr][32*sow +: 32]; sow <= sow + 3'd1; son <= son - 9'd1;
            if (son == 9'd1 | sow == 3'd7) sfr <= sfr + 5'd1;
            if (son == 9'd1) so <= 1'b0;
        end
        smn <= smn + s_pick - (~so & (smn != 0));
        sfn <= sfn + (r_v & vf_nz & vh[LS+1]) - (so & (sfn != 0) & (son == 9'd1 | sow == 3'd7));
        sfres <= sfres + (x_go & op == O_SC) - (so & (sfn != 0) & (son == 9'd1 | sow == 3'd7));
        // ---- enchainement S, T, X ----
        // Nouveau descripteur (h_v) : les prechargements de l'ancien qui sont en S et en T sont jetes ici, a l'entree des bascules. Celui qui est en X se finit
        // (il ne fait que charger une ligne de trop). h_v n'entre donc plus dans la logique de X (chemin C).
        if (~gel | rate) begin
            op <= op_k ? O_NO : top; opv <= ~op_k; opx <= ~op_k & (|top[2:1]); opa <= ~op_k & ((top == O_RD) | (top == O_WR) | ((top == O_FL) & ~(&flm_n)));
            derx <= der_n & ((top == O_RD) | (top == O_FL)); xl <= txl; q2 <= tq2;
            {xR, xS, xW, xV, xH, xF} <= op_k ? 6'd0 : {tR, tS, tW, tV, tH, tF};
            {tR, tS, tW, tV, tH, tF} <= tue ? 6'd0 : {op_s == O_RD | op_s == O_FL, op_s == O_SC, op_s == O_WR & ~q2_s, op_s == O_WR & q2_s, op_s == O_HI & ~h_v, op_s == O_FR};
            tv <= (op_s != O_NO) & ~tue & ~(op_s == O_HI & h_v); top <= op_s; txl <= xl_s; ts0 <= xl_s[LS-1:0]; ts1 <= xl_s[LS-1:0]; tsl <= xl_s[LS-1:0]; tq2 <= q2_s;
        end else if (h_v) begin                                                      // X attend : les prechargements de l'ancien descripteur sont jetes sur place
            if (op == O_HI) begin op <= O_NO; opv <= 1'b0; opx <= 1'b0; xH <= 1'b0; end
            if (top == O_HI) begin tv <= 1'b0; tH <= 1'b0; end
        end
        // ---- indices ----
        if (op == O_HI & x_go) begin hl <= hl + 18'd1; hn <= hn - 8'd1; end
        hmax <= (hw <= 12'd80) ? 13'sd8 : (hw <= 12'd400) ? 13'sd3 : 13'sd2;
        if (HINTS != 0 && h_v) begin ha0 <= h_a0; ha1 <= h_a1; hs0 <= h_s0; hs1 <= h_s1; hw <= h_w; hr0 <= h_r; hr1 <= h_r; he <= h_e; hp <= ~h_e[0]; hn <= 0; hav0 <= 0; hav1 <= 0; hk <= 0; end
        else begin
            if (hnv) begin
                hl <= hax[21:4]; hn <= hnl[7:0]; hk <= hk + 2'd1;
                if (hp) begin ha1 <= ha1 + hs1; hr1 <= hr1 - 12'd1; end else begin ha0 <= ha0 + hs0; hr0 <= hr0 - 12'd1; end
                if (hk == 2'd3 & hcy) hp <= ~hp;
            end else if (hn == 0 & hcy) begin hp <= ~hp; hk <= 0; end
            hav0 <= hav0 + ((hnv & ~hp) ? 13'sd1 : 13'sd0) - (h_pas ? 13'sd1 : 13'sd0);
            hav1 <= hav1 + ((hnv &  hp) ? 13'sd1 : 13'sd0) - (h_pas ? 13'sd1 : 13'sd0);
        end
        // ---- X -> Y ----
        if (y_libre) begin
            m_v <= y_w | y_r; m_we <= y_w; m_a <= y_w ? y_wa : y_ra; m_d <= y_k ? y_d : qb; m_m <= ~y_m;
            if (y_w) y_w <= 1'b0; else y_r <= 1'b0;
        end
        if (y_libre & ~y_w & y_r) begin vf[vfw] <= y_t; vfw <= vfw + 6'd1; end
        if (x_go & op != O_FR) begin
            if (besB | byp) begin y_w <= 1'b1; y_wa <= byp ? xl : sc_wb ? xl : {ev[TW-1:0], xs}; y_m <= byp ? 16'hFFFF : sc_wb ? eD : ev[TW +: 16]; y_k <= byp; y_d <= {16{fc}}; end
            if (rempl | op == O_SC) begin y_r <= 1'b1; y_ra <= xl; y_t <= {op == O_SC, xs, xw}; end
        end
        if (r_r) vfr <= vfr + 6'd1;
        vfn <= vfn + (x_go & (rempl | op == O_SC)) - r_r;
    end
    always @(posedge clk) begin                                                      // donnees : pas de reset
        w3_d <= c_wdata[32*w2p +: 32]; w3_m <= c_wmask[2*w2p +: 2]; w3_d2 <= d2_d;
        if (w3) wa_d <= wd_n;
        if (w3 & w3d) va_d <= vd_n;
        // la place vqw (wqw) est toujours libre ici : la ligne y est ecrite a chaque mot, et ne compte qu'au moment du push
        if (w3 & w3d) begin vq_l[vqw] <= w3b[20:3]; vq_d[vqw] <= vd_n; vq_m[vqw] <= vm_n; end
        if (w3) begin wq_l[wqw] <= w3a[20:3]; wq_d[wqw] <= wd_n; wq_m[wqw] <= wm_n; end
    end
`ifdef IM1_SIM
    integer s_rl = 0, s_rh = 0, s_rp = 0, s_rm = 0, s_hi = 0, s_hr = 0, s_hk = 0, s_wl = 0, s_wh = 0, s_ev = 0, s_byp = 0, s_blq = 0, s_yb = 0, s_sc = 0, s_scw = 0;      // comptes
    always @(posedge clk) begin
        if (x_go) case (op)
            O_RD: begin s_rl = s_rl + 1; if (r_ok) s_rh = s_rh + 1; else if (hit & eP) s_rp = s_rp + 1; else s_rm = s_rm + 1; end
            O_HI: begin s_hi = s_hi + 1; if (rempl) s_hr = s_hr + 1; end
            O_WR, O_FL: begin s_wl = s_wl + 1; if (hit) s_wh = s_wh + 1; if (byp) s_byp = s_byp + 1; end
            O_SC: begin s_sc = s_sc + 1; if (sc_wb) s_scw = s_scw + 1; end
            default: ; endcase
        if (op == O_HI & vlk & ~x_go) s_hk = s_hk + 1;
        if (x_go & neuf & v_sale) s_ev = s_ev + 1;
        if (rst_n & b_re & ar_we & (b_a == ar_a)) $display("ERREUR memc : lecture et ecriture du meme mot de BSRAM (%0t)", $time);
        if (rst_n & ((w3 & wqn == 4'd8) | (w3 & w3d & vqn == 4'd8))) $display("ERREUR memc : file d'ecriture pleine (%0t)", $time);
        if (op != O_NO & op != O_HI & ~x_go) s_blq = s_blq + 1;
        if (~y_fin & (fs == F_RD | fs == F_FL | wqn != 0)) s_yb = s_yb + 1;
    end
    task bilan; $display("CACHE lignes lues %0d : la %0d, en route %0d, manquees %0d ; indices %0d dont lus %0d, perdus %0d ; lignes ecrites %0d dont la %0d, directes %0d ; evincees %0d ; balayage %0d dont recopiees %0d ; X bloque %0d, Y occupe %0d",
        s_rl, s_rh, s_rp, s_rm, s_hi, s_hr, s_hk, s_wl, s_wh, s_byp, s_ev, s_sc, s_scw, s_blq, s_yb); endtask
`endif
endmodule
