# PGL50G Linux experiment — stage 1
Target: ATK-L50 / Logos PGL50G-6 MBG324, single VexRiscv-SMP RV32IMA + Sv32 MMU, 4 KiB I/D caches, M/S/U, OpenSBI -> Linux -> BusyBox.
This is the initial native DDR adapter and protocol-model test, NOT a complete SoC or bootable bitstream.

## Vendor interface evidence
Existing board example: examples/50G/40_top_ddr3_rw.
- prj/ipcore/ddr3_ip/ddr3_ip.v: 128-bit data, 16 byte strobes, 27-bit default address; AW/AR handshake, WREADY and WUSERO_LAST outputs, RVALID and RLAST outputs, no standard AXI B, WVALID or RREADY.
- rtl/ddr3_ctrl_top/aq_axi_master.v and the IP example test_wr_ctrl_v1_0.v: native address increments by 8 per 128-bit beat; the word unit is 16 bits. With 14 row, 10 column, 3 bank, x16 geometry nominal capacity is 256 MiB. Confirm address mapping and actual fitted memory on hardware.
- Use the vendor DDR clock ddrphy_clkin; avoid crossing clock domains in the first SoC. Hold CPU and bridge in reset until synchronized PLL lock and calibration completion.
- Do not use the example's sequential video-style FIFO controller as random-access CPU memory.

## Test the bridge locally
From this directory:
```sh
iverilog -g2012 -s tb_ddr_wb -o /tmp/pgl-ddr-wb rtl/pgl50g_ddr_wb.v sim/tb_ddr_wb.v
vvp /tmp/pgl-ddr-wb
```
The test uses a protocol model, not Pango encrypted IP, and does not establish DDR timing, byte-mask semantics, or physical memory integrity.

## Integration contract / next steps
Use a serialized Wishbone classic 32-bit bus for initial bring-up. Convert the CPU word address to a byte offset at the memory-map boundary; never truncate out-of-range addresses. The bridge accepts aligned words with byte strobes; only one native 128-bit beat is outstanding. Native WREADY+LAST acknowledges data acceptance, not a standard AXI write response. Confirm read-after-write ordering and partial write behavior on the actual controller before Linux. Do not add speculative/pipelined Wishbone cycles yet.
1. Run the existing official DDR3 board test and confirm calibration.
2. Integrate the adapter in a PDS top reusing vendor pin constraints and IP; hardware test walking ones, byte masks, read-after-write and distant addresses.
3. Pin and generate upstream LiteX VexRiscv-SMP single-core configuration with Wishbone memory interface (not LiteDRAM native), verify generated ports, integrate boot ROM, UART, interrupts and timer; build and test bare-metal.
4. Build matching OpenSBI, device tree, RV32 Linux and BusyBox initramfs. Do not reuse another board's DTB.
Upstream: https://github.com/litex-hub/linux-on-litex-vexriscv and https://github.com/enjoy-digital/litex.
Original NEORV32 and USB projects remain untouched.
