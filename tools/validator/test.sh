#!/usr/bin/env bash
# Read from the actual resource (or from a mounted candidate PCK).
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
run="$(mktemp -d)"
trap 'rm -rf -- "$run"' EXIT
export PYTHONDONTWRITEBYTECODE=1 XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
python3 "$root/tools/validator/catalog.py"
python3 -m unittest discover -s "$root/tests" -p test_content_catalog.py
args=(--path "$root/game")
if (($# > 0)); then args=(--main-pack "$(realpath "$1")"); fi
(cd "$run"; "${GODOT_BIN:-godot}" --headless "${args[@]}" --script "$root/tests/content_catalog.gd") 2>&1 | tee "$run/content.log"
grep -Fxq 'CONTENT GODOT PASS' "$run/content.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/content.log"; then exit 1; fi
