#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$#" -ne 1 || -e "$1" ]]; then echo 'Usage: bash tools/quarry-counter-two-zone-training.sh NEW_OUTPUT_DIR' >&2; exit 2; fi
out="$(mkdir -- "$1" && cd -- "$1" && pwd)"
temp="$(mktemp -d)"
trap 'rm -rf -- "$temp"' EXIT
export XDG_DATA_HOME="$temp/data" XDG_CONFIG_HOME="$temp/config" XDG_CACHE_HOME="$temp/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
git -C "$root" diff --quiet f89116cba7e5a8dc0a1c84760cb3444eeb1da00e -- game data
test "$(sha256sum "$root/tests/balance_input_profiles.gd" | cut -d' ' -f1)" = dc3be0ad3329366835d024a5da72c8c9235cd4c84ccc1735fa0d0cd05699675d
if ! "${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/quarry_counter_two_zone_training.gd"     -- "$root/tools/quarry-heldout-preregistration-v1.json" "$root/docs/QUARRY_COUNTER_TWO_ZONE_PROTOCOL.md" >"$out/engineering.log" 2>&1 ||
    grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$out/engineering.log"; then
    tail -10 "$out/engineering.log" >&2
    exit 1
fi
python3 "$root/tools/quarry-counter-two-zone-training.py" "$out/engineering.log" | tee "$out/summary.txt"
