// Memoire IDEALE derriere les ports actuels des clients : pas de latence, pas d'ouverture de page, pas de rafraichissement, chaque client a son port.
// 1 mot de 32 bits par cycle et par client (la largeur des ports). Donne la limite de « changer seulement la memoire ».
`timescale 1ns/1ps
module mem_ideal (input clk, input rst_n, output init_done,
    input [3:0] c_req, input [3:0] c_we, input [83:0] c_addr, input [35:0] c_len,
    output [3:0] c_ack, output [3:0] c_wreq, input [127:0] c_wdata, input [7:0] c_wmask, output [3:0] c_rvalid, output [127:0] c_rdata4);
    assign init_done = rst_n;
    reg [31:0] mem [0:2097151];
    genvar g;
    generate for (g = 0; g < 4; g = g + 1) begin : p
        reg ack = 0, wreq = 0, rv = 0; reg [31:0] rd; reg [8:0] n = 0; reg [20:0] a; reg w = 0; reg d1 = 0; reg [20:0] a1;
        assign c_ack[g] = ack; assign c_wreq[g] = wreq; assign c_rvalid[g] = rv; assign c_rdata4[32*g+:32] = rd;
        // une rafale est acceptee des que la precedente demande son dernier mot ; mot 0 en meme temps que ack (comme im1gfx_sdram)
        wire take = c_req[g] & ~ack & (n == 0);
        wire [20:0] ad = c_addr[21*g+:21]; wire [8:0] ln = c_len[9*g+:9];
        always @(posedge clk) if (!rst_n) begin ack <= 0; wreq <= 0; rv <= 0; n <= 0; d1 <= 0; end else begin
            ack <= take; wreq <= 0; rv <= 0;
            d1 <= wreq; a1 <= a;
            if (d1) begin if (!c_wmask[2*g]) mem[a1][15:0] <= c_wdata[32*g+:16]; if (!c_wmask[2*g+1]) mem[a1][31:16] <= c_wdata[32*g+16+:16]; end
            if (take) begin
                a <= ad; n <= ln - 1; w <= c_we[g];
                if (c_we[g]) wreq <= 1; else begin rv <= 1; rd <= mem[ad]; end
            end else if (n != 0) begin
                a <= a + 1; n <= n - 1;
                if (w) wreq <= 1; else begin rv <= 1; rd <= mem[a + 21'd1]; end
            end
        end
    end endgenerate
endmodule
