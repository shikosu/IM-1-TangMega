// =============================================================================
//  im1m_pont_cpu (portage Tang Mega 138K) : remplace im1r_sdram devant la DDR3. Memes signaux cote coeur (coeurs/im1_ref.v l.2107-2196), memes regles.
//  Un paquet DDR3 = 32 octets = 2 lignes de 8 mots du CPU. Un acces isole attend plus longtemps que dans l'ancienne SDRAM : d'ou deux aides, toutes deux
//  invisibles pour le logiciel.
//    - CACHE de 2^LI paquets (2 048 : 64 Ko, 32 BSRAM), une voie, ecriture directe : une ecriture part toujours vers la DDR3 et met a jour la copie si elle
//      est la. La DDR3 est donc toujours a jour ; personne d'autre n'ecrit cette moitie de la memoire, donc la copie est toujours juste.
//    - AVANCE : apres une lecture de ligne, le paquet suivant est demande sans attendre (code et copies vont presque toujours en avant).
//  Durees, req au cycle 0 (« busy retombe au cycle ») : ligne dans le cache 5 (SDRAM d'origine : 9), lecture simple 2, ecriture 2 (4 dans l'original).
//  Ecriture et lecture d'une BSRAM ne se font jamais au meme cycle : req lit ; VERIF, ou un cycle sans req, ecrit.
//  Resets. mrst_n : la memoire (mise en marche). rst_n : le CPU (bouton), pris SUR L'HORLOGE : seule la demande en cours est oubliee. Les lectures deja
//  parties reviennent et sont rangees (elles restent justes) : rien ne se perd ni ne se decale entre le pont, l'arbitre et l'IP.
// =============================================================================
`timescale 1ns/1ps
module im1m_pont_cpu #(parameter integer LI = 11, parameter integer AVANCE = 1) (
    input  wire         clk, mrst_n, rst_n,
    input  wire         calib,                     // DDR3 prete (deja synchronise sur clk)
    // ---- cote coeur : ports de im1r_sdram ----
    input  wire         req, req_we,
    input  wire [21:0]  req_addr,
    input  wire [15:0]  req_wdata,
    output reg          busy,
    output reg  [15:0]  rdata,
    output reg          init_done,
    input  wire         req_ln,
    output reg          ln_we,
    output reg  [1:0]   ln_n,
    output reg  [31:0]  ln_data,
    output reg          ln_fin,
    // ---- cote arbitre ----
    input  wire         uclk, urst_n,
    output wire         q_v, q_we,
    output wire [17:0]  q_a,
    output wire [255:0] q_d,
    output wire [31:0]  q_m,                       // 1 = octet non ecrit
    input  wire         q_re,
    input  wire         p_rv,
    input  wire [255:0] p_rd
);
    localparam integer LE = 18 - LI;               // bits d'etiquette
    localparam [2:0] LIBRE = 3'd0, VERIF = 3'd1, ATTENTE = 3'd2, SERT = 3'd3, RELIT = 3'd4;
    reg  [2:0]   st;
    reg  [21:0]  a; reg [15:0] d; reg ln, ec; reg [1:0] k; reg src;                  // src : le paquet servi vient du cache (0) ou du tampon p (1)
    wire [17:0]  p = a[21:4];
    // ---- cache : 16 colonnes d'un mot (ecriture mot par mot sans validation d'octet), etiquettes en double (la 2e copie sert a l'avance) ----
    reg  [LE:0]  t1 [0:(1<<LI)-1], t2 [0:(1<<LI)-1]; reg [LE:0] e1, e2;               // {valide, etiquette}
    wire         lit = (st == LIBRE & req) | (st == RELIT);
    wire [17:0]  la  = (st == LIBRE) ? req_addr[21:4] : p;
    wire         ran;                                                                 // rangement d'un paquet arrive
    wire         ecr = (st == VERIF) & ec & part;                                     // ecriture du CPU, faite en un seul cycle partout
    wire         h1  = e1[LE] & (e1[LE-1:0] == p[17:LI]);
    reg  [LI:0]  ini;                                                                 // effacement des etiquettes apres la mise en marche
    wire         te = ran | ~ini[LI];                                                 // ecriture des etiquettes
    // ---- tampon p : le dernier paquet arrive ----
    reg  [255:0] pd; reg [17:0] pa; reg pi, pval;                                     // pi : a ranger dans le cache ; pval : pd est le paquet pa, a jour
    // ---- lectures en vol, dans l'ordre : adresse, et vj = perime (le CPU a ecrit dedans depuis) ----
    reg  [17:0]  va [0:3]; reg [3:0] vj; reg [1:0] vw, vr; reg [2:0] vn;
    reg          av;                                                                  // une avance est en vol (une seule a la fois)
    reg          vk [0:3];                                                            // 1 : avance
    wire [3:0]   qn; wire place = ~qn[3] & ~(&qn[2:1]);                               // au plus 6 commandes, plus celle qui part ce cycle
    wire         part = place & init_done;
    wire         rvide; wire [255:0] rq;
    wire         arr  = ~rvide & ~pi & (st != SERT) & (st != VERIF);                  // un paquet arrive dans le tampon p (jamais pendant qu'on le lit)
    assign       ran  = pi & ((st == LIBRE & ~req) | st == ATTENTE);
    // ---- avance ----
    reg          dem, dl; reg [17:0] da;                                              // dem : a faire ; dl : etiquette lue au cycle precedent
    wire         h2   = e2[LE] & (e2[LE-1:0] == da[17:LI]);
    reg          qpush, qwe; reg [17:0] qa; reg [15:0] qd; reg [3:0] qp;
    wire         pm    = pval & (pa == p);                                            // le paquet voulu est dans le tampon p
    wire         dep_d = (st == VERIF) & ~ec & ~h1 & ~pm & ~vp & part & ~vn[2];  // depart d'une lecture demandee
    wire         dep_a = dl & dem & ~h2 & ~av & part & (st == LIBRE | st == ATTENTE) & ~(st == LIBRE & req) & (vn < 3'd3);
    wire         sert1 = (st == VERIF & ~ec & (h1 | pm)) | (st == ATTENTE & pm);
    // le paquet voulu est-il deja en vol (et bon) ?
    wire [3:0]   vm; genvar g;
    generate for (g = 0; g < 4; g = g + 1) begin : vol
        wire [1:0] rg = g[1:0] - vr;                                                  // rang dans la file
        assign vm[g] = ({1'b0, rg} < vn) & ~vj[g] & (va[g] == p);
    end endgenerate
    wire         vp = |vm;
    // ---- service ----
    wire [255:0] cq; wire [255:0] w = src ? pd : cq;
    wire [255:0] wv = h1 ? cq : pd;                                                   // en VERIF : la donnee est deja la
    wire [1:0]   g0 = a[2:1], gk = a[2:1] + k;
    integer i;
    always @(posedge clk or negedge mrst_n) if (!mrst_n) begin
        st <= LIBRE; busy <= 1'b0; rdata <= 16'd0; ln_we <= 1'b0; ln_n <= 2'd0; ln_data <= 32'd0; ln_fin <= 1'b0; init_done <= 1'b0; ini <= 0; a <= 22'd0; d <= 16'd0; ln <= 1'b0; ec <= 1'b0;
        k <= 2'd0; src <= 1'b0; pi <= 1'b0; pval <= 1'b0; pa <= 18'd0; vj <= 4'd0; vw <= 2'd0; vr <= 2'd0; vn <= 3'd0; av <= 1'b0; dem <= 1'b0; dl <= 1'b0; da <= 18'd0; qpush <= 1'b0; qwe <= 1'b0; qa <= 18'd0;
    end else begin
        ln_we <= 1'b0; ln_fin <= 1'b0; qpush <= 1'b0; dl <= dem & ~te & (st != VERIF);
        if (!ini[LI]) ini <= ini + 1'b1; init_done <= ini[LI] & calib;
        // ---- arrivee ----
        if (arr) begin
            pa <= va[vr]; pval <= ~vj[vr]; pi <= ~vj[vr]; vr <= vr + 2'd1; if (vk[vr]) av <= 1'b0;
        end
        if (ran) pi <= 1'b0;
        // ---- demande du CPU ----
        case (st)
            LIBRE:   if (req) begin busy <= 1'b1; a <= req_addr; d <= req_wdata; ln <= req_ln; ec <= req_we; k <= 2'd0; st <= init_done ? VERIF : RELIT; end
            RELIT:   if (init_done) st <= VERIF;                                      // demande faite avant la fin de l'initialisation : etiquette relue a chaque cycle
            VERIF:   if (ec) begin if (part) begin
                         qpush <= 1'b1; qwe <= 1'b1; qa <= p; busy <= 1'b0; st <= LIBRE;
                         for (i = 0; i < 4; i = i + 1) if (vm[i]) vj[i] <= 1'b1;      // lu avant cette ecriture : perime
                         if (pm) begin pval <= 1'b0; pi <= 1'b0; end
                     end end
                     else begin
                         dem <= (AVANCE != 0) & ln & (p != 18'h3FFFF); da <= p + 18'd1;
                         if (~sert1 & (vp | dep_d)) st <= ATTENTE;
                     end
            ATTENTE: ;
            default: begin                                                            // SERT : les trois autres morceaux
                         ln_we <= 1'b1; ln_n <= gk; ln_data <= w[{a[3], gk}*32 +: 32]; k <= k + 2'd1;
                         if (k == 2'd3) begin ln_fin <= 1'b1; busy <= 1'b0; st <= LIBRE; end
                     end
        endcase
        if (sert1) begin                                                              // premier morceau, tout de suite
            src <= ~h1;
            if (ln) begin ln_we <= 1'b1; ln_n <= g0; ln_data <= wv[{a[3], g0}*32 +: 32]; k <= 2'd1; st <= SERT; end
            else begin rdata <= wv[a[3:0]*16 +: 16]; busy <= 1'b0; st <= LIBRE; end
        end
        // ---- departs de lecture ----
        if (dep_d | dep_a) begin
            qpush <= 1'b1; qwe <= 1'b0; qa <= dep_d ? p : da; va[vw] <= dep_d ? p : da; vk[vw] <= dep_a; vj[vw] <= 1'b0; vw <= vw + 2'd1;
        end
        if (dep_a) begin av <= 1'b1; dem <= 1'b0; end
        else if (dl & dem & h2 & ~(st == VERIF)) dem <= 1'b0;                         // deja la
        vn <= vn + {2'd0, dep_d | dep_a} - {2'd0, arr};
        // ---- reset du CPU : la demande en cours est oubliee, ce qui est en vol arrivera et sera range (une ecriture deja faite part) ----
        if (!rst_n) begin st <= LIBRE; busy <= 1'b0; ln_we <= 1'b0; ln_fin <= 1'b0; dem <= 1'b0; end
    end
    always @(posedge clk) begin
        if (arr) pd <= rq;
        qd <= d; qp <= a[3:0];
    end
    // ---- etiquettes ----
    wire [LI-1:0] ta = ini[LI] ? pa[LI-1:0] : ini[LI-1:0];
    wire [LE:0]   td = {ini[LI], pa[17:LI]};
    always @(posedge clk) if (te) t1[ta] <= td; else if (lit) e1 <= t1[la[LI-1:0]];
    always @(posedge clk) if (te) t2[ta] <= td; else if (dem) e2 <= t2[da[LI-1:0]];
    // ---- donnees ----
    generate for (g = 0; g < 16; g = g + 1) begin : col
        reg [15:0] m [0:(1<<LI)-1]; reg [15:0] q;
        wire       we = ran | (ecr & h1 & (a[3:0] == g));
        always @(posedge clk) if (we) m[ran ? pa[LI-1:0] : p[LI-1:0]] <= ran ? pd[16*g +: 16] : d; else if (lit) q <= m[la[LI-1:0]];
        assign cq[16*g +: 16] = q;
    end endgenerate
    // ---- files entre horloges : la donnee d'une ecriture est repetee, le masque choisit ----
    wire vide; wire [15:0] fd; wire [3:0] fp;
    assign q_v = ~vide; assign q_d = {16{fd}}; assign q_m = ~(32'd3 << {fp, 1'b0});
    im1m_afifo #(.W(39), .L(3))  f_aller  (.wclk(clk), .wrst_n(mrst_n), .we(qpush), .d({qwe, qa, qd, qp}), .niv(qn), .rclk(uclk), .rrst_n(urst_n), .re(q_re), .q({q_we, q_a, fd, fp}), .vide(vide));
    im1m_afifo #(.W(256), .L(2)) f_retour (.wclk(uclk), .wrst_n(urst_n), .we(p_rv), .d(p_rd), .niv(), .rclk(clk), .rrst_n(mrst_n), .re(arr), .q(rq), .vide(rvide));
`ifdef IM1_SIM
    always @(posedge clk) if (mrst_n) begin
        if (rst_n & req & (busy | st != LIBRE)) $display("ERREUR pont_cpu : demande pendant busy (%0t)", $time);
        if (ran & ecr) $display("ERREUR pont_cpu : deux ecritures du cache (%0t)", $time);
        if (qpush & qn == 4'd8) $display("ERREUR pont_cpu : file aller pleine (%0t)", $time);
        if (arr & vn == 3'd0) $display("ERREUR pont_cpu : paquet inattendu (%0t)", $time);
    end
`endif
endmodule
