// Puce SDRAM legere (simulation seulement) : meme comportement utile que em638325_rafale (page entiere, CL = 2), sans les controles de delais.
// Le controleur im1gfx_sdram est en boucle ouverte : les cycles ne dependent pas de la puce.
`timescale 1ns/1ps
module puce_legere (input clk, input cs_n, ras_n, cas_n, we_n, input [10:0] a, input [1:0] ba, input [3:0] dqm, input [31:0] d, output reg [31:0] q);
    reg [31:0] mem [0:2097151];                       // indice = adresse de mot du client (ligne, banque, colonne)
    reg [10:0] row [0:3]; reg rd = 0, wr = 0; reg [7:0] col; reg [1:0] b;
    wire [2:0] c = {ras_n, cas_n, we_n};
    wire [20:0] wa = (c == 3'b100 && !cs_n) ? {row[ba], ba, a[7:0]} : {row[b], b, col};
    wire stop = ~cs_n & (c == 3'b110 | c == 3'b010);
    always @(negedge clk) begin
        if (rd) begin q <= mem[{row[b], b, col}]; col <= col + 8'd1; end else q <= 32'hx;
        if (((c == 3'b100) && !cs_n) || (wr && !stop)) begin
            if (!dqm[0]) mem[wa][15:0]  <= d[15:0];
            if (!dqm[2]) mem[wa][31:16] <= d[31:16];
        end
        if (wr) col <= col + 8'd1;
        if (stop) begin rd <= 0; wr <= 0; end
        if (!cs_n) case (c)
            3'b011: row[ba] <= a;
            3'b101: begin rd <= 1; wr <= 0; b <= ba; col <= a[7:0]; end
            3'b100: begin wr <= 1; rd <= 0; b <= ba; col <= a[7:0] + 8'd1; end
            default: ;
        endcase
    end
endmodule
