// SIMULATION SEULEMENT : modele de l'interface utilisateur de l'IP DDR3 (memes signaux, latence et arrets regles sur la mesure
// faite avec le vrai modele de l'IP), puis im1gfx_sdram = gpu_port + mem_arb + charge du CPU simulee + ce modele.
// La memoire est celle du modele de puce du banc (instance « m » plus haut dans la hierarchie) : les bancs restent inchanges.
`timescale 1ns/1ps
`ifndef LATL
 `define LATL 30
`endif
`ifndef LIGN
 `define LIGN 12
`endif
`ifndef TREF
 `define TREF 50
`endif
`ifndef ALEA
 `define ALEA 0
`endif
`ifndef CPUP
 `define CPUP 0
`endif
`ifndef QIP
 `define QIP 8
`endif
module im1gfx_sdram #(parameter integer CLK_HZ=74_250_000, TRC_PS=70_000, TRAS_PS=49_000, TRCD_PS=21_000, TRP_PS=21_000, TWR_CLK=2, TRRD_PS=14_000,
  TMRD_CLK=2, INIT_US=250, REF_PS=14_000_000, INIT_REFS=8)(
  input wire clk, input wire rst_n, input wire [2:0] cal, output reg init_done,
  input wire [3:0] c_req, input wire [3:0] c_we, input wire [83:0] c_addr, input wire [35:0] c_len, output wire [3:0] c_ack, output wire [3:0] c_wreq,
  input wire [127:0] c_wdata, input wire [7:0] c_wmask, output wire [3:0] c_rvalid, output wire [31:0] c_rdata,
  output wire sd_cke, output reg sd_cs_n, output reg sd_ras_n, output reg sd_cas_n, output reg sd_we_n, output reg [10:0] sd_addr, output reg [1:0] sd_ba,
  output reg [3:0] sd_dqm, input wire [31:0] sd_dq_i, output reg [31:0] sd_dq_o, output reg sd_dq_oe);
  assign sd_cke=1; initial begin sd_cs_n=0; sd_ras_n=1; sd_cas_n=1; sd_we_n=1; sd_addr=0; sd_ba=0; sd_dqm=15; sd_dq_o=0; sd_dq_oe=0; init_done=0; end
  reg uclk=0; initial begin #3.3; forever #5 uclk=~uclk; end               // 100 MHz, sans rapport de phase avec clk
  reg [1:0] ur=0; always @(posedge uclk or negedge rst_n) if(!rst_n) ur<=0; else ur<={ur[0],1'b1};
  integer ini=0; reg cal_ok=0; always @(posedge uclk) if(!ur[1]) begin ini<=0; cal_ok<=0; end else if(ini<2000) ini<=ini+1; else cal_ok<=1;
  reg i1=0; always @(posedge clk or negedge rst_n) if(!rst_n) begin i1<=0; init_done<=0; end else begin i1<=cal_ok; init_done<=i1; end
  wire gv,gw,gr; wire [17:0] ga; wire [255:0] gd; wire [31:0] gm; wire [1:0] prv; wire [255:0] prd; wire [1:0] pre_;
  gpu_port #(.PIPE(`PIPE)) g(.clk(clk),.rst_n(rst_n),.pret(init_done),.c_req(c_req),.c_we(c_we),.c_addr(c_addr),.c_len(c_len),.c_ack(c_ack),.c_wreq(c_wreq),
    .c_wdata(c_wdata),.c_wmask(c_wmask),.c_rvalid(c_rvalid),.c_rdata(c_rdata),.uclk(uclk),.urst_n(ur[1]),.q_v(gv),.q_we(gw),.q_a(ga),.q_d(gd),.q_m(gm),.q_re(gr),
    .r_v(prv[1]),.r_d(prd));
  // charge du CPU : une demande toutes les CPUP periodes (0 = aucune), lignes au hasard, lecture 3 fois sur 4, dans la moitie CPU
  reg cv=0, cw=0; reg [17:0] ca=0; integer cn=0; 
  always @(posedge uclk) if(!cal_ok) begin cv<=0; cn<=0; end else begin cn<=cn+1; if(cv && pre_[0]) cv<=0; else if(`CPUP!=0 && !cv && cn>=`CPUP) begin cv<=1; cn<=0; ca<=$random; cw<=($random&3)==0; end end
  wire rc, rd_, ce, we_; wire [2:0] cmd; wire [28:0] ad; wire [255:0] wd; wire [31:0] wm; reg [255:0] rd=0; reg rv=0;
  mem_arb a(.uclk(uclk),.urst_n(ur[1]),.pret(cal_ok),.p_v({gv,cv}),.p_we({gw,cw}),.p_a({1'b1,ga,1'b0,ca}),.p_d({gd,256'd0}),.p_m({gm,32'd0}),.p_re(pre_),
    .p_rv(prv),.p_rd(prd),.cmd_ready(rc),.wr_data_rdy(rd_),.cmd(cmd),.cmd_en(ce),.addr(ad),.wr_data(wd),.wr_data_en(we_),.wr_data_mask(wm),.rd_data(rd),.rd_data_valid(rv));
  assign gr=pre_[1];
  // ---- modele de l'IP : ordre strict ; temps = max(libre, arrivee) + 1 si la ligne est ouverte, + LIGN sinon ; donnees LATL apres ----
  integer cyc=0, libre=0, ref_=0, c, x, dernier=0; reg [15:0] lo [0:7]; reg [7:0] ouv=0; reg [255:0] fd [0:1023]; integer ft [0:1023]; reg [9:0] fw=0, fr=0;
  reg pause=0; integer pn=0; 
  assign rc = cal_ok && (libre-cyc < `QIP) && !pause; assign rd_ = rc;
  // retrouver l'adresse 32 bits : a[18]=1 pour le GPU
  wire [18:0] b = {ad[18:10], ad[27:25], ad[9:3]}; integer j; reg [20:0] w; reg [255:0] t; reg [31:0] v;
  integer st_c=0, st_g=0, st_miss=0, st_ref=0; 
  always @(posedge uclk) begin cyc=cyc+1; rv<=0;
    if(`ALEA!=0) begin if(pn>0) begin pn=pn-1; pause<=(pn>0); end else if(($random&31)==0) begin pn=($random&31)+1; pause<=1; end end
    if(cal_ok) begin
      ref_=ref_+1; if(ref_>=780) begin ref_=0; if(libre<cyc) libre=cyc; libre=libre+`TREF; ouv=0; st_ref=st_ref+1; end
      if(ce & rc) begin
        c = (libre>cyc)?libre:cyc; x = (ouv[ad[27:25]] && lo[ad[27:25]]==ad[24:10]) ? 1 : `LIGN; if(x!=1) st_miss=st_miss+1; ouv[ad[27:25]]=1; lo[ad[27:25]]=ad[24:10];
        libre=c+x; if(b[18]) st_g=st_g+1; else st_c=st_c+1;
        if(b[18]) for(j=0;j<8;j=j+1) begin w={b[17:0],j[2:0]}; 
           if(cmd==3'd0) begin v=m.mem[{w[9:8],w[20:10],w[7:0]}]; if(!wm[j*4]) begin v[15:0]=wd[j*32+:16]; end if(!wm[j*4+2]) v[31:16]=wd[j*32+16+:16];
               if(wm[j*4+:4]!=4'hF) begin m.mem[{w[9:8],w[20:10],w[7:0]}]=v; m.n_wrw=m.n_wrw+1; end end
           else t[j*32+:32]=m.mem[{w[9:8],w[20:10],w[7:0]}]; end
        else t=256'hx;
        if(cmd!=3'd0) begin fd[fw]=t; x=libre+`LATL+((`ALEA!=0)?($random&`ALEA):0); if(x<=dernier) x=dernier+1; dernier=x; ft[fw]=x; fw=fw+1; end
      end
      if(fr!=fw && ft[fr]<=cyc) begin rv<=1; rd<=fd[fr]; fr=fr+1; end
    end end
 bilan_gfx bil(.clk(clk),.req(c_req),.ack(c_ack),.rv(c_rvalid),.wq(c_wreq));
`ifdef BILAN
  // delai demande -> premier mot du balayage, et occupation
  integer t_req=0, dmax=0, dl; reg att=0; always @(posedge clk) begin if(c_ack[0]) begin if(!att) t_req<=$time; att<=1; end if(c_rvalid[0]&&att) begin dl=$time-t_req; if(dl>dmax) dmax=dl; att<=0; end end
  always #2000000 $display("  [memoire t=%0d us] paquets gpu %0d cpu %0d lignes %0d refresh %0d ; delai max prise->1er mot du balayage %0d ns",$time/1000,st_g,st_c,st_miss,st_ref,dmax);
`endif
endmodule
