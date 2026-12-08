set_arch -family Logos -device PGL50G -speedgrade -6 -package MBG324
compile -top_module pgl50g_neorv32
synthesize -ads -selected_syn_tool_opt 2
dev_map
pnr
report_timing
gen_bit_stream
