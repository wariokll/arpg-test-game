#!/usr/bin/env bash
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/arpg-meta-store.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
export XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
bin="${GODOT_BIN:-godot}"
run() {
  local store="$1" action="$2"; shift 2
  "$bin" --headless --path "$repo/game" --script "$repo/tests/meta_store_process.gd" -- "$store" "$action" "$@" 2>&1 | tee "$scratch/$action.log"
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:|^FAIL:' "$scratch/$action.log"
  grep -Fxq "STORE PASS $action" "$scratch/$action.log"
}
digest() { find "$1" -type f -print0 | sort -z | xargs -0 sha256sum; }
primary="$scratch/primary"
mkdir -- "$primary"
run "$primary" init
run "$primary" launch
cp -a -- "$primary" "$scratch/fork"
run "$primary" found
run "$scratch/fork" alternate
before="$(digest "$primary")"
run "$primary" stale_equal "$scratch/fork"
[[ "$before" == "$(digest "$primary")" ]]
run "$primary" landmark
for copy in fault_profile fault_before fault_after competition bad_hash bad_marker bad_metadata bad_pair; do
  cp -a -- "$primary" "$scratch/$copy"
done
run "$primary" leave
before="$(digest "$primary")"
run "$primary" retry
[[ "$before" == "$(digest "$primary")" ]]
for fault in fault_profile fault_before fault_after; do
  set +e
  "$bin" --headless --path "$repo/game" --script "$repo/tests/meta_store_process.gd" -- "$scratch/$fault" "$fault" > "$scratch/$fault.log" 2>&1
  status="$?"
  set -e
  [[ "$status" == 137 ]]
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$scratch/$fault.log"
  run "$scratch/$fault" locked
done
for fault in fault_profile fault_before; do
  run "$scratch/$fault" inspect 3 incomplete_generation locked
  mkdir -- "$scratch/${fault}-quarantine"
  # The actual writer has exited via SIGKILL; no live process is using this directory.
  mv -- "$scratch/$fault"/writer.lock "$scratch/$fault"/000000004.* "$scratch/${fault}-quarantine/"
  run "$scratch/$fault" inspect 3 ok unlocked
  run "$scratch/$fault" leave
  run "$scratch/$fault" retry
done
run "$scratch/fault_after" inspect 4 ok locked
mv -- "$scratch/fault_after/writer.lock" "$scratch/post-publish-lock-quarantine"
run "$scratch/fault_after" retry

run "$scratch/competition" pause > "$scratch/paused-run.log" 2>&1 &
writer="$!"
for attempt in {1..120}; do
  if [[ -f "$scratch/writer-ready" ]]; then break; fi
  sleep .02
done
[[ -f "$scratch/writer-ready" ]]
run "$scratch/competition" locked
touch "$scratch/writer-resume"
wait "$writer"
run "$scratch/competition" retry

printf 'x' >> "$scratch/bad_hash/000000003.run"
printf 'x' >> "$scratch/bad_marker/000000003.commit"
run "$scratch/bad_metadata" corrupt_metadata 3
run "$scratch/bad_pair" mixed_pair 3
for pair in bad_hash:snapshot_hash bad_marker:marker_checksum bad_metadata:commit_metadata bad_pair:snapshot_pair; do
  root="$scratch/${pair%:*}"
  before="$(digest "$root")"
  run "$root" inspect 2 "${pair#*:}" unlocked
  [[ "$before" == "$(digest "$root")" ]]
done
mkdir -- "$scratch/geared"
for stage in init_geared launch_geared found landmark die death_read; do
  run "$scratch/geared" "$stage"
done
echo "STORE SUITE PASS distinct_process_crashes=3 actual_concurrent_writers=2"
