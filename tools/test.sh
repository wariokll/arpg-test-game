#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
run="$(mktemp -d "${TMPDIR:-/tmp}/arpg-headless.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
godot="${GODOT_BIN:-godot}"
"$godot" --headless --path "$root/game" --quit-after 3 2>&1 | tee "$run/startup.log"
"$godot" --headless --path "$root/game" --script "$root/tests/bootstrap.gd" 2>&1 | tee "$run/test.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/startup.log" "$run/test.log"; then exit 1; fi
grep -Fxq 'BOOTSTRAP PASS' "$run/test.log"

"$godot" --headless --path "$root/game" --script "$root/tests/combat_duel.gd" 2>&1 | tee "$run/combat.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/combat.log"; then exit 1; fi
grep -Eq '^COMBAT PASS checks=[1-9][0-9]* ' "$run/combat.log"
GODOT_BIN="$godot" bash "$root/tests/items_check.sh"
bash "$root/tools/verify-data.sh"
GODOT_BIN="$godot" bash "$root/tools/validator/test.sh"
"$godot" --headless --path "$root/game" --script "$root/tests/pack_items.gd" 2>&1 | tee "$run/pack-items.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/pack-items.log"; then exit 1; fi
grep -Fxq 'PACK ITEMS PASS' "$run/pack-items.log"

"$godot" --headless --path "$root/game" --script "$root/tests/duel_playable_smoke.gd" 2>&1 | tee "$run/duel.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/duel.log"; then exit 1; fi
grep -Eq '^DUEL PLAYABLE PASS checks=[1-9][0-9]* ' "$run/duel.log"
