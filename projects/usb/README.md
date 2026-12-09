# PGL50G USB Full Speed receive-only test

V0.2: experimental 50 MHz fractional-phase recovery, SYNC, NRZI, bit
unstuffing, PID complement check and EOP recognition. No PLL or USB TX.
V0.1 reset/edge counters and UART have passed hardware bring-up.
V0.2 hardware captured valid SETUP and DATA0 (GET_DESCRIPTOR) packets.
V0.2.1 adds automatic detach/attach on FPGA configuration or reset;
USB TX remains disabled. The new attach logic is not yet tested in PDS or on hardware.

## Wiring

**One-time wiring change (power off):** J14-19 A4 D+, J14-20 B4 D-,
J14-4 GND unchanged. Move only the supply end of the existing
1.5 kOhm resistor from J14-3 (3.3 V) to J14-21 (A3).
The other resistor end stays connected to D+. Do not connect A3
directly to D+ or 3.3 V. Verify J27 Bank0 at 3.3 V.
A3 drives high through the resistor when attached and is high-Z during
detach. Both USB data pins remain input-only.
No USB VBUS 5 V to GPIO. Use separate board power, short wiring and a
spare hub. Powered bench use only; not a compliant PHY or VBUS sensing
solution. Disconnect the host cable before powering down the board.

## Build / download

From WSL, run:

```sh
cd projects/usb
./download.sh
```

This builds the PDS project, generates a fresh CRAM SVF and calls Windows
OpenOCD via WSL interop. No USBIPD or SPI Flash write. Logs and generated
files are kept in a unique directory under /mnt/c/fpga. The script
stops on nonzero tool exit or missing output; it deletes only the old
generated SBIT before build. If PDS skips bitstream regeneration, use
its regenerate action before retrying. Defaults match the existing
machine; override PDS_HOME, OPENOCD_HOME, FPGA_SHARE or JTAG_KHZ as
needed. See docs/PGL50G_OpenOCD_JTAG_Flash_2026-12-07.md.
The script is not yet tested on the actual WSL machine.
UART 115200 8N1. After configuration or release of system reset, the
pull-up is enabled after one second. A reset button press should also
trigger detach/attach without replugging. Start serial capture first.
If attach fails, check A3 output/high-Z inference in PDS and use reset.

## Logs

```
ATTACH=1 DP=1 DM=0 RESET=00000004 EDGE=00019FE1 SYNC=00000000 BAD=00000000 DROP=00000000
RX LEN=03 2D 00 10 -- -- -- -- -- -- -- -- -- -- -- -- --
```
ATTACH=0 means the pull-up output is high-Z; ATTACH=1 means enabled.
All numeric fields hex. SYNC counts recognized sync fields, BAD counts
post-SYNC framing/stuff/PID failures, DROP counts FIFO overflow.
RX LEN counts bytes after SYNC, including PID and any CRC bytes
(saturates at FF); first 16 bytes shown, unused positions --.
SOF packets are filtered after basic framing checks. A 16-entry queue
buffers packets before UART output. This is not a lossless bus analyzer.
2D=SETUP, C3=DATA0, 4B=DATA1, 69=IN, E1=OUT.
CRC5/CRC16 not checked in this version. The 50 MHz CDR and direct GPIO
electrical levels are experimental, not a USB conformance solution.

## Simulation

```sh
iverilog -g2012 -s usb_fs_rx_tb -o /tmp/usb_rx_tb rtl/usb_reset_test.v sim/usb_fs_rx_tb.v
vvp /tmp/usb_rx_tb
```

Testbench drives nominal FS NRZI including stuffed bits and SOF filtering;
packet test bytes are synthetic (CRC not checked). V0.2 has been compiled in PDS and tested on hardware. V0.2.1 has not yet
been compiled or simulated. Test the attach module separately with:

```sh
iverilog -g2012 -s usb_attach_tb -o /tmp/usb_attach_tb rtl/usb_reset_test.v sim/usb_attach_tb.v
vvp /tmp/usb_attach_tb
```
