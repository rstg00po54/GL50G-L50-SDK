#!/usr/bin/env python3
"""Create independent PDS project using the original DDR IP and pin constraints."""
from pathlib import Path
import argparse, re, shutil
p=argparse.ArgumentParser()
p.add_argument("--out",type=Path,default=None)
args=p.parse_args()
root=Path(__file__).resolve().parents[1]
vendor=root.parents[1]/"examples/50G/40_top_ddr3_rw/prj"
out=(args.out or root/"build/ddr-selftest").resolve()
if out.exists():
    raise SystemExit(f"Output already exists: {out}; choose a new --out path")
out.mkdir(parents=True)
shutil.copytree(vendor/"ipcore",out/"ipcore")
(out/"rtl").mkdir()
for n in ("pgl50g_ddr_wb","pgl50g_ddr_bist","pgl50g_ddr_uart","pgl50g_ddr_selftest"):
    shutil.copy2(root/"rtl"/(n+".v"),out/"rtl")
(out/"source").mkdir()
fdc=(vendor/"source/ddr3_rw_pin.fdc").read_text()
fdc=fdc.replace("u_ddr3_ctrl_top.u_ddr3_ip","u_ddr3_ip")
uart_fdc=(root.parent/"neorv32/constraints/pgl50g_neorv32.fdc").read_text()
tx_constraints=[line for line in uart_fdc.splitlines() if "{p:uart_txd}" in line]
assert len(tx_constraints)==7 and "{C15}" in "\n".join(tx_constraints)
assert "{C15}" not in fdc
fdc += "\n" + "\n".join(tx_constraints) + "\n"
(out/"source/ddr3_rw_pin.fdc").write_text(fdc)
src=(vendor/"top_ddr3_rw.pds").read_text()
start=src.index("        (_widget wgt_my_design_src")
end=src.index("        (_widget wgt_my_ips_src",start)
items=[]
for n in ("pgl50g_ddr_wb","pgl50g_ddr_bist","pgl50g_ddr_uart","pgl50g_ddr_selftest"):
    top=' + "pgl50g_ddr_selftest"' if n=="pgl50g_ddr_selftest" else ""
    items.append(f'                (_file "rtl/{n}.v"{top}\n                    (_format verilog)\n                    (_timespec "2026-12-11T00:00:00")\n                )')
src=src[:start]+"        (_widget wgt_my_design_src\n            (_input\n"+"\n".join(items)+"\n            )\n        )\n"+src[end:]
# Keep the vendor IP list intact (including unused FIFO IPs) and reset task states.
src=src.replace("ddr3_rw_top","pgl50g_ddr_selftest")
src=re.sub(r'\(_gci_state \(_integer \d+\)\)', '(_gci_state (_integer 0))',src)
(out/"pgl50g_ddr_selftest.pds").write_text(src)
(out/"impl.tcl").write_text("set_arch -family Logos -device PGL50G -speedgrade -6 -package MBG324\ncompile -top_module pgl50g_ddr_selftest\nsynthesize -ads -selected_syn_tool_opt 2\ndev_map\npnr\nreport_timing\ngen_bit_stream\n")
print(out/"pgl50g_ddr_selftest.pds")
