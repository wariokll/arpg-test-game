#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$#" != 1 || -e "$1" ]]; then
  echo 'Usage: bash tools/quarry-staged-skill-choices.sh NEW_OUTPUT_DIR' >&2; exit 2
fi
out="$(mkdir -- "$1" && cd -- "$1" && pwd)"
temp="$(mktemp -d)"
trap 'rm -rf -- "$temp"' EXIT
export XDG_DATA_HOME="$temp/data" XDG_CONFIG_HOME="$temp/config" XDG_CACHE_HOME="$temp/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
# Verified blob IDs from published 2816d555. Only the tested closure is identical, not the full working tree.
while read -r blob path; do
  if [[ "$(git -C "$root" hash-object "$root/$path")" != "$blob" ]]; then
    echo "Product closure drift: $path" >&2; exit 1
  fi
done <<'CLOSURE'
48bf6f1b47c48ad036bf6ad5077cdab7163a67f6 game/core/combat/fixture_combat.gd
06b5eb440b1edfbab3f47c0b0417360be55d24f5 game/core/combat/quarry_boss.gd
dee42ec6dc3b2b7d8bb6cdd2d8332252f2069ba0 game/core/combat/quarry_elite.gd
d7ed0ef443aec3323b2ce8d2f1f4c16005221498 game/core/combat/signature_rules.gd
2e74e4ddee2e2e1a0c43c13506abf8961bc91245 game/core/content/catalog.gd
edcace2a2e5479ee206941e16c9c10a487d5410a game/core/content/catalog_v1.json
7a237e1021a2fc794215cb311f82658ed3f1cc27 game/core/skills/skill_frames_v2.gd
bdfe9f50cc39bf993f45287b027b976b19555cc7 game/training/expedition_v2_stage/boundary.gd
d67d2fe3027ffbd59ca27270df951b765a936a2b game/training/boss_thread/thread_replay.gd
2f3f12750f2c573cb97945407c7d6586f3adedf8 game/training/boss_false_trail/trail_replay.gd
c36e06eb56dd8a46ba1441cacd77587e7af5e762 game/training/boss_debt/debt_replay.gd
CLOSURE
for key in thread false_trail debt; do
  python3 "$root/tests/staged_boss_${key}_manifest.py"
done
godot="${GODOT_BIN:-godot}"
"$godot" --headless --path "$root/game" --editor --import --quit > "$out/import.log" 2>&1
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$out/import.log"; then tail -30 "$out/import.log" >&2; exit 1; fi
for suite in return_thread false_trail stone_debt; do
  "$godot" --headless --path "$root/game" --script "$root/tests/staged_boss_$suite.gd" >"$out/$suite.log" 2>&1
  grep -Eq 'checks=[1-9][0-9]* failures=0$' "$out/$suite.log"
done
"$godot" --headless --path "$root/game" --script "$root/tests/quarry_staged_skill_choices.gd"     -- "$root/docs/QUARRY_SKILL_CHOICE_PROTOCOL.md" 2>&1 | tee "$out/choices.log"
grep -Eq '^QUARRY STAGED CHOICES checks=[1-9][0-9]* failures=0$' "$out/choices.log"
