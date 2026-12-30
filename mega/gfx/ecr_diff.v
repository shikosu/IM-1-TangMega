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
    // deux places a l'entree : i_r sort d'un registre
    reg [290:0] f [0:1]; reg fw, fr; reg [1:0] fn; wire jr, v2; wire [290:0] q = f[fr];
    assign i_r = ~fn[1]; assign vide = v2 & (fn == 2'd0);
    always @(posedge clk or negedge rst_n) if (!rst_n) begin fw <= 0; fr <= 0; fn <= 0; end
        else begin if (i_v & i_r) fw <= ~fw; if ((fn != 0) & jr) fr <= ~fr; fn <= fn + (i_v & i_r) - ((fn != 0) & jr); end
    always @(posedge clk) if (i_v & i_r) f[fw] <= {i_we, i_a, i_d, i_m};
    im1gfx_ecrd0 #(.A(A)) u0 (.clk(clk), .rst_n(rst_n), .i_v(fn != 0), .i_we(q[290]), .i_a(q[289:272]), .i_d(q[271:16]), .i_m(q[15:0]), .i_r(jr),
        .o_v(o_v), .o_we(o_we), .o_a(o_a), .o_d(o_d), .o_m(o_m), .o_r(o_r), .vide(v2));
endmodule
module im1gfx_ecrd0 #(parameter integer A = 4) (
    input  wire         clk, rst_n,
    input  wire         i_v, i_we, input wire [17:0] i_a, input wire [255:0] i_d, input wire [15:0] i_m, output wire i_r,
    output reg          o_v, o_we, output reg [17:0] o_a, output reg [255:0] o_d, output reg [15:0] o_m, input wire o_r,
    output wire         vide
);
    localparam integer N = 1 << A;
    reg [17:0] qa [0:N-1]; reg [N-1:0] qv; reg [271:0] qd [0:N-1]; reg [A-1:0] w, r; reg [A:0] n;
    reg        vid;                                       // on vide
    reg [4:0]  cal;                                       // cycles sans lecture
    integer    i; reg memes; always @* begin memes = 0; for (i = 0; i < N; i = i + 1) if (qv[i] && qa[i] == i_a) memes = 1; end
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
    always @(posedge clk) begin
        if (met) begin qa[w] <= i_a; qd[w] <= {i_m, i_d}; end
        if (libre) begin o_a <= s_ec ? qa[r] : i_a; {o_m, o_d} <= qd[r]; end
    end
endmodule
