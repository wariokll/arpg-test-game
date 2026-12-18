#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
if (($# != 1)) || [[ "$1" != /* || ! -d "$1" ]]; then
  printf '%s\n' 'Pass an absolute path to a fresh, empty, disposable Linux directory.' >&2
  exit 2
fi
root=$(realpath -- "$1")
[[ -z $(find "$root" -mindepth 1 -maxdepth 1 -print -quit) ]]
case "$root" in "$repo"|"$repo"/*) exit 2;; esac
expected=d8cda801783bb3d740b536fab269ed9d51ae6660fcd5ef839b278809f36d72f0
actual=$(sha256sum "$repo/tests/ordinary_retreat_open_cases.json")
[[ "${actual%% *}" == "$expected" ]]
mkdir -m 700 "$root/profiles" "$root/godot-runtime"
export XDG_DATA_HOME="$root/godot-runtime/data" XDG_CONFIG_HOME="$root/godot-runtime/config"
export XDG_CACHE_HOME="$root/godot-runtime/cache" TMPDIR="$root/godot-runtime"
for mode in record cold; do
  "${GODOT_BIN:-godot}" --headless --path "$repo/game" --script "$repo/tests/study_ordinary_retreat_economy.gd" \
    -- "$mode" "$root/profiles" 2>&1 | tee "$root/$mode.log"
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$root/$mode.log"
  grep -Eq "^ORDINARY RETREAT $mode checks=[1-9][0-9]* failures=0$" "$root/$mode.log"
done
test "$(find "$root/profiles" -name comparison.json -type f | wc -l)" -eq 6
test -f "$root/profiles/route_dead/fresh-early-repeat.json"
