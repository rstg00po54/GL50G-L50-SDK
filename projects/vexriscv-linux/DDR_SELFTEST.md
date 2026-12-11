# Stage 2: hardware DDR self-test

Run both simulation models before synthesis:
```sh
iverilog -g2012 -s tb_ddr_wb -o /tmp/pgl-ddr-wb rtl/pgl50g_ddr_wb.v sim/tb_ddr_wb.v && vvp /tmp/pgl-ddr-wb
iverilog -g2012 -s tb_ddr_bist -o /tmp/pgl-ddr-bist rtl/pgl50g_ddr_bist.v sim/tb_ddr_bist.v && vvp /tmp/pgl-ddr-bist
python3 scripts/prepare_ddr_selftest.py --out /mnt/d/pgl50g-ddr-selftest
```
Use a different output path if needed. The script refuses to overwrite existing projects.
Open the generated pgl50g_ddr_selftest.pds in PDS; compile, synthesize, map, P&R, report timing, generate bitstream. The original board IP/pins are retained; FDC hierarchy is updated for direct DDR IP instantiation. Original SDK project untouched. Use CRAM-only SVF/JTAG as in the NEORV32 project; do not flash.

LED output levels (vendor example uses active-high status):
- LED0 blinks, LED1 low: PLL/calibration not ready.
- LED0 high, LED1 low: BIST running.
- Both high: PASS.
- LED0 high, LED1 blinks: FAIL (data mismatch, native protocol error or transaction timeout).

The BIST writes 29 unique words, verifies all, applies partial-byte writes and verifies again. It exercises four lanes, every high address bit, top word, and detects sampled address aliases. It is not an exhaustive DDR test or proof of read-after-write ordering for all traffic. The test destroys contents at these DDR locations only. It does not touch flash. Assumed 256 MiB geometry; if actual board density differs, revise the top address before interpreting failure.
No PDS or hardware validation performed here. Do not treat a behavioral simulation PASS as board PASS.

## UART diagnostics
115200 8N1, TX C15 (same pin as NEORV32), independent 50 MHz clock. Repeats status every second, including failing byte offset in hex if BIST fails. The address is valid for the failing test transaction; no phase/reason is encoded. Run `iverilog -g2012 -s tb_ddr_uart -o /tmp/pgl-ddr-uart rtl/pgl50g_ddr_uart.v sim/tb_ddr_uart.v && vvp /tmp/pgl-ddr-uart` before synthesis. Generate a new project directory with `--out /mnt/d/pgl50g-ddr-uart` rather than reusing the older LED-only build.
