#!/usr/bin/env bash
# Produce and mount source-smoke PCKs; does not release an executable.
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
run="$(mktemp -d "${TMPDIR:-/tmp}/arpg-pack.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
godot="$(command -v "${GODOT_BIN:-godot}")"
bash "$root/tools/verify-data.sh"
"$godot" --headless --path "$root/game" --editor --import --quit 2>&1 | tee "$run/import.log"
for platform in Linux Windows; do
    pack="$run/$platform.pck"
    "$godot" --headless --path "$root/game" --export-pack "$platform pack smoke" "$pack" 2>&1 | tee "$run/$platform.export.log"
    test -s "$pack"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/bootstrap.gd") 2>&1 | tee "$run/$platform.validate.log"
    grep -Fxq 'BOOTSTRAP PASS' "$run/$platform.validate.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/content_catalog.gd") 2>&1 | tee "$run/$platform.content.log"
    grep -Fxq 'CONTENT GODOT PASS' "$run/$platform.content.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/pack_items.gd") 2>&1 | tee "$run/$platform.items.log"
    grep -Fxq 'PACK ITEMS PASS' "$run/$platform.items.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/duel_playable_smoke.gd") 2>&1 | tee "$run/$platform.duel.log"
    grep -Eq '^DUEL PLAYABLE PASS checks=[1-9][0-9]* ' "$run/$platform.duel.log"
done
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/"*.log; then exit 1; fi
echo 'PACK SMOKE PASS (Linux/Windows PCK; no native executable tested)'
