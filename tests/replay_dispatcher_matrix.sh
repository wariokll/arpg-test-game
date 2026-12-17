#!/usr/bin/env bash
# The previous verifier is an independent, archived exact Git tree.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
base=${REPLAY_LEGACY_REF:-e9d2fedbb19791f9623d4fbc2243f82ba7c2b252}
tree=d5b48e7d3efc11256cde26a1c4a710e14bfd0573
if [[ $(git -C "$repo" rev-parse "$base^{tree}") != "$tree" ]]; then
    echo "Expected the pinned prior replay source tree ($tree)" >&2
    exit 1
fi
dir=$(mktemp -d "${TMPDIR:-/tmp}/arpg-replay-vectors.XXXXXXXX")
trap 'rm -rf -- "$dir"' EXIT
mkdir "$dir/writer"
git -C "$repo" archive "$base" | tar -x -C "$dir/writer"
export XDG_DATA_HOME="$dir/user" XDG_CONFIG_HOME="$dir/config" XDG_CACHE_HOME="$dir/cache"
bin=${GODOT_BIN:-godot}
target=(--path "$repo/game")
if [[ $# -ge 1 && -n "$1" ]]; then target=(--main-pack "$1"); fi
checked() {
    local log=$1; shift
    if ! "$bin" --headless "$@" > "$log" 2>&1 || grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$log"; then
        cat -- "$log" >&2
        exit 1
    fi
}
current_tree=$(git -C "$repo" rev-parse 'HEAD^{tree}')
if ! git -C "$repo" diff --quiet HEAD -- game data; then
    echo 'Current game/data tree must match the pinned commit' >&2
    exit 1
fi
for cohort in archived current; do
    if [[ "$cohort" == archived ]]; then
        writer="$dir/writer/game"; writer_tree="$tree"; ok=12; bad=20; checks=132
    else
        writer="$repo/game"; writer_tree="$current_tree"; ok=18; bad=14; checks=131
    fi
    vectors="$dir/vectors-$cohort"
    checked "$dir/writer-$cohort.log" --path "$writer" --script "$repo/tests/replay_dispatcher_vector_writer.gd" -- "$vectors" "$writer_tree"
    digest=$(sha256sum "$vectors" | cut -d' ' -f1)
    grep -Fxq "EXTERNAL REPLAY VECTORS count=32 sha256=$digest" "$dir/writer-$cohort.log"
    checked "$dir/reader-$cohort.log" "${target[@]}" --script "$repo/tests/replay_dispatcher_matrix.gd" -- "$vectors" "$digest" "$cohort" "$writer_tree"
    grep -Fx "REPLAY COMPAT MATRIX PASS cohort=$cohort cases=32 accepted=$ok rejected=$bad checks=$checks envelope=$digest" "$dir/reader-$cohort.log"
    printf 'x' >> "$vectors"
    if "$bin" --headless "${target[@]}" --script "$repo/tests/replay_dispatcher_matrix.gd" -- "$vectors" "$digest" "$cohort" "$writer_tree" > "$dir/tamper-$cohort.log" 2>&1; then
        cat -- "$dir/tamper-$cohort.log" >&2
        exit 1
    fi
    grep -Fxq 'FAIL: external vectors envelope digest' "$dir/tamper-$cohort.log"
done
