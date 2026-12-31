// SIMULATION (Verilator) : mega_coeur + modele de l'IP DDR3 ; les horloges et les appareils (carte SD, UART, ecran, clavier, souris) sont dans machine.cpp.
module mega_ver #(parameter integer AUTO = 65536) (
    input clk_sys, clk_core, clk_vid, clk_usb, uclk, ok_n, btn_rst, output [5:0] leds, output halted, ddr_ok, uart_tx, input uart_rx, output sd_sck, sd_mosi, sd_cs, input sd_miso,
    input usb1_dp_i, usb1_dm_i, usb2_dp_i, usb2_dm_i, output usb1_dp_o, usb1_dm_o, usb1_oe, usb2_dp_o, usb2_dm_o, usb2_oe, output i2s_bclk, i2s_ws, i2s_din, pa_en, output [9:0] tmds_r, tmds_g, tmds_b,
    output [15:0] pc, output [31:0] violations);
    wire calib, cr, wr, ce, we, rv; wire [2:0] cmd; wire [28:0] ad; wire [255:0] wd, rd; wire [31:0] wm;
    mega_coeur #(.SELFTEST_WORDS(AUTO), .REBOND(8)) m (.btn_a(1'b0), .btn_b(1'b0), .leds_cpu(), .leds_gfx(), .calib(calib), .cmd_ready(cr), .wr_data_rdy(wr), .cmd(cmd), .cmd_en(ce), .addr(ad),
        .wr_data(wd), .wr_data_en(we), .wr_data_mask(wm), .rd_data(rd), .rd_data_valid(rv), .*);
    ip_modele ip (.uclk(uclk), .rst_n(ok_n), .cmd_ready(cr), .cmd(cmd), .cmd_en(ce), .addr(ad), .wr_data_rdy(wr), .wr_data(wd), .wr_data_en(we), .wr_data_mask(wm), .rd_data(rd), .rd_data_valid(rv), .calib(calib));
    assign pc = m.u_cpu.u_cpu.pc; assign violations = ip.vio;
endmodule
