file delete -force work
vlib work
vlog -f file_list_2lane.f
vsim -voptargs="+acc" -suppress 3486,3680,3781  -c pgr_mipi_csi_rx_top_2lane_tb -L work

