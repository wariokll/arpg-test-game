#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
run="$(mktemp -d "${TMPDIR:-/tmp}/arpg-live-threat-qa.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$run/live" "$run/legacy"
if [[ "${THREAT_TEST_ALREADY_IMPORTED:-0}" == 0 ]]; then
  "${GODOT_BIN:-godot}" --headless --path "$root/game" --editor --import --quit > "$run/import.log" 2>&1
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/import.log" || { cat "$run/import.log"; exit 1; }
fi
"${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/live_threat.gd" -- "$run/live" 2>&1 | tee "$run/meta.log"
! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/meta.log" || exit 1
grep -Eq '^LIVE THREAT: [1-9][0-9]* checks, 0 failures$' "$run/meta.log"
"${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/live_threat_legacy.gd" -- "$run/legacy" 2>&1 | tee "$run/legacy.log"
! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/legacy.log" || exit 1
grep -Eq '^THREAT LEGACY: [1-9][0-9]* checks, 0 failures$' "$run/legacy.log"
