// ddt.sdc : horloges du test DDR3
create_clock -name quartz  -period 20  -waveform {0 10}   [get_ports {clk50}]
create_clock -name memoire -period 2.5 -waveform {0 1.25} [get_nets {memory_clk}]
create_clock -name util    -period 10  -waveform {0 5}    [get_pins {u_ddr3/gw3_top/u_ddr_phy_top/fclkdiv/CLKOUT}]
// Les passages entre domaines se font par double bascule ou sur des valeurs arrêtées.
set_clock_groups -exclusive -group [get_clocks {quartz}] -group [get_clocks {memoire}] -group [get_clocks {util}]
