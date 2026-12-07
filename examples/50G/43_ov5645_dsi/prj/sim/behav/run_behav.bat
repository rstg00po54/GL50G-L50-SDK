@echo off
set bin_path=E:/modeltech64_2020.4/win64
cd F:/Zeyi/PGL/L50/Code/L50/44_ov5645_dsi/prj/sim/behav
call "%bin_path%/modelsim"   -do "do {run_behav_compile.tcl};do {run_behav_simulate.tcl}" -l run_behav_simulate.log
if "%errorlevel%"=="1" goto END
if "%errorlevel%"=="0" goto SUCCESS
:END
exit 1
:SUCCESS
exit 0
