// ESSAI (agent memoire) : cote CPU. Memes ports cote coeur que im1r_sdram ; derriere, une file de paquets de 32 octets.
// Un paquet DDR3 = 2 lignes de cache : 4 tampons gardent les derniers paquets lus, et le paquet suivant est demande d'avance (AVANCE=1).
// Synthetisable. Aucune autre source n'ecrit cette moitie de la DDR3 : les tampons restent justes (une ecriture les met a jour).
`timescale 1ns/1ps
module cpu_port #(parameter AVANCE=1)(
  input clk, input rst_n, input pret,
  input req, input req_we, input [21:0] req_addr, input [15:0] req_wdata, output reg busy, output reg [15:0] rdata,
  input req_ln, output reg ln_we, output reg [1:0] ln_n, output reg [31:0] ln_data, output reg ln_fin,
  input uclk, input urst_n, output q_v, output q_we, output [17:0] q_a, output [255:0] q_d, output [31:0] q_m, input q_re, input r_v, input [255:0] r_d);
  localparam LIBRE=0, CHERCHE=1, SERT=2, ECRIT=3;
  reg [1:0] st; reg [21:0] a; reg [15:0] d; reg ln; reg [1:0] k;
  // ---- 4 tampons : etiquette = adresse du paquet ----
  reg [17:0] et [0:3]; reg [3:0] ok, att, mort; reg [255:0] tb [0:3]; reg [1:0] rr;
  // ---- ordre des lectures en vol ----
  reg [1:0] fo [0:3]; reg [1:0] fw, fr; 
  wire [17:0] p = a[21:4]; wire [17:0] pn = p + 18'd1;
  wire [3:0] m, mn; genvar g; generate for(g=0;g<4;g=g+1) begin: c assign m[g]=(ok[g]|att[g]) & ~mort[g] & (et[g]==p); assign mn[g]=(ok[g]|att[g]) & ~mort[g] & (et[g]==pn); end endgenerate
  wire [1:0] s = m[1]?2'd1:m[2]?2'd2:m[3]?2'd3:2'd0; reg [1:0] sv;
  // tampon a remplacer : le suivant du tour qui n'est ni attendu ni en service
  wire [1:0] r1=rr, r2=rr+2'd1, r3=rr+2'd2, r4=rr+2'd3; wire [3:0] pris = att | (4'b0001<<sv);
  wire [1:0] v = ~pris[r1]?r1 : ~pris[r2]?r2 : ~pris[r3]?r3 : r4; wire vok = ~&pris;
  wire [2:0] qn; wire place = qn < 3'd3; 
  reg dem;                                                       // avance a faire (apres la demande du CPU)
  reg qwe; reg [17:0] qa; reg qpush;
  wire rvide; wire [255:0] rq; wire arr = ~rvide;
  wire [255:0] w = tb[sv]; wire [1:0] grp = a[2:1]+k; wire [2:0] gi = {a[3],grp};
  integer i;
  always @(posedge clk or negedge rst_n) if(!rst_n) begin
     st<=LIBRE; busy<=0; rdata<=0; ln_we<=0; ln_n<=0; ln_data<=0; ln_fin<=0; ok<=0; att<=0; mort<=0; rr<=0; fw<=0; fr<=0; dem<=0; qpush<=0; qwe<=0; qa<=0; a<=0; d<=0; ln<=0; k<=0; sv<=0;
     for(i=0;i<4;i=i+1) et[i]<=0;
  end else begin
     ln_we<=0; ln_fin<=0; qpush<=0;
     // arrivee d'un paquet
     if(arr) begin fr<=fr+2'd1; att[fo[fr]]<=0; if(mort[fo[fr]]) mort[fo[fr]]<=0; else ok[fo[fr]]<=1; end
     case(st)
      LIBRE: if(req) begin busy<=1; a<=req_addr; d<=req_wdata; ln<=req_ln; k<=0; st<= req_we ? ECRIT : CHERCHE; end
      ECRIT: if(pret && place && !qpush) begin qpush<=1; qwe<=1; qa<=p; busy<=0; st<=LIBRE; if(|m) begin if(att[s]) mort[s]<=1; end end
      CHERCHE: if(|m) begin if(ok[s]) begin sv<=s; st<=SERT; dem<=(AVANCE!=0) & ln; end end
               else if(pret && place && !qpush && vok) begin qpush<=1; qwe<=0; qa<=p; et[v]<=p; ok[v]<=0; att[v]<=1; fo[fw]<=v; fw<=fw+2'd1; rr<=v+2'd1; end
      SERT: if(ln) begin ln_we<=1; ln_n<=grp; ln_data<=w[gi*32+:32]; k<=k+2'd1; if(k==2'd3) begin ln_fin<=1; busy<=0; st<=LIBRE; end end
            else begin rdata<=w[a[3:0]*16+:16]; busy<=0; st<=LIBRE; end
     endcase
     if(dem && st!=CHERCHE && st!=ECRIT && !req) begin if((|mn) || p==18'h3FFFF) dem<=0; else if(place && !qpush && vok) begin dem<=0; qpush<=1; qwe<=0; qa<=pn; et[v]<=pn; ok[v]<=0; att[v]<=1; fo[fw]<=v; fw<=fw+2'd1; rr<=v+2'd1; end end
  end
  always @(posedge clk) begin if(arr) tb[fo[fr]]<=rq; if(st==ECRIT && pret && place && !qpush && (|m) && ok[s]) tb[s][a[3:0]*16+:16]<=d; end
  // ---- files entre horloges : la donnee d'une ecriture est repetee, le masque choisit ----
  reg [15:0] qd; reg [3:0] qp; always @(posedge clk) begin qd<=d; qp<=a[3:0]; end
  wire vide; wire [15:0] fd; wire [3:0] fp; assign q_v=~vide; assign q_d={16{fd}}; assign q_m = ~(32'd3 << {fp,1'b0});
  afifo #(.W(1+18+16+4),.L(2),.VR(1)) fq(.wclk(clk),.wrst_n(rst_n),.we(qpush),.d({qwe,qa,qd,qp}),.niv(qn),.rclk(uclk),.rrst_n(urst_n),.re(q_re),.q({q_we,q_a,fd,fp}),.vide(vide));
  afifo #(.W(256),.L(3)) fr_(.wclk(uclk),.wrst_n(urst_n),.we(r_v),.d(r_d),.niv(),.rclk(clk),.rrst_n(rst_n),.re(arr),.q(rq),.vide(rvide));
endmodule
