// =============================================================================
//  im1gfx_ecrd (version de portage, Tang Mega 138K) : file d'ecritures differees entre im1gfx_memc et la DDR3. Les lectures passent devant les ecritures (sauf si elles visent
//  une ligne qui attend dans la file : la file est alors videe d'abord) ; les ecritures partent par groupes : moins de pages DDR3 ouvertes et fermees.
// =============================================================================
`timescale 1ns/1ps
module im1gfx_ecrd #(parameter integer A = 4) (
    input  wire         clk, rst_n,
    input  wire         i_v, i_we, input wire [17:0] i_a, input wire [255:0] i_d, input wire [15:0] i_m, output wire i_r,
    output wire         o_v, o_we, output wire [17:0] o_a, output wire [255:0] o_d, output wire [15:0] o_m, input wire o_r,
    output wire         vide
);
    // Deux places a l'entree : la tete (ht) et une reserve (kr) ; i_r sort d'un registre. La tete est une vraie bascule, et l'adresse qui va y entrer (an) est
    // connue un cycle avant : la file compare a ce moment-la (chemin D).
    reg          hv, kv; reg [290:0] ht, kr; wire jr, v2;
    wire         prend = i_v & ~kv, avance = ~hv | jr;            // avance : la tete se libere ou est vide
    wire [290:0] in = {i_we, i_a, i_d, i_m};
    wire [17:0]  an = kv ? kr[289:272] : i_a;
    assign i_r = ~kv; assign vide = v2 & ~hv & ~kv;
    always @(posedge clk or negedge rst_n) if (!rst_n) begin hv <= 1'b0; kv <= 1'b0; end
        else if (avance) begin hv <= kv | prend; kv <= 1'b0; end
        else if (prend) kv <= 1'b1;
    always @(posedge clk) begin
        if (avance) ht <= kv ? kr : in;
        if (~kv) kr <= in;
    end
    im1gfx_ecrd0 #(.A(A)) u0 (.clk(clk), .rst_n(rst_n), .i_v(hv), .i_we(ht[290]), .i_a(ht[289:272]), .i_d(ht[271:16]), .i_m(ht[15:0]), .i_r(jr),
        .i_av(avance), .i_an(an), .o_v(o_v), .o_we(o_we), .o_a(o_a), .o_d(o_d), .o_m(o_m), .o_r(o_r), .vide(v2));
endmodule
module im1gfx_ecrd0 #(parameter integer A = 4) (
    input  wire         clk, rst_n,
    input  wire         i_v, i_we, input wire [17:0] i_a, input wire [255:0] i_d, input wire [15:0] i_m, output wire i_r,
    input  wire         i_av, input wire [17:0] i_an,            // i_av : l'entree change au prochain front, et sa nouvelle adresse sera i_an
    output reg          o_v, o_we, output reg [17:0] o_a, output reg [255:0] o_d, output reg [15:0] o_m, input wire o_r,
    output wire         vide
);
    localparam integer N = 1 << A;
    reg [17:0] qa [0:N-1]; reg [N-1:0] qv; reg [271:0] qd [0:N-1]; reg [A-1:0] w, r; reg [A:0] n;
    reg        vid;                                       // on vide
    reg [4:0]  cal;                                       // cycles sans lecture
    // mm[i] : la place i est occupee et vise la meme ligne que l'entree. Calcule quand l'entree change, efface quand la place i part.
    reg [N-1:0] mm; wire memes = |mm;
    integer    i;
    wire       lec   = i_v & ~i_we;
    wire       libre = ~o_v | o_r;
    wire       s_ec  = (n != 0) & (vid | (lec & memes) | (~lec & cal[4]));      // une ecriture part
    wire       s_le  = lec & ~memes & ~vid;                                       // une lecture part
    assign     i_r   = i_we ? (n != N) : (s_le & libre);
    wire       met   = i_v & i_we & (n != N), ote = s_ec & libre;
    assign     vide  = (n == 0) & ~o_v;
    always @(posedge clk or negedge rst_n) if (!rst_n) begin qv <= 0; w <= 0; r <= 0; n <= 0; vid <= 0; cal <= 0; o_v <= 0; o_we <= 0; end else begin
        cal <= lec ? 5'd0 : cal[4] ? cal : cal + 5'd1;
        if (n >= N - 4) vid <= 1'b1; else if (n <= 2) vid <= 1'b0;
        if (met) begin qv[w] <= 1'b1; w <= w + 1'b1; end
        if (ote) begin qv[r] <= 1'b0; r <= r + 1'b1; end
        n <= n + met - ote;
        if (libre) begin o_v <= s_ec | s_le; o_we <= s_ec; end
    end
    always @(posedge clk or negedge rst_n) if (!rst_n) mm <= 0;
        else for (i = 0; i < N; i = i + 1)
            if (i_av) mm[i] <= (met && w == i) ? (i_an == i_a) : (qv[i] & ~(ote && r == i) & (qa[i] == i_an));   // la ligne qui entre ce cycle compte aussi
            else if (ote && r == i) mm[i] <= 1'b0;
    always @(posedge clk) begin
        if (met) begin qa[w] <= i_a; qd[w] <= {i_m, i_d}; end
        if (libre) begin o_a <= s_ec ? qa[r] : i_a; {o_m, o_d} <= qd[r]; end
    end
endmodule
