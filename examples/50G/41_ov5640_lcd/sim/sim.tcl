if {[file exists work]} {
  file delete -force work  
}
vlib work
vmap work work


vlib work
vlog -sv -work work -mfcu -incr -f ./sim_file_list.f

vsim -voptargs="+acc" work.tb_ov5640_dri



