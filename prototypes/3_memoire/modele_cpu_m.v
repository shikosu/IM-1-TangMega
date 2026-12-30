// SIMULATION : im1r_sdram = cpu_port + mem_arb + modele de l'IP ; memoire = puce du banc (« chip »)
`timescale 1ns/1ps
module im1r_sdram #(parameter integer LIGNE=0, CLK_HZ=25_200_000, CAS_LAT=2, SDCLK_INV=1)(
    input wire clk, rst_n, req, req_we, input wire [21:0] req_addr, input wire [15:0] req_wdata,
    output busy, output [15:0] rdata, output reg init_done, input wire [1:0] rd_extra,
    input wire req_ln, output ln_we, output [1:0] ln_n, output [31:0] ln_data, output ln_fin,
    output wire sd_cke, output reg sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, output reg [10:0] sd_addr, output reg [1:0] sd_ba,
    output reg [3:0] sd_dqm, input wire [31:0] sd_dq_i, output reg [31:0] sd_dq_o, output reg sd_dq_oe);
  assign sd_cke=1; initial begin sd_cs_n=0; sd_ras_n=1; sd_cas_n=1; sd_we_n=1; sd_addr=0; sd_ba=0; sd_dqm=15; sd_dq_o=0; sd_dq_oe=0; init_done=0; end
  reg uclk=0; initial begin #3.3; forever #5 uclk=~uclk; end
  reg [1:0] ur=0; always @(posedge uclk or negedge rst_n) if(!rst_n) ur<=0; else ur<={ur[0],1'b1};
  integer ini=0; reg cal_ok=0; always @(posedge uclk) if(!ur[1]) begin ini<=0; cal_ok<=0; end else if(ini<2000) ini<=ini+1; else cal_ok<=1;
  reg i1=0; always @(posedge clk or negedge rst_n) if(!rst_n) begin i1<=0; init_done<=0; end else begin i1<=cal_ok; init_done<=i1; end
  wire gv,gw; wire [17:0] ga; wire [255:0] gd; wire [31:0] gm; wire [1:0] prv,pre_; wire [255:0] prd;
  cpu_port #(.AVANCE(`AVANCE)) c(.clk(clk),.rst_n(rst_n),.pret(init_done),.req(req),.req_we(req_we),.req_addr(req_addr),.req_wdata(req_wdata),.busy(busy),.rdata(rdata),.req_ln(req_ln),
    .ln_we(ln_we),.ln_n(ln_n),.ln_data(ln_data),.ln_fin(ln_fin),.uclk(uclk),.urst_n(ur[1]),.q_v(gv),.q_we(gw),.q_a(ga),.q_d(gd),.q_m(gm),.q_re(pre_[0]),.r_v(prv[0]),.r_d(prd));
  // charge du GPU simulee : GPUR = rafales de 8 paquets, une toutes les GPUR periodes (0 = aucune)
  reg xv=0; reg [17:0] xa=0; integer xn=0, xk=0; always @(posedge uclk) if(!cal_ok) xv<=0; else begin xn<=xn+1; if(xv && pre_[1]) begin xa<=xa+1; xk<=xk-1; if(xk==1) xv<=0; end else if(`GPUR!=0 && !xv && xn>=`GPUR) begin xn<=0; xv<=1; xk<=8; xa<=$random; end end
  wire rc, rd_, ce, we_; wire [2:0] cmd; wire [28:0] ad; wire [255:0] wd; wire [31:0] wm; reg [255:0] rd=0; reg rv=0;
  mem_arb ar(.uclk(uclk),.urst_n(ur[1]),.pret(cal_ok),.p_v({xv,gv}),.p_we({1'b0,gw}),.p_a({1'b1,xa,1'b0,ga}),.p_d({256'd0,gd}),.p_m({32'd0,gm}),.p_re(pre_),
    .p_rv(prv),.p_rd(prd),.cmd_ready(rc),.wr_data_rdy(rd_),.cmd(cmd),.cmd_en(ce),.addr(ad),.wr_data(wd),.wr_data_en(we_),.wr_data_mask(wm),.rd_data(rd),.rd_data_valid(rv));
  integer cyc=0, libre=0, ref_=0, cc, x; reg [15:0] lo [0:7]; reg [7:0] ouv=0; reg [255:0] fd [0:1023]; integer ft [0:1023]; reg [9:0] fw=0, fr=0;
  assign rc = cal_ok && (libre-cyc < `QIP); assign rd_ = rc; wire [18:0] b = {ad[18:10], ad[27:25], ad[9:3]}; integer j; reg [20:0] w; reg [255:0] t; reg [31:0] v;
  always @(posedge uclk) begin cyc=cyc+1; rv<=0; if(cal_ok) begin
      ref_=ref_+1; if(ref_>=780) begin ref_=0; if(libre<cyc) libre=cyc; libre=libre+`TREF; ouv=0; end
      if(ce & rc) begin cc=(libre>cyc)?libre:cyc; x=(ouv[ad[27:25]] && lo[ad[27:25]]==ad[24:10])?1:`LIGN; ouv[ad[27:25]]=1; lo[ad[27:25]]=ad[24:10]; libre=cc+x; t=0;
        if(!b[18]) for(j=0;j<8;j=j+1) begin w={b[17:0],j[2:0]}; v=chip.mem[{w[9:8],w[20:10],w[7:0]}];
           if(cmd==3'd0) begin if(!wm[j*4]) v[15:0]=wd[j*32+:16]; if(!wm[j*4+2]) v[31:16]=wd[j*32+16+:16]; if(wm[j*4+:4]!=4'hF) chip.mem[{w[9:8],w[20:10],w[7:0]}]=v; end else t[j*32+:32]=v; end
        if(cmd!=3'd0) begin fd[fw]=t; ft[fw]=libre+`LATL; fw=fw+1; end end
      if(fr!=fw && ft[fr]<=cyc) begin rv<=1; rd<=fd[fr]; fr=fr+1; end end end
  // mesure : duree de busy par type
  integer nl=0,sl=0,xl=0,ne=0,se=0,nr=0,sr=0,tm=0; reg [1:0] ty=0; reg bq=0; 
  always @(posedge clk) begin bq<=busy; if(req) begin tm=0; ty=req_we?2:req_ln?0:1; end else if(busy) tm=tm+1; if(bq&&!busy) begin if(ty==0) begin nl=nl+1; sl=sl+tm; if(tm>xl) xl=tm; end else if(ty==2) begin ne=ne+1; se=se+tm; end else begin nr=nr+1; sr=sr+tm; end end end
  final $display("BILAN CPU : %0d lignes, moyenne %0d.%0d cycles (max %0d) ; %0d ecritures %0d.%0d ; %0d lectures simples %0d.%0d",nl,nl?sl/nl:0,nl?(sl*10/nl)%10:0,xl,ne,ne?se/ne:0,ne?(se*10/ne)%10:0,nr,nr?sr/nr:0,nr?(sr*10/nr)%10:0);
  mon mo(.clk(clk),.init(init_done),.req(req));
endmodule
