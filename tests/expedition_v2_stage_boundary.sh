#!/usr/bin/env bash
# Reads exact pre-boundary V1 source and uses an isolated disposable profile root.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
base=${EXPEDITION_OLD_REF:-ee43b7855f1bd47b67e23eeccf6d026fb630a18d}
tree=8b0edf4e5e0b2ba81f3f441337dea198c0452369
if [[ $(git -C "$repo" rev-parse "$base^{tree}") != "$tree" ]]; then
    echo "Expected the pinned prior source tree ($tree)" >&2
    exit 1
fi
scratch=$(mktemp -d "${TMPDIR:-/tmp}/arpg-v2-stage-boundary.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
mkdir "$scratch/legacy" "$scratch/profiles"
git -C "$repo" archive "$base" game | tar -x -C "$scratch/legacy"
export XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/conf" XDG_CACHE_HOME="$scratch/cache"
godot_bin=${GODOT_BIN:-godot}
target=(--path "$repo/game")
if [[ $# -ge 1 && -n "$1" ]]; then target=(--main-pack "$1"); fi
run() {
    local log=$1; shift
    if ! "$godot_bin" --headless "$@" > "$log" 2>&1 || grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$log"; then
        cat -- "$log" >&2
        exit 1
    fi
}
snapshot() {
    (cd "$scratch/profiles"; find . -type d -print | LC_ALL=C sort;
     find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum)
}
run "$scratch/current.log" "${target[@]}" --script "$repo/tests/expedition_v2_stage_boundary.gd" -- "$scratch/profiles"
grep -Fx 'EXPEDITION V2 STAGE BOUNDARY PASS checks=46' "$scratch/current.log"
snapshot > "$scratch/before"
run "$scratch/archived.log" --path "$scratch/legacy/game" --script "$repo/tests/expedition_v2_stage_legacy_probe.gd" -- "$scratch/profiles"
snapshot > "$scratch/after"
cmp "$scratch/before" "$scratch/after"
grep -Fx 'V2 LEGACY LOADER FENCE PASS (format refused; existing V1 route readable)' "$scratch/archived.log"
echo 'V2 STAGE OLD-PROCESS FENCE PASS (all persistent file digests identical)'
