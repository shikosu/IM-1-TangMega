set_device -device_version C GW5AST-LV138PG484AC1/I0
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/mega_a.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/im1_ref.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/es_ref.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/gfx_ref.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/usb_host_es.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/audio_es.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/video_gfx.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/tmds_gfx.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/sdram_gfx.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/moteur_gfx.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/tri_gfx.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/src/geo_gfx.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/syn_mega.v
add_file /private/tmp/claude-501/s/053969872706/scratchpad/agents/4_liaison_es/syn/a_dir/c.sdc
set_option -top_module syn_mega
set_option -verilog_std v2001
set_option -output_base_name e
set_option -gen_text_timing_rpt 1
set_option -use_sspi_as_gpio 1
set_option -use_cpu_as_gpio 1
set_option -place_option 1
set_option -route_option 1
run all
