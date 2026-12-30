module ens(input clk, input key1_F4, input si, output reg so, output led_V13,
  output [14:0] ddr_addr, output [2:0] ddr_bank, output ddr_cs, ddr_ras, ddr_cas, ddr_we, ddr_ck, ddr_ck_n, ddr_cke, ddr_odt, ddr_reset_n, output [3:0] ddr_dm, inout [31:0] ddr_dq, inout [3:0] ddr_dqs, ddr_dqs_n);
  wire memory_clk, pll_lock, pll_stop, clk_core, clk_pix, u, cal, ddr_rst; 
  Gowin_PLL Gowin_PLL_inst(.lock(pll_lock),.clkout0(clk_core),.clkout1(clk_pix),.clkout2(memory_clk),.clkin(clk),.init_clk(clk),.reset(1'b0),.enclk0(1'b1),.enclk1(1'b1),.enclk2(pll_stop));
  reg [2:0] r1=0,r2=0; wire rc=r1[2], rp=r2[2]; always @(posedge clk_core) r1<={r1[1:0],pll_lock}; always @(posedge clk_pix) r2<={r2[1:0],pll_lock};
  reg [1:0] ur=0; always @(posedge u or posedge ddr_rst) if(ddr_rst) ur<=0; else ur<={ur[0],1'b1};
  reg [1:0] pc=0,pp=0; always @(posedge clk_core) pc<={pc[0],cal}; always @(posedge clk_pix) pp<={pp[0],cal};
  // stimulus : grands registres a decalage (gardes par la sortie so)
  reg [263:0] sg; reg [42:0] sc; wire [3:0] ack,wq,rv; wire [31:0] rd; wire bs,lwe,lf; wire [1:0] ln; wire [31:0] ld; wire [15:0] rdt; reg [31:0] xg, xc;
  always @(posedge clk_core) begin sg<={sg[262:0],si^ack[0]^wq[2]}; xg<= (|rv) ? rd ^ {xg[30:0],rv[1]^rv[2]} : xg; end
  always @(posedge clk_pix) begin sc<={sc[41:0],si^bs}; xc<= lwe ? ld ^ {xc[30:0],lf^ln[0]^ln[1]} : {xc[30:0],xc[31]^rdt[0]^rdt[7]^(^rdt[15:8])}; end
  always @(posedge clk) so <= xg[31]^xc[31]; assign led_V13 = ~cal;
  wire [1:0] pv,pw,pr,prv; wire [35:0] pa; wire [511:0] pd; wire [63:0] pm; wire [255:0] prd;
  gpu_port #(.QL(4),.RL(6),.PIPE(1)) g(.clk(clk_core),.rst_n(rc),.pret(pc[1]),.c_req(sg[3:0]),.c_we({sg[7:5],1'b0}),.c_addr(sg[91:8]),.c_len(sg[127:92]),.c_ack(ack),.c_wreq(wq),
    .c_wdata(sg[255:128]),.c_wmask(sg[263:256]),.c_rvalid(rv),.c_rdata(rd),.uclk(u),.urst_n(ur[1]),.q_v(pv[1]),.q_we(pw[1]),.q_a(pa[35:18]),.q_d(pd[511:256]),.q_m(pm[63:32]),.q_re(pr[1]),.r_v(prv[1]),.r_d(prd));
  cpu_port #(.AVANCE(1)) c(.clk(clk_pix),.rst_n(rp),.pret(pp[1]),.req(sc[0]),.req_we(sc[1]),.req_addr(sc[23:2]),.req_wdata(sc[39:24]),.busy(bs),.rdata(rdt),.req_ln(sc[40]),.ln_we(lwe),.ln_n(ln),.ln_data(ld),.ln_fin(lf),
    .uclk(u),.urst_n(ur[1]),.q_v(pv[0]),.q_we(pw[0]),.q_a(pa[17:0]),.q_d(pd[255:0]),.q_m(pm[31:0]),.q_re(pr[0]),.r_v(prv[0]),.r_d(prd));
  wire crd,wrd,ce,we; wire [2:0] cmd; wire [28:0] ad; wire [255:0] wd,rdd; wire [31:0] wm; wire rvi;
  mem_arb a(.uclk(u),.urst_n(ur[1]),.pret(cal),.p_v(pv),.p_we(pw),.p_a({1'b1,pa[35:18],1'b0,pa[17:0]}),.p_d(pd),.p_m(pm),.p_re(pr),.p_rv(prv),.p_rd(prd),
    .cmd_ready(crd),.wr_data_rdy(wrd),.cmd(cmd),.cmd_en(ce),.addr(ad),.wr_data(wd),.wr_data_en(we),.wr_data_mask(wm),.rd_data(rdd),.rd_data_valid(rvi));
  DDR3_Memory_Interface_Top u_ddr3(.memory_clk(memory_clk),.pll_stop(pll_stop),.clk(clk),.rst_n(1'b1),.cmd_ready(crd),.cmd(cmd),.cmd_en(ce),.addr(ad),.wr_data_rdy(wrd),.wr_data(wd),.wr_data_en(we),
   .wr_data_end(we),.wr_data_mask(wm),.rd_data(rdd),.rd_data_valid(rvi),.rd_data_end(),.sr_req(1'b0),.ref_req(1'b0),.sr_ack(),.ref_ack(),.init_calib_complete(cal),.clk_out(u),.pll_lock(pll_lock),.burst(1'b0),.ddr_rst(ddr_rst),
   .O_ddr_addr(ddr_addr),.O_ddr_ba(ddr_bank),.O_ddr_cs_n(ddr_cs),.O_ddr_ras_n(ddr_ras),.O_ddr_cas_n(ddr_cas),.O_ddr_we_n(ddr_we),.O_ddr_clk(ddr_ck),.O_ddr_clk_n(ddr_ck_n),.O_ddr_cke(ddr_cke),.O_ddr_odt(ddr_odt),
   .O_ddr_reset_n(ddr_reset_n),.O_ddr_dqm(ddr_dm),.IO_ddr_dq(ddr_dq),.IO_ddr_dqs(ddr_dqs),.IO_ddr_dqs_n(ddr_dqs_n));
endmodule
