#!/usr/bin/env bash
# Reuses the user's proven WSL PDS, Windows OpenOCD and MPSSE workflow.
# CRAM only, does not erase or program the persistent flash.
set -euo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PDS="${PDS:-$HOME/tools/pango/pds-2025.2/PDS_2025.2-SP3-EN-ads-CentOS7.3-x64}"
OCD="${OCD:-/mnt/d/code/dap/xpack-openocd-0.12.0-7}"
HOST="${HOST:-/mnt/c/fpga/jtag-loader.TVyPLwhV}"
BASE="${BASE:-/mnt/d/code/pgl50g/io_loopback}"
MODE="${1:-50}"
if [[ "$MODE" == all ]]; then RATES=(50 100 150 200 250 300); else RATES=("$MODE"); fi
[[ -x "$PDS/bin/pds_shell" && -f "$HOST/mpsse_test.py" && -f "$OCD/bin/openocd.exe" ]] || {
 echo "Missing local PDS/OpenOCD/MPSSE (override PDS/OCD/HOST)."; exit 1;
}
mkdir -p "$BASE"
for RATE in "${RATES[@]}"; do
  DST=$(mktemp -d "$BASE/${RATE}MHz.XXXXXXXX")
  WORK=$(mktemp -d /mnt/c/fpga/io-bench.XXXXXXXX)
  python3 "$HERE/build.py" "$RATE" "$DST"
  echo "Project: $DST  Logs: $WORK"
  cd "$DST/pds"
  touch .build_start
  "$PDS/bin/pds_shell" -project "$DST/pds/io_loopback.pds" -run gen_bit_stream 2>&1 | tee "$WORK/build.log"
  if grep -q '^E:' "$WORK/build.log"; then echo BUILD_FAIL; exit 1; fi
  SBIT="$DST/pds/prj_tasks/pnr_1/generate_bitstream/io_loopback.sbit"
  test -s "$SBIT"; test "$SBIT" -nt .build_start
  cp "$SBIT" "$WORK/io_loopback.sbit"
  cat > "$WORK/gen.tcl" <<TCL
cfg_one_step_create_svf -sbit {$WORK/io_loopback.sbit} -svf_file_name {$WORK/config.svf} -svf_property 0x40C4E -jtag_chain 0x00000000 -not_create_pef TRUE
TCL
  cd "$PDS"
  ./bin/cdt_cfg_shell -file "$WORK/gen.tcl" 2>&1 | tee "$WORK/svf.log"
  test -s "$WORK/config.svf"
  WIN_CFG=$(wslpath -m "$WORK/config.svf")
  cd "$OCD"
  ./bin/openocd.exe -d2 -f pgl50g.cfg -c 'adapter speed 1000' -c 'ftdi tdo_sample_edge rising' -c 'jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899' -c init -c "if {[catch {svf {$WIN_CFG} -quiet} msg]} {echo CONFIG_FAIL; shutdown error} else {echo CONFIG_PASS; shutdown}" 2>&1 | tee "$WORK/config.log"
  grep -q CONFIG_PASS "$WORK/config.log"
  if grep -q '^Error:' "$WORK/config.log"; then exit 1; fi
  python3 - "$HOST" "$WORK" "$HERE" <<'PY'
from pathlib import Path
import sys
host, work, here = map(Path, sys.argv[1:])
s=(host/"mpsse_test.py").read_text()
marker="# Read the previously verified RAM test vectors."
assert marker in s
(work/"report.py").write_text(s.split(marker,1)[0]+"\n"+(here/"report.py").read_text())
PY
  if command -v py.exe >/dev/null 2>&1; then PY=(py.exe -3); else PY=(python.exe); fi
  "${PY[@]}" -u "$(wslpath -w "$WORK/report.py")" "$RATE" 2>&1 | tee "$WORK/test.log"
  echo "Check $WORK/build.log and PDS timing reports before treating speed as signed-off."
done
