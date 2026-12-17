#!/usr/bin/env bash
# Source gate also accepts an exported PCK and an optional pre-signature checkout.
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/arpg-signature-resume.XXXXXXXX")
pid=""
trap 'if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi; rm -rf -- "$scratch"' EXIT
export XDG_DATA_HOME="$scratch/user" XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
bin=${GODOT_BIN:-godot}
script="$repo/tests/expedition_signature_live.gd"
ready='SIGNATURE PREFIX READY checks=28 failures=0'

check_log() {
    if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$1"; then
        cat -- "$1" >&2
        exit 1
    fi
}

checked() {
    local log=$1; shift
    if ! "$bin" "$@" > "$log" 2>&1; then
        cat -- "$log" >&2
        exit 1
    fi
    check_log "$log"
}

expect_count() {
    if ! grep -Fxq "EXPEDITION SIGNATURE LIVE $2 checks=$3 failures=0" "$1"; then
        cat -- "$1" >&2
        exit 1
    fi
}

if [[ $# -ge 1 && -n "$1" ]]; then
    target=(--main-pack "$1")
else
    target=(--path "$repo/game")
    checked "$scratch/import.log" --headless "${target[@]}" --editor --import --quit
fi
mkdir "$scratch/active" "$scratch/legacy"
run() {
    checked "$scratch/$2.log" --headless "${target[@]}" --script "$script" -- "$scratch/$1" "$2"
    expect_count "$scratch/$2.log" "$2" "$3"
}
"$bin" --headless "${target[@]}" --script "$script" -- "$scratch/active" prefix > "$scratch/prefix.log" 2>&1 &
pid=$!
for _ in $(seq 1 200); do
    if grep -Fxq "$ready" "$scratch/prefix.log"; then break; fi
    if ! kill -0 "$pid" 2>/dev/null; then cat "$scratch/prefix.log" >&2; exit 1; fi
    sleep .05
done
if ! grep -Fxq "$ready" "$scratch/prefix.log"; then cat "$scratch/prefix.log" >&2; exit 1; fi
kill -KILL "$pid"
exit_code=0
wait "$pid" 2>/dev/null || exit_code=$?
pid=""
[[ $exit_code -eq 137 ]]
check_log "$scratch/prefix.log"
run active resumed 131
diff <(grep '^SIGNATURE TAPE' "$scratch/prefix.log") <(grep '^SIGNATURE TAPE' "$scratch/resumed.log")
if [[ $# -ge 2 && -n "$2" ]]; then
    checked "$scratch/old-import.log" --headless --path "$2/game" --editor --import --quit
    checked "$scratch/legacy_fixture.log" --headless --path "$2/game" --script "$script" -- "$scratch/legacy" historical_write
    expect_count "$scratch/legacy_fixture.log" historical_write 24
else
    run legacy legacy_fixture 25
fi
find "$scratch/legacy" -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/before"
run legacy legacy_reopen 3
find "$scratch/legacy" -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/after"
cmp "$scratch/before" "$scratch/after"
diff <(grep '^SIGNATURE TAPE' "$scratch/legacy_fixture.log") <(grep '^SIGNATURE TAPE' "$scratch/legacy_reopen.log")
grep -h '^EXPEDITION SIGNATURE LIVE' "$scratch/"*.log
echo 'EXPEDITION SIGNATURE RESUME PASS (SIGKILL, same prefix, legacy bytes unchanged)'
