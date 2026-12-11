# Stage 3 — VexRiscv Linux-capable SoC / LiteX BIOS
Stage 2 board UART reports DDR BIST PASS (user observed 2026-12-11).
This stage adds CPU, caches, MMU, ROM, SRAM, UART, timer, PLIC/CLINT and external DDR.
The pinned upstream CPU has a pre-generated Wishbone netlist; no Scala build is expected.
The initial clock is the vendor 100 MHz UI clock (FDC: 50 MHz * 16 / 8).
PDS timing closure at 100 MHz is not yet established. If it fails, implement a clock-domain crossing and lower CPU clock, not simply change the BIOS clock constant.
RAM map: 0x40000000–0x4fffffff; 64 KiB BIOS ROM, 16 KiB SRAM.
No Linux image is built yet; BIOS is the next acceptance milestone. UART 115200 8N1.
Prerequisites: Python venv, git, make, RV32-capable RISC-V GCC/binutils, and the LiteX BIOS toolchain. Ensure the existing RISC-V toolchain is in PATH.
```sh
bash scripts/setup_litex.sh
build/litex-venv/bin/python scripts/generate_soc.py --out build/litex-soc
python3 scripts/prepare_linux_soc.py --soc build/litex-soc --out /mnt/d/pgl50g-linux-soc
```
Generated PDS project: /mnt/d/pgl50g-linux-soc/pgl50g_vexriscv_linux.pds.
Inspect synthesis memory inference and timing before programming. LiteX generator, PDS and hardware integration are not run-tested yet; use logs to fix version/toolchain or timing issues. BIOS will be the first CPU execution test. Linux images and device tree follow using csr.json.
