#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
run="$(mktemp -d "${TMPDIR:-/tmp}/arpg-early-response.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
export ARPG_PRACTICE_TEST_ROOT="$XDG_DATA_HOME"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
godot="${GODOT_BIN:-godot}"
mode="${1:-source}"
display=(--headless)
case "$mode" in
    source|native-source)
        "$godot" --headless --path "$root/game" --editor --import --quit 2>&1 | tee "$run/import.log"
        if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/import.log"; then exit 1; fi
        runtime=(--path "$root/game")
        ;;
    pack|native-pack) runtime=(--main-pack "${2:?Pass an exported PCK}") ;;
    *) echo 'Usage: tools/early-response-check.sh [source|pack FILE|native-source|native-pack FILE]' >&2; exit 2 ;;
esac
if [[ "$mode" == native-* ]]; then display=(); fi
"$godot" "${display[@]}" "${runtime[@]}" --script "$root/tests/early_response.gd" 2>&1 | tee "$run/game.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/game.log"; then exit 1; fi
grep -Eq '^EARLY RESPONSE checks=[1-9][0-9]* failures=0$' "$run/game.log"
