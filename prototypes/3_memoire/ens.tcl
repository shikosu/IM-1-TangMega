set_device -device_version C GW5AST-LV138PG484AC1/I0
set_option -verilog_std sysv2017
set_option -include_path /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_ip/ip32
add_file -type verilog /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_ip/ip32/ddr3_1_4code_hs.v
add_file -type verilog /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_ip/ip32/DDR3_TOP.v
foreach f {/private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_adapt/ens.v /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_adapt/pllm.v /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_ip/src/gowin_pll.v /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_ip/src/pll_init.v /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/gfxsim/adapt_gfx.v /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/cpusim/adapt_cpu.v} { add_file -type verilog $f }
add_file -type cst /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_adapt/ens.cst
add_file -type sdc /private/tmp/claude-501/s/053969872706/scratchpad/agents/3_memoire/syn_adapt/ens.sdc
set_option -top_module ens
set_option -output_base_name ens
set_option -timing_driven 1
set_option -place_option 2
set_option -gen_text_timing_rpt 1
set_option -use_cpu_as_gpio 1
set_option -use_sspi_as_gpio 1
run all
