`define TL
// Essai de LEGALITE du brochage IM-1 sur la Tang Mega 138K Dock (pas une application)
module broches(
  input clk, input [2:0] key_n, input uart_rx, output uart_tx,
  output [7:0] led_n, output ws2812,
  output sd_clk, output sd_cmd, input sd_dat0, output sd_dat3,
  output hp_bck, output hp_ws, output hp_din, output pa_en_n,
  inout usb1_dp, inout usb1_dm, inout usb2_dp, inout usb2_dm, inout usb3_dp, inout usb3_dm,
  input hdmi_hpd, inout hdmi_dir,
  output tmds_clk_p, output tmds_clk_n, output [2:0] tmds_d_p, output [2:0] tmds_d_n);
  reg [27:0] c=0; always @(posedge clk) c<=c+1'b1;
  wire pclk; CLKDIV #(.DIV_MODE("5")) d(.CLKOUT(pclk),.CALIB(1'b0),.HCLKIN(clk),.RESETN(key_n[0]));
  reg [9:0] w=10'b0000011111; always @(posedge pclk) w<={w[8:0],w[9]^c[3]};
  wire [3:0] q; genvar i;
  generate for(i=0;i<4;i=i+1) begin:g
    OSER10 s(.Q(q[i]),.D0(w[0]),.D1(w[1]),.D2(w[2]),.D3(w[3]),.D4(w[4]),.D5(w[5]),.D6(w[6]),.D7(w[7]),.D8(w[8]),.D9(w[9]),.PCLK(pclk),.FCLK(clk),.RESET(~key_n[0]));
  end endgenerate
`ifdef TL
  TLVDS_OBUF b0(.I(q[0]),.O(tmds_d_p[0]),.OB(tmds_d_n[0])); TLVDS_OBUF b1(.I(q[1]),.O(tmds_d_p[1]),.OB(tmds_d_n[1]));
  TLVDS_OBUF b2(.I(q[2]),.O(tmds_d_p[2]),.OB(tmds_d_n[2])); TLVDS_OBUF b3(.I(q[3]),.O(tmds_clk_p),.OB(tmds_clk_n));
`else
  ELVDS_OBUF b0(.I(q[0]),.O(tmds_d_p[0]),.OB(tmds_d_n[0])); ELVDS_OBUF b1(.I(q[1]),.O(tmds_d_p[1]),.OB(tmds_d_n[1]));
  ELVDS_OBUF b2(.I(q[2]),.O(tmds_d_p[2]),.OB(tmds_d_n[2])); ELVDS_OBUF b3(.I(q[3]),.O(tmds_clk_p),.OB(tmds_clk_n));
`endif
  reg [7:0] s=0; always @(posedge clk) s<={s[1:0],uart_rx,sd_dat0,hdmi_hpd,usb1_dp^usb1_dm,usb2_dp^usb2_dm,usb3_dp^usb3_dm};
  assign usb1_dp=c[27]?c[5]:1'bz, usb1_dm=c[27]?~c[5]:1'bz, usb2_dp=c[27]?c[5]:1'bz, usb2_dm=c[27]?~c[5]:1'bz, usb3_dp=c[27]?c[5]:1'bz, usb3_dm=c[27]?~c[5]:1'bz;
  assign uart_tx=s[7], led_n=~c[26:19], ws2812=c[6], sd_clk=c[7], sd_cmd=c[8], sd_dat3=c[9], hp_bck=c[4], hp_ws=c[9], hp_din=s[2], pa_en_n=~key_n[1];
  assign hdmi_dir = key_n[2] ? 1'b1 : 1'bz;
endmodule
