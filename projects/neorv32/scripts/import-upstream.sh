#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -e upstream ]]; then
  echo "upstream already exists; refusing to overwrite" >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git clone --depth 1 --branch v1.12.8 https://github.com/stnolting/neorv32.git "$tmp/src"
test "$(git -C "$tmp/src" rev-parse HEAD)" = "$(cat UPSTREAM_COMMIT)"
mkdir upstream
git -C "$tmp/src" archive HEAD | tar -x -C upstream
# No nested Git repository or gitlinks. Upstream arch-test dependency is not used.
rm -f upstream/.gitmodules
echo "Imported NEORV32 v1.12.8 into upstream/"
