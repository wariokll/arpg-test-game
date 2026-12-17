#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$#" -ne 3 || -e "$1" || ! "$2" =~ ^83[0-9][0-9]$ || ! "$3" =~ ^83[0-9][0-9]$ || "$2" == 8300 || "$3" -lt "$2" ]]; then
  echo 'Usage: bash tools/quarry-geometry-counterfactual.sh NEW_OUTPUT_DIR ENGINEERING_FIRST ENGINEERING_LAST (8301–8399)' >&2
  exit 2
fi
out="$(mkdir -- "$1" && cd -- "$1" && pwd)"
temp="$(mktemp -d)"
trap 'rm -rf -- "$temp"' EXIT
export XDG_DATA_HOME="$temp/data" XDG_CONFIG_HOME="$temp/config" XDG_CACHE_HOME="$temp/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
git -C "$root" diff --quiet f89116cba7e5a8dc0a1c84760cb3444eeb1da00e -- game data
frozen="dc3be0ad3329366835d024a5da72c8c9235cd4c84ccc1735fa0d0cd05699675d"
test "$(sha256sum "$root/tests/balance_input_profiles.gd" | cut -d' ' -f1)" = "$frozen"
if ! "${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/quarry_geometry_counterfactual.gd"     -- "$root/tools/quarry-heldout-preregistration-v1.json" "$2" "$3" >"$out/engineering.log" 2>&1 ||
    grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$out/engineering.log"; then
    tail -10 "$out/engineering.log" >&2
    exit 1
fi
python3 "$root/tools/quarry-geometry-counterfactual.py" "$out/engineering.log" "$2" "$3" | tee "$out/summary.txt"
