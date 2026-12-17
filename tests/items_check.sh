#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
run="$(mktemp -d "${TMPDIR:-/tmp}/arpg-item-qa.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
"${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/items_contract.gd" 2>&1 | tee "$run/items.log"
! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/items.log" || exit 1
grep -Eq '^ITEMS PASS checks=[1-9][0-9]* fixed_256_steady=[0-9]+$' "$run/items.log"
