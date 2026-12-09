# PGL50G USB Full Speed receive-only test

V0.2: experimental 50 MHz fractional-phase recovery, SYNC, NRZI, bit
unstuffing, PID complement check and EOP recognition. No PLL or USB TX.
V0.1 reset/edge counters and UART have passed hardware bring-up.

## Wiring

Unchanged: J14-19 A4 D+, J14-20 B4 D-, J14-4 GND, J14-3 verified
3.3 V via 1.5 kOhm to D+. J27 selects Bank0. Both USB pins input-only.
No USB VBUS 5 V to GPIO. Use separate board power, short wiring and a
spare hub. Fixed pull-up for powered bench use only; not compliant PHY.

## Build / download

Same PDS project and impl.tcl as V0.1. Use existing command-line flow
and CRAM-only SVF (see docs/PGL50G_OpenOCD_JTAG_Flash_2026-12-07.md).
UART 115200 8N1; reconnect D+ pull-up after starting serial capture.

## Logs

```
DP=1 DM=0 RESET=00000004 EDGE=00019FE1 SYNC=00000000 BAD=00000000 DROP=00000000
RX LEN=03 2D 00 10 -- -- -- -- -- -- -- -- -- -- -- -- --
```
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
packet test bytes are synthetic (CRC not checked). V0.2 not yet compiled
in PDS, simulated or tested on hardware.
