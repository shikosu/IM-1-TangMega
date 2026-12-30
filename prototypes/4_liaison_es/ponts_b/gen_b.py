import re
# --- CPU
s=open('im1_ref.v').read()
s=s.replace("""    input  wire        bus_rdy_n_gfx,
    output wire       halted
);
    // ======================= CPU""","""    input  wire        bus_rdy_n_gfx,
    output wire b_es_we, b_es_re, output wire [7:0] b_es_a, output wire [15:0] b_es_d, input wire [15:0] b_es_q,
    output wire b_wv, output wire [15:0] b_wa, b_wd, input wire b_wr, output wire b_rv, output wire [15:0] b_ra, input wire b_rd, input wire [15:0] b_rq,
    output wire       halted
);
    // ======================= CPU""",1)
i=s.index("    im1r_bridge #(.RX_NEG(BUS_RX_NEG)) u_bridge ("); j=s.index("    );\n",i)+7
s=s[:i]+"""    im1m_pont_es #(.GARDE(`GARDE)) u_bridge (
        .clk(clk_pix), .rst_n(rst_pix_n), .start_rd(d_re & io_remote), .start_wr(d_we & io_remote),
        .addr(d_addr[7:0]), .wdata(d_wdata), .stall(br_stall), .rdata(br_rdata), .rfail(br_rfail), .stat(br_stat),
        .reg_we(b_es_we), .reg_re(b_es_re), .reg_addr(b_es_a), .reg_wdata(b_es_d), .reg_rdata(b_es_q), .rdy_n(bus_rdy_n_es));
    assign br_on_bus = 0; assign br_we = 0; assign br_ad_oe = 0; assign br_ad_o = 0; assign bus_req_es = 0;
"""+s[j:]
i=s.index("        im1r_gbridge #(.RX_NEG(BUS_RX_NEG)) u_gbridge ("); j=s.index("        );\n",i)+11
s=s[:i]+"""        im1m_pont_gfx u_gbridge (
            .clk(clk_pix), .rst_n(rst_pix_n), .start_rd(d_re & (gfx_rd | attr_rem)), .start_wr(d_we & gfx_wr),
            .addr(d_addr), .wdata(d_wdata), .stall(gb_stall), .rdata(gb_rdata), .rfail(), .stat(gb_stat),
            .wr_valid(b_wv), .wr_addr(b_wa), .wr_data(b_wd), .wr_ready(b_wr), .rd_valid(b_rv), .rd_addr(b_ra), .rd_done(b_rd), .rd_data(b_rq),
            .rdy_n(bus_rdy_n_gfx));
        assign gb_on_bus = 0; assign bus_req_gfx = 0; assign gb_we = 0; assign gb_ad_o = 0; assign gb_ad_oe = 0;
"""+s[j:]
open('b/im1_ref.v','w').write(s)
# --- E/S
e=open('es/es_ref.v').read()
i=e.index("module im1es_core"); h=e.index("    output wire        pa_en",i)
e=e[:h]+"    input wire b_we, b_re, input wire [7:0] b_a, input wire [15:0] b_d, output wire [15:0] b_q,\n"+e[h:]
i=e.index("    im1es_link u_link (",i); j=e.index("    );\n",i)+7
e=e[:i]+"""    assign reg_we = b_we; assign reg_re = b_re; assign reg_addr = b_a; assign reg_wdata = b_d; assign b_q = reg_rdata; assign act = b_we | b_re;
    reg [15:0] nk; always @(posedge clk or negedge rst_n) if (!rst_n) nk <= 0; else if (act) nk <= nk + 1;
    assign n_ok = nk + act; assign n_err = 0; assign ad_o = 0; assign ad_oe = 0; assign ack_o = 0;
"""+e[j:]
open('b/es_ref.v','w').write(e)
# --- GPU
g=open('gfx/gfx_ref.v').read()
i=g.index("module im1gfx_core"); h=g.index("    input  wire        clk_core,\n",i)
g=g[:h]+"    input wire b_wv, input wire [15:0] b_wa, b_wd, output wire b_wr, input wire b_rv, input wire [15:0] b_ra, output wire b_rd, output wire [15:0] b_rq,\n"+g[h:]
i=g.index("    im1gfx_link u_link (",i); j=g.index("    );\n",i)+7
g=g[:i]+"""    assign l_wr_valid = b_wv; assign l_wr_addr = b_wa; assign l_wr_data = b_wd; assign b_wr = l_wr_ready;
    assign l_rd_valid = b_rv; assign l_rd_addr = b_ra; assign b_rd = l_rd_done; assign b_rq = l_rd_data;
    reg rvq; always @(posedge bus_clk) rvq <= b_rv;
    assign l_act = (b_wv & l_wr_ready) | (b_rv & ~rvq);
    reg [15:0] nk; always @(posedge bus_clk or negedge rst_b_n) if (!rst_b_n) nk <= 0; else if (l_act) nk <= nk + 1;
    assign n_ok = nk + l_act; assign n_err = 0; assign bus_ad_o = 0; assign bus_ad_oe = 0; assign bus_ack = 0;
"""+g[j:]
open('b/gfx_ref.v','w').write(g)
# --- sommet
m=open('mega_a.v').read()
m=m.replace("    // ---- coeur CPU ----","    wire bw, br; wire [7:0] ba; wire [15:0] bd, bq; wire wv, wr, rv, rd; wire [15:0] wa, wd, ra, rq;\n    // ---- coeur CPU ----")
m=m.replace(".halted(halted)\n    );",".halted(halted),\n        .b_es_we(bw), .b_es_re(br), .b_es_a(ba), .b_es_d(bd), .b_es_q(bq), .b_wv(wv), .b_wa(wa), .b_wd(wd), .b_wr(wr), .b_rv(rv), .b_ra(ra), .b_rd(rd), .b_rq(rq)\n    );")
m=m.replace(".pa_en(pa_en)\n    );",".pa_en(pa_en),\n        .b_we(bw), .b_re(br), .b_a(ba), .b_d(bd), .b_q(bq)\n    );")
m=m.replace(".pll_core_lock(lock)\n    );",".pll_core_lock(lock),\n        .b_wv(wv), .b_wa(wa), .b_wd(wd), .b_wr(wr), .b_rv(rv), .b_ra(ra), .b_rd(rd), .b_rq(rq)\n    );")
open('b/mega_b.v','w').write(m)
