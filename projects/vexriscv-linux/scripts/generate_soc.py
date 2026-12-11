#!/usr/bin/env python3
"""Generate a LiteX BIOS SoC with the upstream single-core Sv32 VexRiscv-SMP."""
import argparse, json, os, shutil
from pathlib import Path
from migen import ClockDomain, Module
from litex.build.generic_platform import GenericPlatform, Pins, Subsignal
from litex.soc.integration.soc_core import SoCCore
from litex.soc.integration.soc import SoCRegion
from litex.soc.integration.builder import Builder
from litex.soc.interconnect import wishbone
from litex.soc.cores.cpu.vexriscv_smp.core import VexRiscvSMP
from litex import get_data_mod

# These are *internal* signals exported from the generated submodule.
# Physical board I/O and DDR timing are handled by the PDS wrapper.
widths={"cpu_clk":1,"cpu_rst":1,"ram_cyc":1,"ram_stb":1,"ram_we":1,
        "ram_adr":30,"ram_wdata":32,"ram_sel":4,"ram_rdata":32,"ram_ack":1,"ram_err":1}
io=[(k,0,Pins(w)) for k,w in widths.items()]
io += [("serial",0,Subsignal("tx",Pins(1)),Subsignal("rx",Pins(1)))]

class Platform(GenericPlatform):
    def __init__(self):
        super().__init__("PGL50G",io,name="pgl50g_litex_soc")
        self.export_ports={}
    def build(self,fragment,build_dir,build_name,**kwargs):
        d=Path(build_dir).resolve()
        d.mkdir(parents=True,exist_ok=True)
        cwd=Path.cwd()
        try:
            os.chdir(d)
            f=fragment.get_fragment()
            self.finalize(f)
            v=self.get_verilog(f,name=build_name)
            v.write(build_name+".v")
            names={k:v.ns.get_name(s) for k,s in self.export_ports.items()}
            sources=[build_name+".v"]
            for entry in self.sources:
                src=Path(entry[0]).resolve()
                if src.suffix not in (".v",".sv"):
                    raise RuntimeError(f"Unexpected source: {src}")
                dst=d/src.name
                if src!=dst:
                    if dst.exists() and dst.read_bytes()!=src.read_bytes():
                        raise RuntimeError(f"Source name collision: {src}")
                    shutil.copy2(src,dst)
                if dst.name not in sources: sources.append(dst.name)
            (d/"pgl_manifest.json").write_text(json.dumps({"ports":names,"sources":sources},indent=2))
            return v.ns
        finally:
            os.chdir(cwd)

class CRG(Module):
    def __init__(self,clk,rst):
        self.clock_domains.cd_sys=ClockDomain("sys")
        self.comb += [self.cd_sys.clk.eq(clk),self.cd_sys.rst.eq(rst)]

class SoC(SoCCore):
    def __init__(self,platform):
        VexRiscvSMP.cpu_count=1
        VexRiscvSMP.icache_size=4096
        VexRiscvSMP.dcache_size=4096
        VexRiscvSMP.icache_width=32
        VexRiscvSMP.dcache_width=32
        VexRiscvSMP.wishbone_memory=True
        VexRiscvSMP.generate_cluster_name()
        data=Path(get_data_mod("cpu","vexriscv_smp").data_location)
        netlist=data/(VexRiscvSMP.cluster_name+".v")
        if not netlist.is_file():
            raise RuntimeError(f"Expected pre-generated CPU netlist missing: {netlist}")
        super().__init__(platform,100_000_000,
            cpu_type="vexriscv_smp",cpu_variant="linux",bus_data_width=32,
            integrated_rom_size=0x10000,integrated_sram_size=0x4000,
            integrated_main_ram_size=0,uart_baudrate=115200,
            ident="PGL50G VexRiscv Linux bring-up",ident_version=False)
        p={k:platform.request(k) for k in widths}
        serial=platform.lookup_request("serial")
        platform.export_ports={**p,"serial_rx":serial.rx,"serial_tx":serial.tx}
        self.submodules.crg=CRG(p["cpu_clk"],p["cpu_rst"])
        self.ram_bus=ram=wishbone.Interface(data_width=32,address_width=32,addressing="word")
        self.bus.add_slave("main_ram",ram,SoCRegion(origin=0x40000000,size=0x10000000),strip_origin=True)
        self.comb += [p["ram_cyc"].eq(ram.cyc),p["ram_stb"].eq(ram.stb),
            p["ram_we"].eq(ram.we),p["ram_adr"].eq(ram.adr),
            p["ram_wdata"].eq(ram.dat_w),p["ram_sel"].eq(ram.sel),
            ram.dat_r.eq(p["ram_rdata"]),ram.ack.eq(p["ram_ack"]),ram.err.eq(p["ram_err"])]

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--out",type=Path,required=True)
    args=p.parse_args()
    out=args.out.resolve()
    soc=SoC(Platform())
    Builder(soc,output_dir=str(out),csr_json=str(out/"csr.json"),
        csr_csv=str(out/"csr.csv"),compile_gateware=False).build(run=False)
    print("Generated LiteX SoC:",out/"gateware/pgl_manifest.json")
