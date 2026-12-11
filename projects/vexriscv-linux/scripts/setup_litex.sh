#!/usr/bin/env bash
set -euo pipefail
# Use a separate environment, never modify the system Python.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENV="${VENV:-$ROOT/build/litex-venv}"
python3 -m venv "$VENV"
"$VENV/bin/python" -m pip install --upgrade pip
"$VENV/bin/python" -m pip install \
 'git+https://github.com/enjoy-digital/litex.git@210fd960858244439d7cb0d3a5073fa0803930a5' \
 'git+https://github.com/litex-hub/pythondata-cpu-vexriscv_smp.git@0b753ec77b18da33a056ff77c5b100309cfe6b59' \
 pythondata-software-picolibc pythondata-software-compiler-rt meson ninja
"$VENV/bin/python" -m pip freeze > "$ROOT/build/litex-requirements-resolved.txt"
echo "LiteX Python: $VENV/bin/python"
