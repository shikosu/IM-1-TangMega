// habillage de SYNTHESE (mesure de ressources et de timing seulement : horloges prises sur des broches, aucun brochage)
module syn_mega (input clk_sys, clk_core, clk_vid, clk_usb, lock, btn_rst, btn_a, btn_b, uart_rx, sd_miso, output uart_tx, sd_sck, sd_mosi, sd_cs,
    output [2:0] led, inout usb1_dp, usb1_dm, usb2_dp, usb2_dm, output i2s_bclk, i2s_ws, i2s_din, pa_en, output reg [2:0] tm,
    output c_cke, c_cs_n, c_ras_n, c_cas_n, c_we_n, output [10:0] c_a, output [1:0] c_ba, output [3:0] c_dqm, inout [31:0] c_dq,
    output g_cke, g_cs_n, g_ras_n, g_cas_n, g_we_n, output [10:0] g_a, output [1:0] g_ba, output [3:0] g_dqm, inout [31:0] g_dq);
    wire [31:0] co, go; wire coe, goe, o1, o2, p1, m1, p2, m2; wire [9:0] r, g, b; wire [5:0] l0, l1, l2; wire h;
    assign c_dq = coe ? co : 32'bz; assign g_dq = goe ? go : 32'bz;
    assign usb1_dp = o1 ? p1 : 1'bz; assign usb1_dm = o1 ? m1 : 1'bz; assign usb2_dp = o2 ? p2 : 1'bz; assign usb2_dm = o2 ? m2 : 1'bz;
    reg [9:0] r1, g1, b1; always @(posedge clk_vid) begin r1 <= r; g1 <= g; b1 <= b; tm <= {^r1, ^g1, ^b1}; end
    assign led = {^l0 ^ h, ^l1, ^l2};
    im1_mega_a #(.BUS_INV(0), .RX_NEG(0), .MONITOR_HEX("/private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/essai_a/monitor_uart.hex"), .EXT_HEX("/private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/essai_a/monitor_ext.hex"), .FONT_HEX("/private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/essai_a/font_ref.hex")) u (.clk_sys(clk_sys), .clk_core(clk_core), .clk_vid(clk_vid), .clk_usb(clk_usb), .lock(lock), .btn_rst(btn_rst), .btn_a(btn_a), .btn_b(btn_b),
        .leds_cpu(l0), .leds_es(l1), .leds_gfx(l2), .uart_tx(uart_tx), .uart_rx(uart_rx), .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_cs(sd_cs), .sd_miso(sd_miso),
        .usb1_dp_i(usb1_dp), .usb1_dm_i(usb1_dm), .usb2_dp_i(usb2_dp), .usb2_dm_i(usb2_dm), .usb1_dp_o(p1), .usb1_dm_o(m1), .usb1_oe(o1), .usb2_dp_o(p2), .usb2_dm_o(m2), .usb2_oe(o2),
        .i2s_bclk(i2s_bclk), .i2s_ws(i2s_ws), .i2s_din(i2s_din), .pa_en(pa_en), .tmds_r(r), .tmds_g(g), .tmds_b(b),
        .c_cke(c_cke), .c_cs_n(c_cs_n), .c_ras_n(c_ras_n), .c_cas_n(c_cas_n), .c_we_n(c_we_n), .c_a(c_a), .c_ba(c_ba), .c_dqm(c_dqm), .c_dq_i(c_dq), .c_dq_o(co), .c_dq_oe(coe),
        .g_cke(g_cke), .g_cs_n(g_cs_n), .g_ras_n(g_ras_n), .g_cas_n(g_cas_n), .g_we_n(g_we_n), .g_a(g_a), .g_ba(g_ba), .g_dqm(g_dqm), .g_dq_i(g_dq), .g_dq_o(go), .g_dq_oe(goe), .halted(h));
endmodule
