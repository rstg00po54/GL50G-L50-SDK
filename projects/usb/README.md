# PGL50G USB Full Speed experiment

V0.2: experimental 50 MHz fractional-phase recovery, SYNC, NRZI, bit
unstuffing, PID complement check and EOP recognition. No PLL or USB TX.
V0.1 reset/edge counters and UART have passed hardware bring-up.
V0.2 hardware captured valid SETUP and DATA0 (GET_DESCRIPTOR) packets.
V0.2.1 adds automatic detach/attach on FPGA configuration or reset;
USB TX remains disabled. The new attach logic is not yet tested in PDS or on hardware.

V0.2.1 automatic reconnect and V0.3 SETUP ACK passed hardware tests.
V0.4 adds a generic packet serializer and address-zero EP0 device descriptor
read, host ACK confirmation, and OUT/DATA1 status ACK. V0.5 adds SET_ADDRESS: a zero-length DATA1 is returned at the old address,
and the new address is committed only on host ACK. Bus reset restores
address zero. V0.6 adds a 32-byte self-powered configuration, one vendor-specific
interface and Bulk OUT 01 / IN 81 (64-byte MPS). SET_CONFIGURATION commits
only on host ACK. Standard GET_CONFIGURATION, GET_STATUS, GET/SET_INTERFACE
and unsupported request STALL are supported. Bulk endpoints NAK until a
backend is implemented; no payload accepted or discarded as successful. VID/PID 1209:0001 is a bench placeholder only.
V0.4 descriptor reads, host ACK and status ACK passed hardware tests.
V0.5 SET_ADDRESS passed hardware testing. V0.6 not yet simulated or
compiled/tested on hardware. Windows driver binding is separate from USB enumeration.

## Wiring

**One-time wiring change (power off):** J14-19 A4 D+, J14-20 B4 D-,
J14-4 GND unchanged. Move only the supply end of the existing
1.5 kOhm resistor from J14-3 (3.3 V) to J14-21 (A3).
The other resistor end stays connected to D+. Do not connect A3
directly to D+ or 3.3 V. Verify J27 Bank0 at 3.3 V.
A3 drives high through the resistor when attached and is high-Z during
detach. V0.3 makes D+/D- bidirectional. 22–33 ohm series resistors near the
FPGA are recommended before TX testing. Connect the 1.5k pull-up to
D+ on the cable side. Direct wiring without series resistors risks
overshoot/contention and hardware damage. Use a spare hub for bench
experiments; no compliance or electrical safety guarantee.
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
stops on nonzero tool exit or missing output. Every run uses a fresh
Linux-side /tmp/pgl-usb-build.* directory with working-tree RTL and
constraints and the PDS template from Git HEAD. It never reuses old
PDS databases or modifies the tracked project file. The clean build
workspace is kept for diagnosis and reports. Defaults match the existing
machine; override PDS_HOME, OPENOCD_HOME, FPGA_SHARE or JTAG_KHZ as
needed. See docs/PGL50G_OpenOCD_JTAG_Flash_2026-12-07.md.
The clean build/download script passed V0.3 hardware testing.
UART 115200 8N1. After configuration or release of system reset, the
pull-up is enabled after one second. A reset button press should also
trigger detach/attach without replugging. Start serial capture first.
If attach fails, check A3 output/high-Z inference in PDS and use reset.

## Logs

