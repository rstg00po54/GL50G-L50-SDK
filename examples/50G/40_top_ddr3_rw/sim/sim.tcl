if {[file exists work]} {
  file delete -force work  
}
vlib work
vmap work work

set LIB_DIR ./arch/vendor/pango/verilog/simulation

vlib work
vlog -sv -work work -mfcu -incr -f ./sim_file_list.f -y $LIB_DIR +libext+.v +incdir+./

vsim -voptargs="+acc" work.ddr_test_top_tb


