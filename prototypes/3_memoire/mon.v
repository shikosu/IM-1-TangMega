`timescale 1ns/1ps
module mon(input clk, input init, input req); integer c=0,ci=0,cr=0,n=0; reg z=0,q=0;
 always @(posedge clk) begin c=c+1; if(init && !z) begin z=1; ci=c; end if(z && req) begin n=n+1; if(n==1) cr=c; end end
 final $display("MON init a %0d, 1re demande %0d, fin %0d, depuis init %0d, depuis 1re demande %0d, demandes %0d",ci,cr,c,c-ci,c-cr,n); endmodule
