#!/usr/bin/env python3
"""Create PDS wrapper project from generated LiteX gateware and proven DDR IP."""
import argparse,json,re,shutil,subprocess,sys
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument("--soc",required=True,type=Path)
p.add_argument("--out",required=True,type=Path)
a=p.parse_args()
root=Path(__file__).resolve().parents[1]
g=a.soc.resolve()/"gateware"
out=a.out.resolve()
m=json.loads((g/"pgl_manifest.json").read_text())
# Reuse the proven DDR project generator, in a fresh directory.
subprocess.run([sys.executable,str(root/"scripts/prepare_ddr_selftest.py"),"--out",str(out)],check=True)
mapping={"cpu_clk":"ui_clk","cpu_rst":"rst","ram_cyc":"cyc","ram_stb":"stb",
"ram_we":"we","ram_adr":"ram_adr","ram_wdata":"wd","ram_sel":"sel",
"ram_rdata":"rd","ram_ack":"ack","ram_err":"err","serial_rx":"uart_rxd","serial_tx":"uart_txd"}
if set(mapping)!=set(m["ports"]): raise RuntimeError("Unexpected SoC port set")
instance="pgl50g_litex_soc u_soc(\n"+",\n".join(
    f" .{m['ports'][k]}({v})" for k,v in mapping.items())+"\n );"
top=(root/"rtl/pgl50g_vexriscv_linux.v.in").read_text().replace("@SOC_INSTANCE@",instance)
(out/"rtl/pgl50g_vexriscv_linux.v").write_text(top)
# Copy generated ROM initialization files and gateware. Make readmem paths
# absolute so PDS action-specific working directories cannot break ROM loading.
dest=out/"soc"
dest.mkdir()
for f in g.iterdir():
    if f.is_file() and f.suffix in (".init",".mem",".hex",".dat"):
        shutil.copy2(f,dest/f.name)
for n in m["sources"]:
    f=g/n
    s=f.read_text()
    def memfile(match):
        file=Path(match.group(2))
        src=file if file.is_absolute() else g/file
        if not src.is_file(): raise RuntimeError(f"Missing ROM init: {src}")
        dst=dest/src.name
        if not dst.exists(): shutil.copy2(src,dst)
        return match.group(1)+'"'+str(dst)+'"'
    s=re.sub(r'(\$readmem[hb]\s*\(\s*)"([^"]+)"',memfile,s)
    (dest/n).write_text(s)
pds=out/"pgl50g_ddr_selftest.pds"
s=pds.read_text()
start=s.index("        (_widget wgt_my_design_src")
end=s.index("        (_widget wgt_my_ips_src",start)
files=["rtl/pgl50g_ddr_wb.v","rtl/pgl50g_vexriscv_linux.v"]+["soc/"+n for n in m["sources"]]
items=[]
for n in files:
    t=' + "pgl50g_vexriscv_linux"' if n.endswith("/pgl50g_vexriscv_linux.v") else ""
    items.append(f'                (_file "{n}"{t}\n                    (_format verilog)\n                    (_timespec "2026-12-11T00:00:00")\n                )')
s=s[:start]+"        (_widget wgt_my_design_src\n            (_input\n"+"\n".join(items)+"\n            )\n        )\n"+s[end:]
s=s.replace("pgl50g_ddr_selftest","pgl50g_vexriscv_linux")
(out/"pgl50g_vexriscv_linux.pds").write_text(s)
pds.unlink()
fdc=out/"source/ddr3_rw_pin.fdc"
rx=(root.parent/"neorv32/constraints/pgl50g_neorv32.fdc").read_text()
with fdc.open("a") as f:
    f.write("\n"+"\n".join(line for line in rx.splitlines() if "{p:uart_rxd}" in line)+"\n")
tcl=out/"impl.tcl"
tcl.write_text(tcl.read_text().replace("pgl50g_ddr_selftest","pgl50g_vexriscv_linux"))
print(out/"pgl50g_vexriscv_linux.pds")
