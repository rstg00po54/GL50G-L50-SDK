#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
ghdl=${GHDL:-ghdl}
mkdir -p build/ghdl
mapfile -t sources < <(sed "s|NEORV32_RTL_PATH_PLACEHOLDER|$root/upstream/rtl|g" upstream/rtl/file_list_soc.f)
cd build
"$ghdl" -i --std=08 --work=neorv32 --workdir=ghdl -Pghdl "${sources[@]}" "$root/upstream/rtl/test_setups/neorv32_test_setup_bootloader.vhd" "$root/rtl/pgl50g_neorv32.vhd"
"$ghdl" -m --std=08 --work=neorv32 --workdir=ghdl -Pghdl pgl50g_neorv32
"$ghdl" synth --std=08 --work=neorv32 --workdir=ghdl -Pghdl --out=verilog pgl50g_neorv32 > pgl50g_neorv32.v.tmp
grep -q 'module pgl50g_neorv32' pgl50g_neorv32.v.tmp
mv pgl50g_neorv32.v.tmp pgl50g_neorv32.v
