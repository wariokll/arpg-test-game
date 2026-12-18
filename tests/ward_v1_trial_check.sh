#!/usr/bin/env bash
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/arpg-ward-study.XXXXXXXX")"
child=""
cleanup() {
  if [[ -n "$child" ]]; then kill "$child" 2>/dev/null || true; fi
  rm -rf -- "$scratch"
}
trap cleanup EXIT
export XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
bin="${GODOT_BIN:-godot}"
mkdir -p "$scratch"/{source,disk,binding}
if [[ $# == 1 ]]; then
  export_mode=(--main-pack "$(realpath "$1")")
  cd "$scratch"
else
  export_mode=(--path "$repo/game")
fi
run() { "$bin" --headless "${export_mode[@]}" --script "$repo/tests/ward_v1_trial.gd" -- "$@"; }
run "$scratch/source" source
run "$scratch/binding" binding
"$bin" --headless "${export_mode[@]}" --script "$repo/tests/ward_v1_trial.gd" -- "$scratch/disk" prefix > "$scratch/prefix.log" 2>&1 &
# Launch the Godot binary directly, never kill a shell wrapper.
child=$!
for _ in {1..300}; do
  if grep -q '^WARD V1 READY$' "$scratch/prefix.log"; then break; fi
  if ! kill -0 "$child" 2>/dev/null; then cat "$scratch/prefix.log"; exit 1; fi
  sleep .1
done
grep -q '^WARD V1 READY$' "$scratch/prefix.log" || { cat "$scratch/prefix.log"; exit 1; }
kill -KILL "$child"
status=0
wait "$child" || status=$?
child=""
[[ $status == 137 ]]
run "$scratch/disk" resume | tee "$scratch/resume.log"
python3 - "$scratch/prefix.log" "$scratch/resume.log" <<'PY'
import json
import sys
def get(name, prefix):
    row, = [s[len(prefix):] for s in open(name,encoding="utf-8") if s.startswith(prefix)]
    return json.loads(row)
a = get(sys.argv[1], "WARD V1 PREFIX ")
b = get(sys.argv[2], "WARD V1 RESUME ")
del a["initial_sha"]
assert a == b, (a, b)
print("WARD V1 PROCESS PASS: identical ticket, frame SHA and full state SHA after SIGKILL")
PY
