#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
root=$(mktemp -d "${TMPDIR:-/tmp}/arpg-v2-process.XXXXXXXX")
pid=""
trap 'if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi; rm -rf -- "$root"' EXIT
export XDG_DATA_HOME="$root/data" XDG_CONFIG_HOME="$root/config" XDG_CACHE_HOME="$root/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$root/tape"
bin=${GODOT_BIN:-godot}
target=(--path "$repo/game")
if [[ $# -ge 1 && -n "$1" ]]; then target=(--main-pack "$1"); fi
if [[ ${#target[@]} -eq 2 && ${target[0]} == --path && ${V2_TAPE_ALREADY_IMPORTED:-0} == 0 ]]; then
    "$bin" --headless "${target[@]}" --editor --import --quit > "$root/import.log" 2>&1
    if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$root/import.log"; then cat "$root/import.log"; exit 1; fi
fi
"$bin" --headless "${target[@]}" --script "$repo/tests/training_v2_tape.gd" -- "$root/tape" producer > "$root/producer.log" 2>&1 &
pid=$!
for _ in $(seq 1 200); do
    if grep -Eq '^TRAINING V2 PRESS READY [a-f0-9]{64}$' "$root/producer.log"; then break; fi
    if ! kill -0 "$pid" 2>/dev/null; then cat "$root/producer.log"; exit 1; fi
    sleep .05
done
if ! grep -Eq '^TRAINING V2 PRESS READY [a-f0-9]{64}$' "$root/producer.log"; then cat "$root/producer.log"; exit 1; fi
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$root/producer.log"; then cat "$root/producer.log"; exit 1; fi
kill -KILL "$pid"
code=0; wait "$pid" 2>/dev/null || code=$?
pid=""
[[ "$code" -eq 137 ]]
"$bin" --headless "${target[@]}" --script "$repo/tests/training_v2_tape.gd" -- "$root/tape" consumer 2>&1 | tee "$root/consumer.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$root/consumer.log"; then exit 1; fi
grep -Eq '^TRAINING V2 TAPE checks=[1-9][0-9]* failures=0$' "$root/consumer.log"
echo 'TRAINING V2 REHEARSAL PASS (producer SIGKILL, independent consumer, no live route)'
