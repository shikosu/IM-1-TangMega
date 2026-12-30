`timescale 1ns/1ps
module bilan_gfx(input clk, input [3:0] req, ack, rv, wq);
 integer nm=0,nt=0,nl=0,ne=0,na=0,cy=0,nb0=0,lat=0,lmx=0,t0=0,tt=0; reg ph=0; reg tard=0;
 always @(posedge clk) begin cy=cy+1; if(im1gfx_core.mot_busy) nm=nm+1; if(im1gfx_core.tri_busy) nt=nt+1; if(rv[2]) nl=nl+1; if(wq[2]) ne=ne+1; if(ack[2]) na=na+1; if(rv[0]) nb0=nb0+1;
   if(im1gfx_core.late_flag && !tard) begin tard=1; $display("  BILAN : LIGNE EN RETARD a %0t",$time); end
   if(req[0]&&!ph) begin ph=1; t0=cy; end if(rv[0]&&ph) begin ph=0; lat=cy-t0; if(lat>lmx) lmx=lat; end end
 final $display("BILAN cycles %0d moteur occupe %0d (dont triangles %0d) rafales %0d mots lus %0d ecrits %0d | balayage : %0d mots, delai max demande->1er mot %0d cycles",cy,nm,nt,na,nl,ne,nb0,lmx);
endmodule
