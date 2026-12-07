onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -expand -label sim:/tb_pll_test/u_pll_test/Group1 -group {Region: sim:/tb_pll_test/u_pll_test} /tb_pll_test/u_pll_test/sys_rst_n
add wave -noupdate -expand -label sim:/tb_pll_test/u_pll_test/Group1 -group {Region: sim:/tb_pll_test/u_pll_test} /tb_pll_test/u_pll_test/sys_clk
add wave -noupdate -expand -label sim:/tb_pll_test/u_pll_test/Group1 -group {Region: sim:/tb_pll_test/u_pll_test} /tb_pll_test/u_pll_test/pll_lock
add wave -noupdate -expand -label sim:/tb_pll_test/u_pll_test/Group1 -group {Region: sim:/tb_pll_test/u_pll_test} /tb_pll_test/u_pll_test/clk_100m
add wave -noupdate -expand -label sim:/tb_pll_test/u_pll_test/Group1 -group {Region: sim:/tb_pll_test/u_pll_test} /tb_pll_test/u_pll_test/clk_100m_180deg
add wave -noupdate -expand -label sim:/tb_pll_test/u_pll_test/Group1 -group {Region: sim:/tb_pll_test/u_pll_test} /tb_pll_test/u_pll_test/clk_50m
add wave -noupdate -expand -label sim:/tb_pll_test/u_pll_test/Group1 -group {Region: sim:/tb_pll_test/u_pll_test} /tb_pll_test/u_pll_test/clk_25m
add wave -noupdate -expand -label sim:/tb_pll_test/u_pll_test/Group1 -group {Region: sim:/tb_pll_test/u_pll_test} /tb_pll_test/u_pll_test/clk_25m_75duty
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {398333300 fs} 0}
quietly wave cursor active 1
configure wave -namecolwidth 150
configure wave -valuecolwidth 100
configure wave -justifyvalue left
configure wave -signalnamewidth 1
configure wave -snapdistance 10
configure wave -datasetprefix 0
configure wave -rowmargin 4
configure wave -childrowmargin 2
configure wave -gridoffset 0
configure wave -gridperiod 1
configure wave -griddelta 40
configure wave -timeline 0
configure wave -timelineunits ns
update
WaveRestoreZoom {347322870 fs} {555134950 fs}
