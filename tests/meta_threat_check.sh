#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
run="$(mktemp -d "${TMPDIR:-/tmp}/arpg-threat-qa.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$run/live"
"${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/meta_threat.gd" -- "$run/live" 2>&1 | tee "$run/meta.log"
! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/meta.log" || exit 1
grep -Eq '^THREAT POLICY: [1-9][0-9]* checks, 0 failures$' "$run/meta.log"
