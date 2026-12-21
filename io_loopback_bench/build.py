#!/usr/bin/env python3
"""Generate an isolated PDS project using this SDK's existing PLL/project templates."""
import argparse
from pathlib import Path
import re
import xml.etree.ElementTree as ET

p = argparse.ArgumentParser()
p.add_argument("rate", type=int, choices=[50,100,150,200,250,300])
p.add_argument("destination", type=Path)
a = p.parse_args()
here = Path(__file__).resolve().parent
repo = here.parent
d = a.destination.resolve()
for sub in ("rtl", "constraints", "pds"):
    (d / sub).mkdir(parents=True, exist_ok=True)

# Existing example: 50 MHz / 2 * 24 = 600 MHz VCO.
# 250 MHz uses a 750 MHz VCO; other rates divide 600 MHz exactly.
vco = 750 if a.rate == 250 else 600
fb, od = vco // 25, vco // a.rate
assert vco % a.rate == 0
src = repo / "examples/50G/15_ip_pll/prj/ipcore/ip_pll/ip_pll.v"
pll = src.read_text(encoding="utf-8")
pll,n = re.subn(r"\bmodule\s+ip_pll\s*\(", "module io_test_pll (", pll, count=1)
assert n == 1
# Change only static clock-generation parameters in the user's local SDK copy.
for k,v in {"STATIC_RATIO0":od, "STATIC_DUTY0":od,
            "STATIC_RATIOF":fb, "STATIC_DUTYF":fb}.items():
    pll,n = re.subn(r"(\b"+k+r"\s*=\s*)\d+(\s*;)", lambda m:m[1]+str(v)+m[2], pll, count=1)
    assert n == 1, k
(d/"rtl/io_test_pll.v").write_text(pll,encoding="utf-8")
(d/"rtl/io_loopback.v").write_text((here/"io_loopback.v").read_text().replace("@RATE@",str(a.rate)),encoding="utf-8")

def pin(name,loc,volt,direction):
    std = {"1.8":"LVCMOS18", "3.3":"LVCMOS33"}[volt]
    attrs = {"PAP_IO_DIRECTION":direction, "PAP_IO_LOC":loc,
             "PAP_IO_VCCIO":volt, "PAP_IO_STANDARD":std, "PAP_IO_NONE":"TRUE"}
    if direction=="OUTPUT":
        attrs.update(PAP_IO_DRIVE="8",PAP_IO_SLEW="FAST")
    return "\n".join(f"define_attribute {{p:{name}}} {{{k}}} {{{v}}}" for k,v in attrs.items())

fdc = """create_clock -name {sys_clk} [get_ports {sys_clk}] -period {20.000} -waveform {0.000 10.000}
create_generated_clock -name {loop_clk} -source [get_ports {sys_clk}] [get_pins {u_pll/clkout0}] -master_clock [get_clocks {sys_clk}] -multiply_by {%d} -divide_by {50}
create_clock -name {jtag_tck} [get_pins {u_scan:TCK_USER}] -period {1000.000}
set_clock_groups -asynchronous -group [get_clocks {loop_clk}] -group [get_clocks {jtag_tck}]
""" % a.rate
fdc += "\n".join([pin("sys_clk","T9","1.8","INPUT"),
                   pin("tx","M3","3.3","OUTPUT"),
                   pin("rx","N2","3.3","INPUT")])+"\n"
(d/"constraints/io_loopback.fdc").write_text(fdc,encoding="utf-8")

# Preserve all PDS actions/tool settings from the already tested JTAG project.
template = repo/"jtag_user_test/pds/jtag_user_test.pds"
root=ET.fromstring(template.read_text(encoding="utf-8").replace("jtag_user_test","io_loopback"))
design=root.find(".//action[@name='design']/inputs")
assert design is not None and len(design)==1
import copy
item=copy.deepcopy(design[0])
item.set("file","../rtl/io_test_pll.v")
design.append(item)
for st in root.findall(".//state"):
    st.set("value","INVALID")
ET.ElementTree(root).write(d/"pds/io_loopback.pds",encoding="UTF-8",xml_declaration=True)
print(f"Prepared {a.rate} MHz project: {d}/pds/io_loopback.pds (VCO {vco} MHz)")
