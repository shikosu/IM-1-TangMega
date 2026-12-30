// ESSAI (agent memoire) : im1gfx_sdram refait devant une DDR3 commune. Memes ports cote clients.
// afifo, gpu_port et mem_arb sont synthetisables ; le modele de l'IP (modele_ip.v) ne sert qu'a la simulation.
`timescale 1ns/1ps
module afifo #(parameter W=8, L=4, VR=0)(   // VR=1 : drapeau « vide » en registre (1 cycle de latence en plus)
  input wclk, input wrst_n, input we, input [W-1:0] d, output [L:0] niv,
  input rclk, input rrst_n, input re, output [W-1:0] q, output vide);
  reg [W-1:0] m [0:(1<<L)-1];
  reg [L:0] wb, wg, rb, rg, rg1, rg2, wg1, wg2; integer i;
  wire [L:0] wbn = wb + {{L{1'b0}},we}, rbn = rb + {{L{1'b0}},(re & ~vide)};
  reg [L:0] rbs; always @* begin rbs[L]=rg2[L]; for(i=L-1;i>=0;i=i-1) rbs[i]=rbs[i+1]^rg2[i]; end
  assign niv = wb - rbs;                       // occupation vue de l'ecriture (pessimiste)
  reg vr; always @(posedge rclk or negedge rrst_n) if(!rrst_n) vr<=1'b1; else vr <= ((rbn^(rbn>>1)) == wg2);
  assign vide = (VR!=0) ? vr : (rg == wg2);
  assign q = m[rb[L-1:0]];
  always @(posedge wclk) if(we) m[wb[L-1:0]] <= d;
  always @(posedge wclk or negedge wrst_n) if(!wrst_n) begin wb<=0; wg<=0; rg1<=0; rg2<=0; end
    else begin wb<=wbn; wg<=wbn^(wbn>>1); rg1<=rg; rg2<=rg1; end
  always @(posedge rclk or negedge rrst_n) if(!rrst_n) begin rb<=0; rg<=0; wg1<=0; wg2<=0; end
    else begin rb<=rbn; rg<=rbn^(rbn>>1); wg1<=wg; wg2<=wg1; end
endmodule

module gpu_port #(parameter QL=4, RL=6, PIPE=1)(
  input clk, input rst_n, input pret,
  input [3:0] c_req, input [3:0] c_we, input [83:0] c_addr, input [35:0] c_len,
  output reg [3:0] c_ack, output reg [3:0] c_wreq, input [127:0] c_wdata, input [7:0] c_wmask,
  output reg [3:0] c_rvalid, output reg [31:0] c_rdata,
  input uclk, input urst_n,
  output q_v, output q_we, output [17:0] q_a, output [255:0] q_d, output [31:0] q_m, input q_re,
  input r_v, input [255:0] r_d);
  // ---- choix : meme regle que l'arbitre actuel (0 > 1 > 2 > 3, la fenetre passe une fois avant le balayage) ----
  reg [9:0] rdo [0:3];                         // mots de lecture encore a rendre, par client
  reg [RL:0] bdo;                              // paquets de lecture en vol (credit de la FIFO de retour)
  reg [3:0] ino;                               // rafales de lecture en vol
  reg win_first; reg [1:0] st; reg [8:0] wn; reg [5:0] rn; reg [17:0] ra;
  localparam IDLE=0, WR=1, RD=2;
  // comptes ajoutes un cycle apres le choix (rn0 = 1er cycle de RD) : le choix suivant a lieu au plus tot 2 cycles apres
  reg rn0; reg [8:0] gl_r; reg [2:0] go_r; reg [1:0] gs_r;
  wire [9:0] nbs = {7'd0,go_r} + {1'b0,gl_r} + 10'd7; wire [5:0] nbr = nbs[8:3]; wire [5:0] rnc = rn0 ? nbr : rn;
  wire [3:0] el; genvar g;
  generate for(g=0;g<4;g=g+1) begin: e
    // credit : une rafale fait au plus 33 paquets, donc bdo < 32 suffit pour une FIFO de 64 (test sur 2 bits)
    assign el[g] = c_req[g] & ~c_ack[g] & (c_we[g] ? (rdo[g]==0) : ((PIPE!=0 || rdo[g]==0) && (bdo[RL:RL-1]==0) && ~ino[3]));
  end endgenerate
  wire [1:0] gs = (el[1]&win_first)?2'd1 : el[0]?2'd0 : el[1]?2'd1 : el[2]?2'd2 : 2'd3;
  wire go = (st==IDLE) & pret & (el!=0);
  wire [20:0] ga = c_addr[gs*21+:21]; wire [8:0] gl = c_len[gs*9+:9]; wire gw = c_we[gs];
  wire [QL:0] qn; wire place = qn < (1<<QL)-3;
  // ---- ecritures : mot demande, donnee au cycle suivant, regroupement en paquets de 32 octets ----
  reg [1:0] wc; reg [20:0] wa; reg wl; reg d1; reg [1:0] dc; reg [20:0] da; reg dl;
  reg [255:0] ad_; reg [31:0] am_; reg [255:0] dd; reg [31:0] dm; 
  wire [31:0] wdm = c_wdata[dc*32+:32]; wire [1:0] wmm = c_wmask[dc*2+:2];
  always @* begin dd=ad_; dm=am_; dd[da[2:0]*32+:32]=wdm; dm[da[2:0]*4+:4]={wmm[1],wmm[1],wmm[0],wmm[0]}; end
  wire wpush = d1 & (dl | (da[2:0]==3'd7));
  wire rpush = (st==RD) & place & ~d1;
  // ---- retour des lectures ----
  wire [255:0] rq; wire rvide; reg [13:0] inf [0:7]; reg [2:0] iw, ir;      // inf = {client, longueur, decalage}
  wire iv = (ino!=0); wire [13:0] ih = inf[ir];
  reg ua; reg [2:0] uo; reg [8:0] ul; reg [1:0] uc;                         // rafale en cours de sortie
  wire [2:0] o = ua ? uo : ih[2:0]; wire [8:0] l = ua ? ul : ih[11:3]; wire [1:0] cl = ua ? uc : ih[13:12];
  wire out = (ua | iv) & ~rvide; wire fin1 = out & (l==9'd1); wire rpop = out & ((o==3'd7) | (l==9'd1));
  integer k;
  always @(posedge clk or negedge rst_n) if(!rst_n) begin
     for(k=0;k<4;k=k+1) rdo[k]<=0; bdo<=0; ino<=0; win_first<=0; st<=IDLE; wn<=0; rn<=0; rn0<=0; gl_r<=0; go_r<=0; gs_r<=0; ra<=0; c_ack<=0; c_wreq<=0; c_rvalid<=0; c_rdata<=0;
     wc<=0; wa<=0; wl<=0; d1<=0; dc<=0; da<=0; dl<=0; ad_<=0; am_<=32'hFFFFFFFF; iw<=0; ir<=0; uo<=0; ul<=0; ua<=0; uc<=0;
  end else begin
     c_ack<=0; c_wreq<=0; c_rvalid<=0;
     d1 <= |c_wreq; dc<=wc; da<=wa; dl<=wl;
     if(go) begin
        c_ack[gs]<=1'b1; if(gs==0) win_first<=c_req[1]; else if(gs==1) win_first<=0;
        if(gw) begin c_wreq[gs]<=1'b1; wc<=gs; wa<=ga; wl<=(gl==9'd1); wn<=gl-9'd1; if(gl!=9'd1) st<=WR; end
        else begin st<=RD; rn0<=1; gl_r<=gl; go_r<=ga[2:0]; gs_r<=gs; ra<=ga[20:3]; inf[iw]<={gs,gl,ga[2:0]}; iw<=iw+3'd1; end
     end
     if(st==WR && place) begin c_wreq[wc]<=1'b1; wa<=wa+21'd1; wl<=(wn==9'd1); wn<=wn-9'd1; if(wn==9'd1) st<=IDLE; end
     if(st==RD) begin rn0<=0; rn<=rnc-{5'd0,rpush}; end
     if(rpush) begin ra<=ra+18'd1; if(rnc==6'd1) st<=IDLE; end
     if(d1) begin if(wpush) am_<=32'hFFFFFFFF; else begin ad_<=dd; am_<=dm; end end
     if(out) begin c_rvalid[cl]<=1'b1; c_rdata<=rq[o*32+:32]; uo<=o+3'd1; ul<=l-9'd1; uc<=cl; ua<=~fin1; if(!ua) ir<=ir+3'd1; end
     for(k=0;k<4;k=k+1) rdo[k] <= rdo[k] + ((rn0 && gs_r==k) ? {1'b0,gl_r} : 10'd0) - ((out && cl==k) ? 10'd1 : 10'd0);
     bdo <= bdo + (rn0 ? nbr : 6'd0) - {{RL{1'b0}},rpop};
     ino <= ino + {3'd0,(go && !gw)} - {3'd0,(out && !ua)};
  end
  wire qvide; assign q_v=~qvide;
  afifo #(.W(1+18+256+32),.L(QL),.VR(1)) fq(.wclk(clk),.wrst_n(rst_n),.we(wpush|rpush),
     .d(wpush ? {1'b1,da[20:3],dd,dm} : {1'b0,ra,288'd0}),.niv(qn),.rclk(uclk),.rrst_n(urst_n),.re(q_re),.q({q_we,q_a,q_d,q_m}),.vide(qvide));
  afifo #(.W(256),.L(RL)) fr(.wclk(uclk),.wrst_n(urst_n),.we(r_v),.d(r_d),.niv(),.rclk(clk),.rrst_n(rst_n),.re(rpop),.q(rq),.vide(rvide));
endmodule

// Arbitre 2 entrees (0 = CPU, 1 = GPU) vers l'interface utilisateur de l'IP Gowin (paquets de 32 octets)
module mem_arb(input uclk, input urst_n, input pret,
  input [1:0] p_v, input [1:0] p_we, input [37:0] p_a, input [511:0] p_d, input [63:0] p_m, output [1:0] p_re,
  output [1:0] p_rv, output [255:0] p_rd,
  input cmd_ready, input wr_data_rdy, output [2:0] cmd, output cmd_en, output [28:0] addr,
  output [255:0] wr_data, output wr_data_en, output [31:0] wr_data_mask, input [255:0] rd_data, input rd_data_valid);
  reg v, w; reg [18:0] a; reg [255:0] d; reg [31:0] k;            // un paquet en attente
  wire ok = cmd_ready & (~w | wr_data_rdy);
  assign cmd_en = v & ok; assign wr_data_en = v & w & ok; assign cmd = {2'b00,~w};
  assign addr = {1'b0, a[9:7], 6'd0, a[18:10], a[6:0], 3'd0};     // rang, banque, ligne (bits hauts a 0), colonne
  assign wr_data = d; assign wr_data_mask = k;
  reg tg [0:63]; reg [5:0] tw, tr; reg [6:0] en; reg plein;   // lectures en vol ; plein est en registre (marge de 8 places)
  // priorite BORNEE : le CPU passe d'abord, puis le GPU a droit a 3 paquets s'il attend. (Priorite CPU absolue : ligne video en retard
  // au banc tb_gimg720 sous charge.)
  reg [1:0] tour; wire s = p_v[1] & (~p_v[0] | (tour!=0)); wire go = pret & (|p_v) & (~v | ok) & ~plein;
  assign p_re = {go & s, go & ~s};
  always @(posedge uclk) if(go) begin a<=p_a[s*19+:19]; d<=p_d[s*256+:256]; k<=p_m[s*32+:32]; end
  always @(posedge uclk or negedge urst_n) if(!urst_n) begin v<=0; w<=0; tw<=0; tr<=0; tour<=0; en<=0; plein<=0; end
   else begin
    if(go) tour <= s ? tour-{1'b0,(tour!=0)} : 2'd3;
    if(go) begin v<=1; w<=p_we[s]; if(!p_we[s]) tw<=tw+6'd1; end else if(ok) v<=0;
    en <= en + {6'd0,(go && !p_we[s])} - {6'd0,rd_data_valid}; plein <= (en>=7'd56);
    if(rd_data_valid) tr<=tr+6'd1; end
  always @(posedge uclk) if(go && !p_we[s]) tg[tw]<=s;
  assign p_rv = {rd_data_valid & tg[tr], rd_data_valid & ~tg[tr]}; assign p_rd = rd_data;
endmodule
