# PGL50G USB Full Speed receive-only test

First stage of a self-designed USB PHY / controller / BootROM. No USB transmit, no protocol decoder, no enumeration yet.

## Wiring (2025 L50 baseboard V1.0)

- J14-19 A4 = D+; J14-20 B4 = D-; J14-4 = GND.
- J14-3 = Bank0 VCCO, verified 3.3 V only; connect to D+ via 1.5 kOhm.
- J27 controls Bank0; only change with power off, and ensure other peripherals tolerate the voltage.
- VBUS 5 V must not connect to GPIO. Use separate board power and a spare USB hub. Fixed pull-up is for bench testing only; do not leave attached to an unpowered host. Series matching and VBUS sensing are omitted for initial experiment, not a compliant PHY.
- Both data pins are input-only, no internal pull-up.
- T9 clock 50 MHz, T4 active-low reset, C15 UART TX, C8 LED. Clock/reset electrical constraints follow existing NEORV32 project. UART 115200 8N1.

## Build

Open pds/usb_reset_test.pds with PDS or use the same command-line project loading flow as projects/neorv32, with pds/impl.tcl. Inspect constraint and timing reports; use CRAM-only download, NOT flash. See docs/PGL50G_OpenOCD_JTAG_Flash_2026-12-07.md section 3.

## Test

UART snapshot approximately twice a second:
```
DP=1 DM=0 RESET=00000000 EDGE=00000000
DP=1 DM=0 RESET=00000001 EDGE=00000023
```
Counters hexadecimal. RESET increments once after observing FS idle J then at least 1 ms of continuous SE0 (heuristic, not a formal USB reset qualification); EDGE counts sampled line-state changes, not exact transitions or bits. LED is intended active-low when any reset is recorded. After configuration, reconnect the D+ pull-up if the host has already stopped enumerating; no need to unplug the cable. Windows code 43 is expected because no packets are transmitted.

Status: initial RTL, not compiled in PDS or tested on hardware. No USB protocol claims.