```
V07 ATTACH=1 DP=1 DM=0 RESET=00000004 EDGE=00019FE1 SYNC=00000000 BAD=00000000 DROP=00000000 ACK=00000000 CRCERR=00000000 DESC=00000000 HOSTACK=00000000 STATUS=00000000 ADDR=00 SETADDR=00000000 CFG=00 SETCFG=00000000
RX LEN=03 2D 00 10 -- -- -- -- -- -- -- -- -- -- -- -- --
```
V07 identifies the WinUSB descriptor build. ATTACH=0 means the pull-up output is high-Z; ATTACH=1 means enabled.
All numeric fields hex. SYNC counts recognized sync fields, BAD counts
post-SYNC framing/stuff/PID failures, DROP counts FIFO overflow.
RX LEN counts bytes after SYNC, including PID and any CRC bytes
(saturates at FF); first 16 bytes shown, unused positions --.
SOF packets are filtered after basic framing checks. A 16-entry queue
buffers packets before UART output. This is not a lossless bus analyzer.
2D=SETUP, C3=DATA0, 4B=DATA1, 69=IN, E1=OUT.
ACK counts launched ACK transmissions, not host acceptance. CRCERR
counts bad SETUP token CRC or associated DATA0 CRC. A subsequent IN
(69) for address zero endpoint zero is evidence of host acceptance.
RX is muted during local TX and its synchronizer tail. DESC counts
launched descriptor packets, HOSTACK counts received host ACKs for them,
and STATUS counts launched status-stage ACKs. ACK includes SETUP and
status ACKs. Retransmitted IN sends the same DATA1 until host ACK. CRC is not yet checked
for every packet type. TX uses fractional 50 MHz timing; jitter may
exceed USB limits. The 50 MHz CDR and direct GPIO
electrical levels are experimental, not a USB conformance solution.

## Simulation

```sh
iverilog -g2012 -s usb_fs_rx_tb -o /tmp/usb_rx_tb rtl/usb_reset_test.v rtl/usb_setup_ack.v sim/usb_fs_rx_tb.v
vvp /tmp/usb_rx_tb
```

Testbench drives nominal FS NRZI including stuffed bits and SOF filtering;
packet test bytes are synthetic (CRC not checked). V0.2 has been compiled in PDS and tested on hardware. V0.2.1 and V0.3 passed hardware testing. Test the attach module separately with:

```sh
iverilog -g2012 -s usb_attach_tb -o /tmp/usb_attach_tb rtl/usb_reset_test.v rtl/usb_setup_ack.v sim/usb_attach_tb.v
vvp /tmp/usb_attach_tb
```

ACK unit test (not run yet):

```sh
iverilog -g2012 -s usb_setup_ack_tb -o /tmp/usb_ack_tb rtl/usb_setup_ack.v sim/usb_setup_ack_tb.v
vvp /tmp/usb_ack_tb
```

### UART status reporting

The first status snapshot after reset is printed, then status is checked
at the existing 500 ms interval. Only protocol state/counters, CRC errors
or UART FIFO drops trigger a new status line. DP/DM, EDGE, SYNC and BAD
are diagnostic snapshots only; SOF activity and occasional malformed SOF
will not independently trigger a line. RX packet events (excluding SOF)
are still printed individually, including genuine host retransmissions.

V0.4 EP0 sequencing test (not run yet):

```sh
iverilog -g2012 -s usb_ep0_tb -o /tmp/usb_ep0_tb rtl/usb_setup_ack.v sim/usb_ep0_tb.v
vvp /tmp/usb_ep0_tb
```

At FPGA program startup or system reset, UART emits one standalone
`========== USB V0.7 START ==========` banner before status or packet logs.
A USB bus reset does not repeat the banner. The normal change-only status
reporting is unchanged.

ADDR shows the active device address (hex), SETADDR counts committed
address changes. A bus reset clears ADDR, not the cumulative SETADDR count.
SET_ADDRESS test (not run yet):

```sh
iverilog -g2012 -s usb_address_tb -o /tmp/usb_address_tb rtl/usb_setup_ack.v sim/usb_address_tb.v
vvp /tmp/usb_address_tb
```

CFG is the active configuration (00 or 01); SETCFG counts acknowledged
configuration/interface status commits. A bus reset clears CFG.
Bulk endpoints intentionally NAK, so data transfer is not yet implemented.
Configuration sequencing test (not run yet):

```sh
iverilog -g2012 -s usb_config_tb -o /tmp/usb_config_tb rtl/usb_setup_ack.v sim/usb_config_tb.v
vvp /tmp/usb_config_tb
```

V0.6 hardware logs show successful configuration descriptor reads (9 and
32 bytes) and their status stages. No SET_CONFIGURATION observed yet.
V0.6.1 changes only UART reporting; no protocol behavior changed.

