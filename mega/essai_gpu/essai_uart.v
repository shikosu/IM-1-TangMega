// =============================================================================
//  essai_uart : une ligne d'etat par seconde sur l'UART (115 200 bauds, 8N1). txt : modele de la ligne ; un octet 0x80 + n y est remplace par le quartet n de val.
// =============================================================================
module essai_uart #(parameter integer CPB = 219, parameter integer PERIODE = 25_200_000, parameter integer N = 100, parameter [8*N-1:0] TXT = 0) (
    input  wire         clk, rst_n,
    input  wire [127:0] val,
    output reg          tx
);
    reg [127:0] v; reg [24:0] t; reg [7:0] i; reg [3:0] nb; reg [8:0] sr; reg [9:0] div; reg actif;
    wire [7:0] c = TXT[8*(N-1-i) +: 8]; wire [3:0] q = v[4*c[4:0] +: 4];
    wire [7:0] car = ~c[7] ? c : (q < 4'd10) ? 8'h30 + {4'd0, q} : 8'h37 + {4'd0, q};
    always @(posedge clk or negedge rst_n) if (!rst_n) begin tx <= 1'b1; v <= 128'd0; t <= 25'd0; i <= 8'd0; nb <= 4'd0; sr <= 9'h1FF; div <= 10'd0; actif <= 1'b0; end
    else begin
        t <= (t == PERIODE - 1) ? 25'd0 : t + 25'd1;
        if (!actif) begin if (t == 25'd0) begin v <= val; i <= 8'd0; nb <= 4'd0; div <= 10'd0; actif <= 1'b1; end end
        else if (div != 10'd0) div <= div - 10'd1;
        else begin
            div <= CPB - 1;
            if (nb == 4'd0) begin if (i == N) begin actif <= 1'b0; tx <= 1'b1; end else begin tx <= 1'b0; sr <= {1'b1, car}; nb <= 4'd9; end end
            else begin tx <= sr[0]; sr <= {1'b1, sr[8:1]}; nb <= nb - 4'd1; if (nb == 4'd1) i <= i + 8'd1; end
        end
    end
endmodule
