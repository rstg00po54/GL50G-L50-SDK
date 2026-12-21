# PGL50G M3 -> N2 GPIO loopback (SDR)
 
- Target: ATK-L50, Logos PGL50G -6 MBG324, Bank 3 = **3.3 V** (J28).
- M3: single-ended LVCMOS33 output, 8 mA, FAST slew; N2: LVCMOS33 input only.
- Ensure the two pins are directly joined by a short jumper, the camera and other loads/drivers are disconnected, and Bank 3 voltage really is 3.3 V. Do not drive the pair with an old configuration that sets both as outputs.
- T9 is the 50 MHz oscillator in the separate 1.8 V Bank 2.
- The loopback fixture is the entire launch/PCB/jumper/capture path, not the intrinsic datasheet I/O limit. The edge rate for an alternating SDR sequence is half the bit rate in MHz. PRBS31 includes long runs and transitions.
- Sends a PRBS31 stream and compares against a correspondingly delayed local reference at the next rising clock edge, after warmup. Checks exactly 2^30 bits; one 50 MHz test takes ~21.5 s after PLL lock.
- Status is frozen and read through JTAG at 1 MHz. JTAG speed does not limit the measured bit rate.
- Builds each frequency independently (50/100/150/200/250/300 MHz), programs **volatile CRAM only**, reads raw bit count, error count and BER. No Flash write. A configuration temporarily replaces the currently running FPGA design and may interrupt its activity.
- A zero-error result is not proof of zero BER; at 2^30 bits, zero observed errors corresponds to an approximate one-sided 95% upper bound of 2.8e-9 assuming independent errors.
- Review PDS clock setup, hold and other timing summaries; physical I/O return delay is not fully modeled by STA. PLL lock, nominal frequency calculation and the actual clock (scope/prescaler check if needed) must be verified. If a frequency fails, an adjustable capture phase, IO registers, or DDR tests are useful next steps; this implementation does not yet include those features.

## Local WSL usage
The runner uses the same already-verified local environment as jtag_user_test/ddr_native_bench.sh. It depends on PDS 2025.2 SP3, Windows OpenOCD/FT232H config, and the existing local MPSSE driver. Override environment variables PDS/OCD/HOST as necessary.

```bash
bash io_loopback_bench/run.sh 50
# Once the 50 MHz baseline is checked:
bash io_loopback_bench/run.sh all
```

Projects are created in /mnt/d/code/pgl50g/io_loopback/<rate>.XXXXXXXX; logs and measured result.json in /mnt/c/fpga/io-bench.XXXXXXXX.

Source generation and shell/Python syntax checks were run in a separate environment. PDS synthesis, timing closure and all real-hardware results remain unverified; no FPGA or FT232H is accessible in the current cloud environment.

## V1 result and V2 alignment diagnostic (2026-12-21)
 
Real V1 hardware test of M3 -> N2, LVCMOS33, 2^30 bits per rate:

| Mbps | V1 observed errors | C model extra-bit delay with exact match |
|---:|---:|---:|
| 50 | 0 | 0 |
| 100 | 536873957 | 1 |
| 150 | 536873957 | 1 |
| 200 | 536876382 | 2 |
| 250 | 536875036 | no exact match among delays 0–16 |
| 300 | 536873681 | 3 |

A V1 numerical error count matching the PRBS model is strong evidence of late
sampling, but does not prove there were no actual bit errors. The model
`prbs_v1_model.c` reproduces the deterministic V1 reference/error count for
each additional integer-bit delay (assumes the original warmup and PRBS seed).

V2 now counts 0–7 additional integer bit delays in parallel for the same
2^30 samples. It prints all eight error counts and chooses the minimum.
The reported lag is **additional** latency beyond the original next-clock
reference, not total path propagation time. Check the PDS timing summaries
and actual clock frequency; V2 synthesis and board operation are not yet
verified. V2 still uses one static PLL build per frequency. Subsequent
phase scanning or dynamic clock selection will be a separate change.
