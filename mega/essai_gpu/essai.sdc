// Horloges de l'essai GPU + DDR3. Les passages entre domaines se font par FIFO asynchrone, double bascule ou valeur arretee.
create_clock -name quartz   -period 20     [get_ports {clk50}]
create_clock -name memoire  -period 2.5    [get_nets {memory_clk}]
create_clock -name util     -period 10     [get_pins {u_ddr3/gw3_top/u_ddr_phy_top/fclkdiv/CLKOUT}]
create_clock -name clk_core -period 13.468 [get_pins {pll_core/u_pll/CLKOUT0}]
create_clock -name clk_ser  -period 2.694  [get_pins {pll_vid/u_pll/CLKOUT0}]
create_clock -name clk_pix  -period 13.468 [get_pins {u_clkdiv/CLKOUT}]
create_clock -name clk_bus  -period 39.683 [get_pins {pll_bus/u_pll/CLKOUT0}]
set_clock_groups -asynchronous -group [get_clocks {quartz}] -group [get_clocks {memoire}] -group [get_clocks {util}] -group [get_clocks {clk_core}] -group [get_clocks {clk_ser clk_pix}] -group [get_clocks {clk_bus}]
