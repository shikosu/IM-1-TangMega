// SIMULATION : mega_coeur + horloges + modele de l'IP DDR3 + tirages USB. Les bancs branchent leurs appareils sur les ports.
`timescale 1ns/1ps
module mega_sys #(parameter HEX = "monitor_uart.hex", parameter integer MST = 300, PETIT = 1, AUTO = 64) (
    output uart_tx, input uart_rx, inout usb1_dp, usb1_dm, usb2_dp, usb2_dm, output sd_sck, sd_mosi, sd_cs, input sd_miso, input btn_rst, output i2s_bclk, i2s_ws, i2s_din, pa_en, output clk, halted);
    reg ck = 0, clk_core = 0, clk_vid = 0, clk_usb = 0, ok_n = 0, uclk = 0; assign clk = ck;
    always #19.8413 ck = ~ck; always #6.7340 clk_core = ~clk_core; initial begin #2.1; forever #6.7340 clk_vid = ~clk_vid; end
    always #10.41667 clk_usb = ~clk_usb; initial begin #3.3; forever #5 uclk = ~uclk; end initial begin #1 ok_n = 0; #1000 ok_n = 1; end
    wire p1, m1, o1, p2, m2, o2; assign usb1_dp = o1 ? p1 : 1'bz; assign usb1_dm = o1 ? m1 : 1'bz; assign usb2_dp = o2 ? p2 : 1'bz; assign usb2_dm = o2 ? m2 : 1'bz;
    assign (weak0, highz1) usb1_dp = 1'b0; assign (weak0, highz1) usb1_dm = 1'b0; assign (weak0, highz1) usb2_dp = 1'b0; assign (weak0, highz1) usb2_dm = 1'b0;
    wire calib, cr, wr, ce, we, rv; wire [2:0] cmd; wire [28:0] ad; wire [255:0] wd, rd; wire [31:0] wm;
    mega_coeur #(.MONITOR_HEX(HEX), .SIM_PETIT(PETIT), .SELFTEST_WORDS(AUTO), .USB_MS_TICKS(MST), .USB_POLL_MS(2), .REBOND(4)) m (.clk_sys(ck), .clk_core(clk_core), .clk_vid(clk_vid), .clk_usb(clk_usb), .ok_n(ok_n),
        .btn_rst(btn_rst), .btn_a(1'b0), .btn_b(1'b0), .leds(), .leds_cpu(), .leds_gfx(), .halted(halted), .ddr_ok(), .uart_tx(uart_tx), .uart_rx(uart_rx),
        .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_cs(sd_cs), .sd_miso(sd_miso), .usb1_dp_i(usb1_dp), .usb1_dm_i(usb1_dm), .usb2_dp_i(usb2_dp), .usb2_dm_i(usb2_dm),
        .usb1_dp_o(p1), .usb1_dm_o(m1), .usb1_oe(o1), .usb2_dp_o(p2), .usb2_dm_o(m2), .usb2_oe(o2), .i2s_bclk(i2s_bclk), .i2s_ws(i2s_ws), .i2s_din(i2s_din), .pa_en(pa_en), .tmds_r(), .tmds_g(), .tmds_b(),
        .uclk(uclk), .calib(calib), .cmd_ready(cr), .wr_data_rdy(wr), .cmd(cmd), .cmd_en(ce), .addr(ad), .wr_data(wd), .wr_data_en(we), .wr_data_mask(wm), .rd_data(rd), .rd_data_valid(rv));
    ip_modele ip (.uclk(uclk), .rst_n(ok_n), .cmd_ready(cr), .cmd(cmd), .cmd_en(ce), .addr(ad), .wr_data_rdy(wr), .wr_data(wd), .wr_data_en(we), .wr_data_mask(wm), .rd_data(rd), .rd_data_valid(rv), .calib(calib));
endmodule
