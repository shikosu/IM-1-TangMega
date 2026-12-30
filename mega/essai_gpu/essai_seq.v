// =============================================================================
//  essai_seq : petit maitre du bus, a la place du CPU, pour l'essai GPU + DDR3 (Tang Mega 138K). Domaine du bus (25,2 MHz).
//  Lit le programme fait par gen_image.py (une instruction de 36 bits {op, a, d}) et parle au GPU par le pont officiel im1r_gbridge.
//  Le programme tourne en boucle : dessiner, attendre, relire l'image par la fenetre 0xE000, comparer sa somme a celle du modele, afficher.
// =============================================================================
module essai_seq #(parameter PROG = "essai_prog.hex", parameter integer AW = 14) (
    input  wire        clk, rst_n,
    // ---- pont ----
    output reg         start_rd, start_wr,
    output reg  [15:0] addr, wdata,
    input  wire        stall,
    input  wire [15:0] rdata,
    input  wire        rfail,
    // ---- resultats ----
    output reg  [1:0]  autotest,          // 0 en cours, 1 juste, 2 faux
    output reg  [15:0] n_ok, n_faux,      // images justes, images fausses
    output reg  [7:0]  n_reg, n_tard,     // registres inattendus (GFX_CERR, GFX_LOST), lignes en retard
    output reg  [7:0]  n_lien,            // lectures du bus sans reponse
    output reg  [31:0] somme,
    output wire        bloque             // aucune instruction finie depuis 2,7 s
);
    localparam [3:0] W = 0, T = 1, Z = 2, E = 3, S = 4, C = 5, J = 6, V = 7, L = 8;
    localparam [2:0] LIT = 0, DEC = 1, ECR = 2, LEC = 3, RES = 4, SBK = 5, SLE = 6, SRE = 7;
    reg  [35:0]   rom [0:(1<<AW)-1];
    initial $readmemh(PROG, rom);
    reg  [AW-1:0] pc; reg [35:0] ins; reg [2:0] st; reg vivant;                 // vivant : le GPU a deja repondu (avant, une lecture sans reponse est normale)
    always @(posedge clk) ins <= rom[pc];
    wire [3:0]  op = ins[35:32]; wire [15:0] a = ins[31:16], d = ins[15:0];
    reg  [15:0] bk, nbk; reg [11:0] mot; reg [26:0] garde;
    assign bloque = garde[26];
    always @(posedge clk or negedge rst_n) if (!rst_n) begin
        pc <= 0; st <= LIT; vivant <= 1'b0; start_rd <= 1'b0; start_wr <= 1'b0; addr <= 16'd0; wdata <= 16'd0; autotest <= 2'd0; n_ok <= 16'd0; n_faux <= 16'd0; n_reg <= 8'd0; n_tard <= 8'd0;
        n_lien <= 8'd0; somme <= 32'd0; bk <= 16'd0; nbk <= 16'd0; mot <= 12'd0; garde <= 27'd0;
    end else begin
        start_rd <= 1'b0; start_wr <= 1'b0;
        if (!garde[26]) garde <= garde + 27'd1;
        case (st)
            LIT: st <= DEC;                                              // la ROM a un cycle de latence
            DEC: begin
                case (op)
                    W: begin addr <= a; wdata <= d; st <= ECR; end
                    S: begin somme <= 32'd0; bk <= a; nbk <= d; mot <= 12'd0; st <= SBK; end
                    C: begin if (somme == {a, d}) n_ok <= n_ok + 16'd1; else n_faux <= n_faux + 16'd1; pc <= pc + 1'b1; garde <= 27'd0; st <= LIT; end
                    J: begin pc <= a[AW-1:0]; garde <= 27'd0; st <= LIT; end
                    default: begin addr <= a; st <= LEC; end
                endcase
            end
            ECR: if (!stall && !start_wr) begin start_wr <= 1'b1; pc <= pc + 1'b1; garde <= 27'd0; st <= LIT; end
            LEC: if (!stall) begin start_rd <= 1'b1; st <= RES; end
            RES: if (!start_rd && !stall) begin                         // rdata est valable
                if (rfail) begin if (vivant && ~&n_lien) n_lien <= n_lien + 8'd1; st <= LEC; end
                else begin
                    st <= LIT; pc <= pc + 1'b1; garde <= 27'd0; vivant <= 1'b1;
                    case (op)
                        T: if ((rdata & d) != d)     begin pc <= pc; st <= LEC; garde <= garde + 27'd1; end
                        Z: if ((rdata & d) != 16'd0) begin pc <= pc; st <= LEC; garde <= garde + 27'd1; end
                        E: autotest <= ((rdata & d) != 16'd0) ? 2'd2 : 2'd1;
                        V: if (rdata != d && ~&n_reg) n_reg <= n_reg + 8'd1;
                        L: if ((rdata & d) != 16'd0 && ~&n_tard) n_tard <= n_tard + 8'd1;
                        default: ;
                    endcase
                end
            end
            // ---- somme de nbk banques de 4 096 mots : somme = rotation a gauche + mot (l'ordre compte) ----
            SBK: if (!stall && !start_wr) begin addr <= 16'hF0A8; wdata <= bk; start_wr <= 1'b1; st <= SLE; end
            SLE: if (!stall && !start_wr) begin addr <= {4'hE, mot}; start_rd <= 1'b1; st <= SRE; end
            SRE: if (!start_rd && !stall) begin
                if (rfail && ~&n_lien) n_lien <= n_lien + 8'd1;
                somme <= {somme[30:0], somme[31]} + {16'd0, rdata}; mot <= mot + 12'd1; garde <= 27'd0; st <= SLE;
                if (mot == 12'hFFF) begin bk <= bk + 16'd1; nbk <= nbk - 16'd1; if (nbk == 16'd1) begin pc <= pc + 1'b1; st <= LIT; end else st <= SBK; end
            end
            default: st <= LIT;
        endcase
    end
endmodule
