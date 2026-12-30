// =============================================================================
//  im1m_afifo (portage Tang Mega 138K) : file entre deux horloges sans rapport. Repris de prototypes/3_memoire/adapt_gfx.v (module afifo).
//  Pointeurs binaires de chaque côté, passés à l'autre en code de Gray (un seul bit change à la fois) par deux bascules.
//  niv : occupation vue de l'écriture, jamais sous-estimée. vide sort d'une bascule. q est valable tant que vide = 0 ; re le retire.
//  Écrire dans une file pleine est interdit : c'est l'appelant qui compte (niv).
// =============================================================================
`timescale 1ns/1ps
module im1m_afifo #(parameter integer W = 8, parameter integer L = 4) (
    input  wire         wclk, wrst_n, we,
    input  wire [W-1:0] d,
    output wire [L:0]   niv,
    input  wire         rclk, rrst_n, re,
    output wire [W-1:0] q,
    output reg          vide
);
    reg  [W-1:0] m [0:(1<<L)-1];
    reg  [L:0]   wb, wg, rg1, rg2;                 // côté écriture
    reg  [L:0]   rb, rg, wg1, wg2;                 // côté lecture
    wire [L:0]   wbn = wb + {{L{1'b0}}, we};
    wire [L:0]   rbn = rb + {{L{1'b0}}, re & ~vide};
    reg  [L:0]   rbs; integer i;                   // pointeur de lecture revenu en binaire
    always @* begin rbs[L] = rg2[L]; for (i = L - 1; i >= 0; i = i - 1) rbs[i] = rbs[i+1] ^ rg2[i]; end
    assign niv = wb - rbs;
    assign q   = m[rb[L-1:0]];
    always @(posedge wclk) if (we) m[wb[L-1:0]] <= d;
    always @(posedge wclk or negedge wrst_n)
        if (!wrst_n) begin wb <= 0; wg <= 0; rg1 <= 0; rg2 <= 0; end
        else begin wb <= wbn; wg <= wbn ^ (wbn >> 1); rg1 <= rg; rg2 <= rg1; end
    always @(posedge rclk or negedge rrst_n)
        if (!rrst_n) begin rb <= 0; rg <= 0; wg1 <= 0; wg2 <= 0; vide <= 1'b1; end
        else begin rb <= rbn; rg <= rbn ^ (rbn >> 1); wg1 <= wg; wg2 <= wg1; vide <= ((rbn ^ (rbn >> 1)) == wg2); end
endmodule
