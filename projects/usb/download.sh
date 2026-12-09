#!/usr/bin/env bash
# Build and configure PGL50G CRAM from WSL. Never writes SPI Flash.
set -Eeuo pipefail
trap 'echo "ERROR: stage failed (line $LINENO, exit $?)" >&2' ERR

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PDS_HOME="${PDS_HOME:-$HOME/tools/pango/pds-2025.2/PDS_2025.2-SP3-EN-ads-CentOS7.3-x64}"
OPENOCD_HOME="${OPENOCD_HOME:-/mnt/d/code/dap/xpack-openocd-0.12.0-7}"
JTAG_KHZ="${JTAG_KHZ:-10000}"
SHARE="${FPGA_SHARE:-/mnt/c/fpga}"
REPO="$(git -C "$ROOT" rev-parse --show-toplevel)"
REV="$(git -C "$ROOT" rev-parse --short HEAD)"

die() { echo "ERROR: $*" >&2; exit 1; }
[[ -x "$PDS_HOME/bin/pds_shell" ]] || die "pds_shell not found: $PDS_HOME"
[[ -x "$PDS_HOME/bin/cdt_cfg_shell" ]] || die "cdt_cfg_shell not found: $PDS_HOME"
[[ -f "$OPENOCD_HOME/bin/openocd.exe" ]] || die "OpenOCD not found: $OPENOCD_HOME"
[[ -f "$OPENOCD_HOME/pango-ftdi.cfg" ]] || die "pango-ftdi.cfg not found"
[[ "$JTAG_KHZ" =~ ^[1-9][0-9]*$ ]] || die "invalid JTAG_KHZ"
command -v wslpath >/dev/null || die "run this script inside WSL"
mkdir -p "$SHARE"

# Unique output directory prevents reuse of an old SVF.
WORK="$(mktemp -d "$SHARE/usb-build.XXXXXXXX")"
echo "Artifacts: $WORK"

# Compile in a new Linux-side directory. Never let PDS mutate the
# tracked project template or reuse its old synthesis/PNR databases.
BUILD="$(mktemp -d /tmp/pgl-usb-build.XXXXXXXX)"
mkdir -p "$BUILD/pds"
cp -a -- "$ROOT/rtl" "$ROOT/constraints" "$BUILD/"
git -C "$REPO" show HEAD:projects/usb/pds/usb_reset_test.pds > "$BUILD/pds/usb_reset_test.pds"
git -C "$REPO" show HEAD:projects/usb/pds/impl.tcl > "$BUILD/pds/impl.tcl"
PROJECT="$BUILD/pds/usb_reset_test.pds"
SBIT="$BUILD/pds/prj_tasks/pnr_1/generate_bitstream/usb_reset_test.sbit"
echo "Revision: $REV (RTL/constraints from working tree, project template from HEAD)"
echo "Clean PDS workspace: $BUILD"
echo "[1/3] Compile, synthesize, place/route and generate SBIT"
cd "$BUILD"
"$PDS_HOME/bin/pds_shell" -project "$PROJECT" -run gen_bit_stream 2>&1 | tee "$ROOT/pds.log" "$WORK/pds.log"
[[ -s "$SBIT" ]] || die "PDS did not generate a fresh SBIT: $SBIT"
cp -- "$SBIT" "$WORK/usb_reset_test.sbit"
sha256sum "$WORK/usb_reset_test.sbit"

echo "Timing report candidates (inspect before hardware testing):"
find "$BUILD" -type f \( -iname '*timing*' -o -iname '*sta*.rpt' -o -iname '*.twr' \) -print
if [[ "${BUILD_ONLY:-0}" == 1 ]]; then
    echo "BUILD_ONLY: FPGA has not been programmed."
    echo "Logs and files: $WORK"
    echo "PDS reports: $BUILD"
    exit 0
fi

echo "[2/3] Generate CRAM SVF"
cat > "$WORK/gen_usb.tcl" <<EOF
cfg_one_step_create_svf -sbit {$WORK/usb_reset_test.sbit} -svf_file_name {$WORK/usb_reset_test.svf} -svf_property 0x40C4E -jtag_chain 0x00000000 -not_create_pef TRUE
EOF
cd "$PDS_HOME"
./bin/cdt_cfg_shell -file "$WORK/gen_usb.tcl" 2>&1 | tee "$WORK/svf.log"
[[ -s "$WORK/usb_reset_test.svf" ]] || die "SVF not generated"

echo "[3/3] Configure FPGA CRAM via Windows OpenOCD"
WIN_SVF="$(wslpath -m "$WORK/usb_reset_test.svf")"
cd "$OPENOCD_HOME"
./bin/openocd.exe -f pango-ftdi.cfg -c "adapter speed $JTAG_KHZ; reset_config none; jtag newtap pgl50g tap -irlen 10 -expected-id 0x105a1899; init; svf {$WIN_SVF} -quiet -progress; shutdown" 2>&1 | tee "$WORK/openocd.log"

echo "PASS: OpenOCD completed. Check UART at 115200 8N1."
echo "Logs and files: $WORK"
echo "PDS reports: $BUILD"
