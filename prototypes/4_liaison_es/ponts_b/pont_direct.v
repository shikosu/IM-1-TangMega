// ESSAI (recherche) : strategie (b). Memes contrats que im1r_bridge / im1r_gbridge cote CPU, mais 16 bits synchrones.
`timescale 1ns/1ps
// ---- E/S : registre d'ordre (adresse, donnee, we/re) vers les registres de im1es_core, meme horloge ----
module im1m_pont_es #(parameter GARDE = 1) (   // GARDE = 1 : une lecture qui suit immediatement une ecriture attend 1 cycle de plus
    input  wire clk, rst_n, start_rd, start_wr, input wire [7:0] addr, input wire [15:0] wdata,
    output wire stall, output reg [15:0] rdata, output reg rfail, output wire [1:0] stat,
    output reg reg_we, reg_re, output reg [7:0] reg_addr, output reg [15:0] reg_wdata, input wire [15:0] reg_rdata, input wire rdy_n);
    reg [1:0] rdy_s; reg pend, r2; reg [7:0] pa;
    always @(posedge clk or negedge rst_n) if (!rst_n) rdy_s <= 0; else rdy_s <= {rdy_s[0], ~rdy_n};
    wire ready = rdy_s[1];
    assign stat = {1'b0, ready};
    assign stall = start_rd | pend | reg_re | r2;
    wire garde = GARDE & reg_we;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin reg_we <= 0; reg_re <= 0; pend <= 0; r2 <= 0; rfail <= 0; rdata <= 16'hFFFF; reg_addr <= 0; reg_wdata <= 0; pa <= 0; end
        else begin
            reg_we <= start_wr & ready; reg_re <= 0; r2 <= reg_re;
            if (start_wr & ready) begin reg_addr <= addr; reg_wdata <= wdata; end
            if (start_rd) begin
                if (!ready) begin rdata <= 16'hFFFF; rfail <= 1; end
                else if (garde) begin pend <= 1; pa <= addr; end
                else begin reg_re <= 1; reg_addr <= addr; end
            end
            if (pend) begin pend <= 0; reg_re <= 1; reg_addr <= pa; end
            if (r2) begin rdata <= reg_rdata; rfail <= 0; end
        end
endmodule
// ---- GPU : meme poignee de main que les sorties de im1gfx_link (wr_valid/wr_ready, rd_valid/rd_done), sans paquets ----
module im1m_pont_gfx (
    input  wire clk, rst_n, start_rd, start_wr, input wire [15:0] addr, wdata,
    output wire stall, output reg [15:0] rdata, output reg rfail, output wire [1:0] stat,
    output reg wr_valid, output reg [15:0] wr_addr, wr_data, input wire wr_ready,
    output reg rd_valid, output reg [15:0] rd_addr, input wire rd_done, input wire [15:0] rd_data, input wire rdy_n);
    reg [1:0] rdy_s; reg pw, rbusy; reg [15:0] pwa, pwd;
    always @(posedge clk or negedge rst_n) if (!rst_n) rdy_s <= 0; else rdy_s <= {rdy_s[0], ~rdy_n};
    wire ready = rdy_s[1];
    wire libre = ~wr_valid | wr_ready;                       // le registre d'ecriture peut etre rempli a ce front
    assign stat = {1'b0, ready};
    assign stall = start_rd | rbusy | pw | (start_wr & ready & ~libre);
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin wr_valid <= 0; rd_valid <= 0; pw <= 0; rbusy <= 0; rfail <= 0; rdata <= 0; wr_addr <= 0; wr_data <= 0; rd_addr <= 0; pwa <= 0; pwd <= 0; end
        else begin
            if (wr_valid & wr_ready) wr_valid <= 0;
            if (pw & libre) begin pw <= 0; wr_valid <= 1; wr_addr <= pwa; wr_data <= pwd; end
            if (start_wr & ready) begin
                if (libre & ~pw) begin wr_valid <= 1; wr_addr <= addr; wr_data <= wdata; end
                else begin pw <= 1; pwa <= addr; pwd <= wdata; end
            end
            if (start_rd) begin
                if (!ready) begin rdata <= 16'h0000; rfail <= 1; end
                else begin rbusy <= 1; rd_addr <= addr; end
            end
            if (rbusy & libre & ~pw & ~rd_valid & ~rd_done) rd_valid <= 1;   // derriere les ecritures
            if (rd_valid & rd_done) begin rd_valid <= 0; rbusy <= 0; rdata <= rd_data; rfail <= 0; end
        end
endmodule
