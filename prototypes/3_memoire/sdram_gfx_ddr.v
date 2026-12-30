// =============================================================================
//  IM-1 — CARTE GRAPHIQUE : contrôleur SDRAM en rafales, arbitre à 4 clients, auto-test (rapport 16 §9, étape 3)
// =============================================================================
//  La SDRAM intégrée au GW2AR-18 : 2 M mots de 32 bits = 4 banques × 2 048 lignes × 256 colonnes (fiche EM638325).
//  Tout tourne sur clk_core (74,25 MHz, repli 54 MHz) ; la puce reçoit ~clk_core (fait dans le sommet, décision D7
//  du rapport 08) : elle prend nos commandes au MILIEU de nos cycles.
//
//  Adresse d'un client = numéro de MOT DE 32 BITS sur 21 bits (= A16 >> 1, rapport 16 §7.1) :
//    colonne = addr[7:0], banque = addr[9:8], ligne = addr[20:10]  (même découpage que im1r_sdram)
//  Une ligne de la puce (« page ») = 256 mots de 32 bits ; les pages successives tournent sur les 4 banques.
//
//  CHOIX : mode « page entière » + BURST TERMINATE (registre de mode A2-A0 = 111), plutôt que des BL = 8 enchaînées.
//    - une rafale de n mots (1 à 256) = UNE commande READ ou WRITE, puis BURST TERMINATE n cycles plus tard, quels que
//      soient n et la colonne de départ ;
//    - en BL = 8, une rafale qui ne part pas d'une colonne multiple de 8 « tourne » dans son bloc de 8 : il faudrait
//      relancer un READ/WRITE à chaque frontière de bloc et masquer la fin de la dernière rafale d'écriture (DQM) ;
//    - le débit est le même (1 mot par cycle pendant la rafale) : le mode page est donc le plus simple.
//    Fiche EM638325 : longueurs 1, 2, 4, 8 et page entière, BURST STOP [À VÉRIFIER : fiche pas sur le disque].
//
//  Déroulement d'une rafale (cycles comptés depuis l'ACTIVE ; n = nombre de mots ; valeurs à 74,25 MHz) :
//    0              ACTIVE (banque, ligne)
//    T_RCD (2)      READ ou WRITE (colonne, A10 = 0 : pas d'auto-précharge) ; mot k au cycle T_RCD + k
//    T_RCD + n      BURST TERMINATE (lecture : le dernier mot sort quand même, latence CL − 1 ; écriture : la donnée
//                   de ce front est ignorée)
//    b_pre          PRECHARGE de la banque = max(T_RCD + n + 1, T_RAS) : tWR = 2 cycles après le dernier mot écrit
//    b_fin + 1      ACTIVE suivant au plus tôt = max(b_pre + T_RP, T_RC, tRRD) (rapport 16 §9)
//  Une seule banque est ouverte à la fois (chaque rafale referme sa ligne) : simple, et le coût (≈ 6 cycles par
//  rafale) est petit devant une rafale de 256 mots.
//  Le RAFRAÎCHISSEMENT (AUTO REFRESH) passe entre deux rafales, dès qu'il est dû (toutes les 14 µs en moyenne :
//  compteur « en retard » comme im1r_sdram ; retard maximal = une rafale de 256 mots ≈ 3,5 µs).
//  Initialisation de la puce comme im1r_sdram : 250 µs, PRECHARGE ALL, 8 × AUTO REFRESH, MODE REGISTER SET (CL = 2).
//
//  Capture des lectures (GFX_SDCAL, rapport 16 §9) : cal[2] = front de clk_core (0 montant, 1 descendant),
//  cal[1:0] = rd_extra. Le mot k d'un READ émis au front montant P0 est échantillonné :
//    front montant    : à P0 + (2 + rd_extra + k)·T
//    front descendant : à P0 + (2,5 + rd_extra + k)·T
//  La puce (horloge ~clk) prend le READ T/2 après P0 ; avec CL = 2 le mot k est valable de tAC (6 ns) après le front
//  suivant la commande jusqu'à tOH (2 ns) après le front d'après, soit de P0 + 1,5·T + tAC à P0 + 2,5·T + tOH (+ retards des
//  fils) : à 74,25 MHz de 26,2 à 35,7 ns, à 54 MHz de 33,8 à 48,3 ns (fiche EM638325, figure 2 p.21 : READ en T4, donnée
//  prise en T6). « Descendant, +0 » (P0 + 2,5·T : 33,7 et 46,3 ns) tombe dedans aux deux fréquences : c'est la valeur de départ
//  SDCAL_INIT (rapport 16 §9) ; « montant, +0 » (26,9 ns) est trop juste à 74,25 MHz. [À VÉRIFIER] sur la carte : les retards de
//  la commande et de la donnée décalent la fenêtre, l'auto-test dit quels réglages passent.
//  ATTENTION : sdram/sdram_model.v fait sortir la donnée UN cycle plus tard (E0 + CL au lieu de E0 + CL − 1) ; avec lui seuls
//  « montant, +1 » et « descendant, +1 » passent. Le modèle à rafales de gfx/verif/ suit la fiche.
//  Les deux échantillons sont recopiés sur le front montant pour arriver au même cycle ; une « étiquette » par mot lu
//  {client, réglage} avance dans un registre à décalage et sort au bon cran. Le réglage est pris au début de
//  chaque rafale : le changer pendant une lecture ne perd ni ne double aucun mot.
//
//  ---------------------------------------------------------------------------------------------------------------
//  INTERFACE DES CLIENTS (4 clients ; n°0 = le plus prioritaire ; tout en clk_core)
//    c_req[i]    niveau : demande en attente ; tenue (avec c_we, c_addr, c_len) jusqu'à c_ack[i]
//    c_we[i]     1 = écriture, 0 = lecture
//    c_addr[i]   21 bits : premier mot de 32 bits
//    c_len[i]    9 bits : nombre de mots, 1 à 256, DANS la page (colonne + n ≤ 256 ; sinon la rafale reprend à la
//                colonne 0 de la même page, comme la puce) ; 0 est interdit
//    c_ack[i]    impulsion d'un cycle : demande prise. Au front où le client voit c_ack = 1, il baisse c_req ou
//                présente sa demande suivante (elle attend la fin de la rafale en cours)
//    Écriture : c_wreq[i] = impulsion par mot (n impulsions, une par cycle) ; le client présente ce mot sur
//               c_wdata[i] / c_wmask[i] au cycle SUIVANT l'impulsion (exactement 1 cycle après : lecture d'une BSRAM).
//               c_wmask = masque par moitié de 32 bits, 1 = moitié NON écrite : [0] bits 15-0, [1] bits 31-16
//               (DQM = {m1, m1, m0, m0}). La première impulsion vient au plus tôt au cycle de c_ack.
//    Lecture  : c_rvalid[i] = impulsion par mot, c_rdata valable pendant ce cycle (n impulsions consécutives, dans
//               l'ordre des adresses). Le client doit les prendre au vol (pas de frein).
//  Arbitre, au repos du contrôleur : rafraîchissement dû > client 0 (balayage) > 1 (fenêtre du CPU) > 2 (moteur)
//  > 3 (auto-test). Exception (ÉCART au §9, pour borner la latence de la fenêtre) : si la fenêtre attendait déjà quand
//  une rafale du balayage a été accordée, elle passe AVANT la rafale suivante du balayage (une seule fois) ; le
//  balayage perd au plus un accès d'un mot (≈ 6 cycles) par rafale.
//  Durée d'une rafale de n mots, de l'ACTIVE au prochain ACTIVE possible : n + 5 cycles (74,25 et 54 MHz).
//  Rafraîchissement : T_RC cycles (6 ; 4).
//  Latence de la fenêtre (client 1), mesurée en simulation (cycles de clk_core, de la prise de l'accès par le cœur à sa
//  fin) : accès isolé 2 (écriture) à 9 (lecture) ; pendant l'auto-test (rafales de 256 mots) jusqu'à 268 ;
//  borne théorique avec le balayage et le moteur actifs : 2 rafales de 256 mots + un rafraîchissement + l'accès ≈ 550.
//  ÉTAPE 4, balayage actif (client 0 = lecteur de lignes de l'image, 720p ×1 plein écran = le pire cas, 3 à 4 rafales de
//  ≤ 256 mots par ligne de 1 650 cycles) et un CPU qui martèle la fenêtre (rafales de 1 à 28 écritures, puis une lecture) :
//  un accès de la fenêtre dure au plus 535 cycles de clk_core (mesuré, bornes ci-dessus : 2 rafales du balayage + l'accès) ;
//  la lecture finale, derrière jusqu'à 16 écritures en attente dans la FIFO asynchrone, répond au plus 326 cycles de bus
//  après la chute de REQ à 74,25 MHz et 573 à 54 MHz (délai de l'esclave : 768). Borne théorique de la lecture derrière
//  16 écritures : 4 rafales du balayage (261 cycles chacune) + 17 accès de 9 cycles ≈ 1 200 cycles de clk_core, soit 410
//  cycles de bus à 74,25 MHz et 565 à 54 MHz ; plus une rafale d'un autre client en cours.
//  ÉTAPE 5 : le moteur 2D (moteur_gfx.v) découpe ses accès en rafales d'au plus MOT_BURST = 64 mots (69 cycles de clk_core,
//  et non 261), exprès pour ne pas allonger cette borne : ≈ 565 + 69 / 2,14 ≈ 600 cycles de bus à 54 MHz (650 visés, 768 de
//  délai de l'esclave). Mesuré avec le moteur qui charge la SDRAM (CLEAR, BLIT, LINE en boucle), le balayage 720p ×1 et le
//  CPU qui martèle la fenêtre : 137 cycles de bus au pire à 74,25 MHz, 145 à 54 MHz (177 avec des rafales de 128 mots).
//  Avant la fin de l'initialisation (≈ 250 µs après le reset local) la fenêtre attend : le CPU doit lire GFX_STAT[4] ou
//  [8] avant d'y toucher (sinon la liaison dépasse son délai : GFX_ERR, lecture 0x0000).
//  L'auto-test écrit dans les mots 0 … WORDS − 1 : une écriture de la fenêtre dans cette zone pendant la passe fausse le
//  résultat (fausse erreur) ; attendre GFX_STAT[8].
//  ---------------------------------------------------------------------------------------------------------------
//
//  Contenu :
//    im1gfx_sdram   contrôleur + arbitre
//    im1gfx_sdtest  auto-test (client n°3)
// =============================================================================
`timescale 1ns/1ps

/* im1gfx_sdram retire : voir modele_ip.v */


// =============================================================================
// Auto-test de la SDRAM (client n°3 ; rapport 16 §9, GFX_STAT[4,8,9], LED 3)
// =============================================================================
//  Au reset LOCAL (dès que la puce est initialisée) et à chaque impulsion « go » (écriture de GFX_SDCAL avec
//  [15] = 1) : écrit un motif qui dépend de l'adresse dans les mots 0 … WORDS − 1 (rafales de 256 mots, une page à la
//  fois), puis les relit et compare. Le motif est inversé à chaque passe : une passe ne peut pas réussir grâce aux
//  données laissées par la précédente.
//    motif(a) = {a[20:5] ^ 0x5A3C, a[15:0] ^ 0xC3A5}, inversé une passe sur deux
//  (les 21 bits d'adresse y sont : deux mots ne peuvent pas se confondre ; deux mots voisins diffèrent : un décalage
//  de la capture d'un cran se voit).
//  Une seule rafale à la fois (la suivante est demandée quand tous les mots de la précédente sont passés) : un « go »
//  pendant la passe la relance proprement, entre deux rafales.
//  fini = 1 et erreur = 0 : SDRAM prête (GFX_STAT[4]) ; fini (GFX_STAT[8]) ; erreur (GFX_STAT[9], collant jusqu'à la
//  passe suivante). Durée sur la carte (WORDS = 2 097 152) : ≈ 4,3 M cycles ≈ 58 ms à 74,25 MHz.
module im1gfx_sdtest #(
    parameter integer WORDS = 2_097_152   // mots de 32 bits testés (1 à 2 097 152)
) (
    input  wire        clk,
    input  wire        rst_n,             // reset LOCAL
    input  wire        sd_pret,           // init_done du contrôleur
    input  wire        go,                // impulsion : relancer
    // ---- client du contrôleur ----
    output reg         req,
    output reg         we,
    output reg  [20:0] addr,
    output reg  [8:0]  len,
    input  wire        ack,
    input  wire        wreq,
    output reg  [31:0] wdata,
    input  wire        rvalid,
    input  wire [31:0] rdata,
    // ---- résultat ----
    output reg         fini,
    output reg         erreur
);
    localparam [21:0] NW = WORDS;
    localparam [1:0]  T_ATT = 2'd0, T_ECR = 2'd1, T_LEC = 2'd2, T_FIN = 2'd3;

    reg  [1:0]  st;
    reg  [21:0] a_req;                    // prochain mot à demander
    reg  [21:0] wa, ra;                   // prochain mot écrit / relu
    reg  [8:0]  reste;                    // mots de la rafale en cours pas encore passés
    reg         inv, relance;
    reg         cmp_v;
    reg  [31:0] cmp_d, cmp_e;

    function [31:0] motif;
        input [20:0] a;
        input        i;
        motif = {a[20:5] ^ 16'h5A3C, a[15:0] ^ 16'hC3A5} ^ {32{i}};
    endfunction

    wire [21:0] r_tot   = NW - a_req;
    wire [8:0]  n_raf   = (r_tot >= 22'd256) ? 9'd256 : r_tot[8:0];
    wire        libre   = ~req & (reste == 9'd0) & ~cmp_v;   // aucune rafale en cours, dernière comparaison faite

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= T_ATT; req <= 1'b0; we <= 1'b0; addr <= 21'd0; len <= 9'd1; wdata <= 32'd0;
            fini <= 1'b0; erreur <= 1'b0; a_req <= 22'd0; wa <= 22'd0; ra <= 22'd0; reste <= 9'd0;
            inv <= 1'b0; relance <= 1'b0; cmp_v <= 1'b0; cmp_d <= 32'd0; cmp_e <= 32'd0;
        end else begin
            if (go) relance <= 1'b1;
            if (ack) req <= 1'b0;
            // écriture : le mot demandé est présenté au cycle suivant
            if (wreq) begin wdata <= motif(wa[20:0], inv); wa <= wa + 22'd1; reste <= reste - 9'd1; end
            // lecture : comparaison au cycle suivant
            cmp_v <= rvalid;
            if (rvalid) begin cmp_d <= rdata; cmp_e <= motif(ra[20:0], inv); ra <= ra + 22'd1; reste <= reste - 9'd1; end
            // écrit « si égal : rien, sinon : erreur » : en simulation, un mot inconnu (X, capture hors de la fenêtre
            // de la puce) tombe dans le « sinon » et compte comme une erreur (même logique une fois synthétisé)
            if (cmp_v) begin
                if (cmp_d == cmp_e) ;
                else erreur <= 1'b1;
            end

            if (libre && (relance || (st == T_ATT && sd_pret))) begin
                if (sd_pret) begin                                  // (re)départ
                    st <= T_ECR; a_req <= 22'd0; wa <= 22'd0; ra <= 22'd0;
                    fini <= 1'b0; erreur <= 1'b0; relance <= 1'b0;
                    if (st != T_ATT) inv <= ~inv;
                end
            end else if (libre) begin
                case (st)
                    T_ECR, T_LEC:
                        if (a_req != NW) begin
                            req <= 1'b1; we <= (st == T_ECR); addr <= a_req[20:0]; len <= n_raf;
                            reste <= n_raf; a_req <= a_req + {13'd0, n_raf};
                        end else if (st == T_ECR) begin
                            st <= T_LEC; a_req <= 22'd0;
                        end else begin
                            st <= T_FIN; fini <= 1'b1;
                        end
                    default: ;
                endcase
            end
        end
    end
endmodule
