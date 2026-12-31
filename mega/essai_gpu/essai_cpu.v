// =============================================================================
//  essai_cpu : charge et controle de la moitie CPU de la DDR3, pendant que le GPU travaille. Horloge utilisateur de l'IP (100 MHz), entree 0 de im1m_arb.
//  Par passes : ecrit N paquets de 32 octets a des adresses dispersees, puis les relit et compare. Une demande est presque toujours en attente : c'est le pire cas
//  pour l'ecran. Adresses : a, a + PAS, a + 2 PAS... modulo 2^18 (PAS impair : toutes differentes). Donnees : fonction de l'adresse et de la passe.
// =============================================================================
module essai_cpu #(parameter integer LN = 10, parameter [17:0] PAS = 18'h2F35B) (
    input  wire         clk, rst_n,
    output reg          p_v, p_we,
    output reg  [17:0]  p_a,
    output wire [255:0] p_d,
    input  wire         p_re,
    input  wire         p_rv,
    input  wire [255:0] p_rd,
    output reg  [31:0]  n_lu,             // paquets relus
    output reg  [15:0]  n_faux
);
    // ou exclusif seulement (une LUT par bit) : la version avec additions ne tenait pas 100 MHz (92 MHz, 30/12/2026). Chaque mot de 32 bits a sa constante.
    function [255:0] motif(input [17:0] a, input [15:0] p);
        integer k; begin for (k = 0; k < 8; k = k + 1) motif[32*k +: 32] = {p[13:0], a} ^ {a[7:0], p, a[15:8]} ^ (32'h9E3779B9 << k); end
    endfunction
    localparam [1:0] ECR = 0, PREP = 1, LEC = 2, FIN = 3;
    reg  [1:0]   st; reg [LN:0] i, j; reg [15:0] passe; reg [17:0] depart, a, r;     // i : demandes faites ; j : reponses vues ; r : adresse de la prochaine reponse
    reg          v1, v2, v3; reg [255:0] d1, d2, m2; reg [7:0] ne;
    integer k;
    wire         libre = ~p_v | p_re;                                                // la demande presentee est prise, ou il n'y en a pas
    assign       p_d = motif(p_a, passe);
    always @(posedge clk or negedge rst_n) if (!rst_n) begin
        st <= ECR; p_v <= 1'b0; p_we <= 1'b1; i <= 0; j <= 0; passe <= 16'd1; depart <= 18'd0; a <= 18'd0; r <= 18'd0; n_lu <= 32'd0; n_faux <= 16'd0; v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0;
    end else begin
        case (st)
            ECR, LEC: if (libre) begin
                p_v <= ~i[LN];
                if (~i[LN]) begin i <= i + 1'b1; a <= a + PAS; end else st <= p_we ? PREP : FIN;
            end
            PREP: begin p_we <= 1'b0; i <= 0; a <= depart; st <= LEC; end             // tout est ecrit : relire
            FIN: if (j[LN] & ~v1 & ~v2 & ~v3) begin p_we <= 1'b1; i <= 0; passe <= passe + 16'd1; depart <= depart + 18'd77; a <= depart + 18'd77; st <= ECR; end
        endcase
        v1 <= p_rv; v2 <= v1; v3 <= v2;
        if (st == PREP) begin r <= depart; j <= 0; end else if (v1) begin r <= r + PAS; j <= j + 1'b1; end
        if (v3) begin n_lu <= n_lu + 32'd1; if (|ne && ~&n_faux) n_faux <= n_faux + 16'd1; end
    end
    always @(posedge clk) begin
        if (libre) p_a <= a;
        d1 <= p_rd; d2 <= d1; m2 <= motif(r, passe);
        for (k = 0; k < 8; k = k + 1) ne[k] <= (d2[32*k +: 32] != m2[32*k +: 32]);
    end
endmodule