### V0.7 Windows automatic binding experiment

USB bcdUSB 2.10, bcdDevice 1.01, VID/PID unchanged. BOS (33 bytes)
advertises MS OS 2.0 descriptor set (46 bytes), vendor request C0 21,
wValue=0, wIndex=7, compatible ID WINUSB. Standard language, manufacturer
and product strings are also returned. No custom interface GUID property
yet; application discovery and Bulk backend are later work. Windows may
cache prior device information; verify actual binding and CFG=01 before
proceeding. V0.7 not yet simulated or hardware tested.

```sh
iverilog -g2012 -s usb_winusb_tb -o /tmp/usb_winusb_tb rtl/usb_setup_ack.v sim/usb_winusb_tb.v
vvp /tmp/usb_winusb_tb
```

### V0.7.1 control request trace

Only CRC-valid SETUP requests accepted by EP0 are logged, as eight raw
payload bytes in wire order (SETUP xx xx xx xx xx xx xx xx). A 64-entry
FIFO buffers requests; DROP now counts dropped SETUP log records, not
USB packets. The status line retains all existing counters and change-only
triggering. No descriptor, PHY, or protocol behavior changed.

### V0.7.2 device-level WinUSB and multi-packet EP0

V0.7.1 hardware logs confirm Windows requests BOS and MS OS 2.0, but
configuration is not selected yet. V0.7.2 replaces the function subset
with a device-level WINUSB compatible ID and DeviceInterfaceGUIDs
(REG_MULTI_SZ, {8D372D73-41DF-4B81-B62D-972E3C9B0771}). BOS advertises 162 bytes;
EP0 sends 64/64/34 bytes, DATA1/DATA0/DATA1, advances only after ACK.
MSOK counts complete MS OS descriptor data stages acknowledged by host.
bcdDevice=1.02; VID/PID unchanged. No new PHY or Bulk backend. New
RTL not yet compiled or simulated. Check Windows compatible IDs for
USB\\MS_COMP_WINUSB and driver service WinUSB if CFG remains zero.

### V0.8 single-packet Bulk loopback

V0.7.2 passed hardware enumeration and Windows automatic WinUSB binding
(DN_STARTED, CFG=01, custom interface GUID registered). V0.8 keeps the
same descriptors and 50 MHz PHY timing. EP1 OUT accepts up to 64 bytes
into a one-packet mailbox, duplicate OUT is ACKed without copying, and a
full mailbox NAKs new OUT. EP1 IN sends the mailbox unchanged, advancing
its DATA toggle and freeing the mailbox only after host ACK. Empty IN
NAKs. SET_CONFIGURATION, SET_INTERFACE and bus reset clear mailbox and
toggles. CLEAR_FEATURE(ENDPOINT_HALT) resets the addressed toggle.
BOUT/BIN count accepted OUT / acknowledged IN packets; DUP counts duplicate
OUT. UART only reports periodic changed counters, not individual bulk packets.
No streaming throughput claim: test with one write followed by one read.
RTL and Windows host test not yet run on hardware.

```sh
iverilog -g2012 -s usb_bulk_tb -o /tmp/usb_bulk_tb rtl/usb_setup_ack.v sim/usb_bulk_tb.v
vvp /tmp/usb_bulk_tb
```

### Windows loopback test

Run from WSL after FPGA download and Windows enumeration:

```sh
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(wslpath -w "$PWD/tools/loopback.ps1")" -Rounds 100
```

Uses Windows PowerShell, SetupAPI and WinUSB directly; no external driver,
Python package or USBIPD. Selects the registered custom interface GUID
and matching VID/PID. Mixed packet sizes 1/7/16/32/63/64, deterministic
random, all-FF and all-00 data. Each write is followed by an exact-length
read and byte-for-byte comparison. For fixed 64-byte packets add
`-Size 64 -Rounds 1000`. Failure reports round/byte or Win32 error. On a
failed read reset FPGA before retrying to discard stale mailbox contents.
The synchronous aggregate rate is a loopback baseline, not bus saturation.
Host test source has not been executed on Windows yet.

