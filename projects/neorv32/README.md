# PGL50G NEORV32 UART boot experiment

Status: initial port, NOT synthesized or tested on hardware yet.

- Board: PGL50G-6 MBG324; 50 MHz T9, reset T4, RX A15, TX C15, LED C8.
- Pins and voltage standards copied from SDK examples/50G/19_uart_loopback and 10_flow_led.
- NEORV32 v1.12.8, 32 KiB IMEM, 16 KiB DMEM; UART0, GPIO, CLINT and internal bootloader enabled via official test setup.
- UART 19200 8N1; CRAM-only FPGA configuration. No external flash write.
- Full upstream snapshot may be imported with make import. No submodule; keep upstream license.
- GHDL with synthesis support (prefer recent release), native gcc/make and a bare-metal RISC-V toolchain with RV32 multilib/newlib are required.
- make prepare converts VHDL to Verilog using the upstream GHDL flow. Open pds/pgl50g_neorv32.pds in PDS 2025.2, or use its CLI with the project loaded; generated project format and inference of RAM have not been verified.
- Check RAM inference, timing, and successful bitstream generation before downloading. If conversion or PDS fails, capture logs rather than changing the CPU blindly.
- Generate CRAM SVF from the new .sbit and use the known FT232H OpenOCD method in docs/PGL50G_OpenOCD_JTAG_Flash_2026-12-07.md section 3. Do NOT use the flash/SFC flow.
- Open UART 19200 8N1, reset board, interrupt auto boot with a key. Expect bootloader prompt. Close terminal before using upload.
- make firmware RISCV_PREFIX=riscv-none-elf-
- make upload UART_TTY=/dev/ttyUSB0 RISCV_PREFIX=riscv-none-elf- (reset CPU just before upload; close other serial clients).
- Expected application: "PGL50G RISC-V: Hello World!" and LED toggling. Edit firmware/main.c and upload again; no new FPGA synthesis required.
- Acceptance: hardware configuration, bootloader prompt, two distinct application images run by UART upload. All pending board verification.