### V0.8.1 fault containment / diagnostic build

V0.8 hardware: enumeration and at least 11 loopback rounds succeeded
(including 64-byte FF/00 payloads); round 12 IN failed and the shared hub
required unplug/replug. Root cause remains unknown. Do not test on a
hub shared with keyboard/mouse or other important devices. Fit 22–33 ohm
series resistors near FPGA before further data testing. Direct GPIO is
not a compliant USB PHY. Digital pin readback cannot prove electrical
safety or detect all contention.

The independent guard caps continuous TX at 3300 clocks (66 us).
Four successive mismatches against the delayed pin-drive symbol also
latch a fault. FAULT=01 means watchdog, FAULT=02 means readback mismatch;
00 means neither was detected. A latched fault disables pin drive and
the D+ pull-up until board reset; no automatic reconnect. TXMAX is the
longest observed TX drive interval in 50 MHz clocks, in hex. Protocol
counters retained on latched fault. ACK association window reduced to
4 us. Guard does not fix analog issues or guarantee host protection.

Build without programming first:
```sh
BUILD_ONLY=1 ./download.sh
```
Check the generated PDS timing reports for actual clock constraints and
negative slack. No automatic timing pass is asserted. Only after wiring
protection and isolation, program and start a single delayed round:
```sh
./download.sh
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(wslpath -w "$PWD/tools/loopback.ps1")" -Rounds 1 -Size 1 -DelayMs 250
```
The tool now prints each round before I/O, stops on first error, uses a
500 ms pipe timeout, and requires at least 100 ms between rounds.
Do not rerun after a hub failure until diagnosed. Guard test:
```sh
iverilog -g2012 -s usb_tx_guard_tb -o /tmp/usb_guard_tb rtl/usb_reset_test.v sim/usb_tx_guard_tb.v
vvp /tmp/usb_guard_tb
```
Not yet synthesized, simulated or tested in hardware.

### V0.9 PLL 48 MHz timing experiment

V0.8.1 passed 11 initial loopbacks; a later run failed on OUT after
one unconfirmed IN (BOUT=20, BIN=19). Electrical root cause is unresolved.
V0.9 uses a dedicated GTP_PLL_E3, integer dividers I=5, F=96, O=20
(50 MHz reference, 960 MHz VCO, 48 MHz nominal output).
The original board's PLL example demonstrates the primitive interface;
the new ratio selection still needs validation by PDS for PGL50G.
All USB, UART and diagnostics use the 48 MHz domain, no USB data CDC.
50 MHz domain only supervises PLL reset (0.5 ms) and lock. Raw lock
gates D+/D-/pull-up, reset releases synchronously at 48 MHz, observed
loss of lock latches detach until external reset. TX is exactly four
clocks per bit; RX re-centers a modulo-four sampler on J/K edges.
UART divisor 417, attach 48M clocks, reset detection 48000 clocks,
status 24M clocks, guard 3168 clocks (66 us), ACK window 192 clocks.
TXMAX units now 1/48 MHz. I/O pin configuration unchanged.
No descriptor, Bulk buffering or endpoint semantics changed.

Build-only with USB cable disconnected:
```sh
git pull --ff-only && BUILD_ONLY=1 ./download.sh
```
Inspect PLL resource count, generated clock frequency/period (~20.833 ns)
and post-route timing. Do not assume PLL auto-derived clock constraints
are correct until report confirms. Source 50 MHz port constraint remains.
Do not run host USB tests before series resistors and isolated test hub.

Standalone RTL tests (no vendor PLL model required when selecting a
unit test top):
```sh
iverilog -g2012 -s usb_tx48_tb -o /tmp/usb_tx48 rtl/usb_setup_ack.v sim/usb_tx48_tb.v
vvp /tmp/usb_tx48
iverilog -g2012 -s usb_fs_rx_tb -o /tmp/usb_rx48 rtl/usb_reset_test.v sim/usb_fs_rx_tb.v
vvp /tmp/usb_rx48
```
New PLL/RTL not yet synthesized, simulated or tested on hardware.
