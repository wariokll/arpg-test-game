#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
run="$(mktemp -d "${TMPDIR:-/tmp}/arpg-headless.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
godot="${GODOT_BIN:-godot}"
"$godot" --headless --path "$root/game" --editor --import --quit 2>&1 | tee "$run/import.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/import.log"; then exit 1; fi
"$godot" --headless --path "$root/game" --quit-after 3 2>&1 | tee "$run/startup.log"
"$godot" --headless --path "$root/game" --script "$root/tests/bootstrap.gd" 2>&1 | tee "$run/test.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/startup.log" "$run/test.log"; then exit 1; fi
grep -Fxq 'BOOTSTRAP PASS' "$run/test.log"

"$godot" --headless --path "$root/game" --script "$root/tests/combat_duel.gd" 2>&1 | tee "$run/combat.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/combat.log"; then exit 1; fi
grep -Eq '^COMBAT PASS checks=[1-9][0-9]* ' "$run/combat.log"
"$godot" --headless --path "$root/game" --script "$root/tests/combat_signatures.gd" 2>&1 | tee "$run/combat-signatures.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/combat-signatures.log"; then exit 1; fi
grep -Eq '^COMBAT SIGNATURES PASS checks=[1-9][0-9]*$' "$run/combat-signatures.log"
"$godot" --headless --path "$root/game" --script "$root/tests/skill_pair_lab.gd" 2>&1 | tee "$run/skill-pair-lab.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/skill-pair-lab.log"; then exit 1; fi
grep -Eq '^SKILL PAIR LAB checks=[1-9][0-9]* failures=0$' "$run/skill-pair-lab.log"
for case in intent_drills skill_frames_v2; do
    "$godot" --headless --path "$root/game" --script "$root/tests/$case.gd" 2>&1 | tee "$run/$case.log"
    if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/$case.log"; then exit 1; fi
done
grep -Eq '^INTENT DRILLS checks=[1-9][0-9]* failures=0$' "$run/intent_drills.log"
grep -Eq '^SKILL FRAME V2 checks=[1-9][0-9]* failures=0$' "$run/skill_frames_v2.log"
# Standalone opt-in first route choice: run only with a fresh Linux user directory.
ingress_routes="$(mktemp -d "$run/arpg-ingress-routes.XXXXXXXX")"
mkdir -p "$ingress_routes"/{data,config,cache,tmp}
ARPG_INGRESS_ROUTES_ROOT="$ingress_routes" XDG_DATA_HOME="$ingress_routes/data" \
  XDG_CONFIG_HOME="$ingress_routes/config" XDG_CACHE_HOME="$ingress_routes/cache" \
  TMPDIR="$ingress_routes/tmp" timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" \
  --log-file "$ingress_routes/engine.log" --script "$root/tests/study_ingress_routes_viewport.gd" \
  2>&1 | tee "$ingress_routes/viewport.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$ingress_routes/viewport.log" "$ingress_routes/engine.log"; then exit 1; fi
grep -Eq '^INGRESS ROUTES VIEWPORT checks=[1-9][0-9]* failures=0 lanes=4 same_beacon=true replay=true no_files=true$' "$ingress_routes/viewport.log"
grep -Fxq 'INGRESS TRAPPER TERMINALS doors=2 paired_controls=2 exact_cross=2 same_beacon=true replay=true no_files=true' "$ingress_routes/viewport.log"

# Source-only proof of the distinct, explicitly entered ingress journal.
ingress_commit="$(mktemp -d "$run/arpg-ingress-commit.XXXXXXXX")"
for lane in gallery floodgate; do
  ingress_lane="$ingress_commit/$lane"
  mkdir -p "$ingress_lane"/{data,config,cache,tmp,home}
  mkdir -p "$ingress_lane/data/godot/app_userdata/ARPG Test Game"
done
for phase in record finish cold broken; do
  for lane in gallery floodgate; do
    ingress_lane="$ingress_commit/$lane"
    peer=floodgate
    [[ "$lane" != floodgate ]] || peer=gallery
    ingress_data="$ingress_lane/data"
    if [[ "$phase" == finish ]]; then
      ingress_reject_home="$ingress_lane/reject-data/godot/app_userdata/ARPG Test Game/quarry_ingress"
      mkdir -p "$ingress_reject_home"
      cp -a -- "$ingress_data/godot/app_userdata/ARPG Test Game/quarry_ingress/ingress_split_v1" "$ingress_reject_home/"
      rm -- "$ingress_reject_home/ingress_split_v1/000002.tip"
    elif [[ "$phase" == broken ]]; then
      ingress_data="$ingress_lane/reject-data"
    fi
    ARPG_INGRESS_COMMITTED_ROOT="$ingress_lane" ARPG_INGRESS_PEER_TICKET="$ingress_commit/$peer/ticket.bin" \
      HOME="$ingress_lane/home" XDG_DATA_HOME="$ingress_data" XDG_CONFIG_HOME="$ingress_lane/config" \
      XDG_CACHE_HOME="$ingress_lane/cache" TMPDIR="$ingress_lane/tmp" \
      timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" \
      --log-file "$ingress_lane/$phase.engine.log" --script "$root/tests/ingress_committed_route.gd" \
      -- "$phase" "$lane" 2>&1 | tee "$ingress_lane/$phase.log"
    if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$ingress_lane/$phase.log" "$ingress_lane/$phase.engine.log"; then exit 1; fi
    grep -Eq "^INGRESS COMMITTED $lane $phase checks=[1-9][0-9]* failures=0$" "$ingress_lane/$phase.log"
  done
done

mkdir -p "$run/resume-notice-ledger"
"$godot" --headless --path "$root/game" --script "$root/tests/battle_resume_notice.gd" -- "$run/resume-notice-ledger" 2>&1 | tee "$run/resume-notice.log"
"$godot" --headless --path "$root/game" --script "$root/tests/action_registry_v2.gd" 2>&1 | tee "$run/action-registry.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/"{resume-notice,action-registry}.log; then exit 1; fi
grep -Eq '^BATTLE RESUME NOTICE checks=[1-9][0-9]* failed=0$' "$run/resume-notice.log"
grep -Eq '^ACTION REGISTRY V2 checks=[1-9][0-9]* failures=0$' "$run/action-registry.log"
"$godot" --headless --path "$root/game" --script "$root/tests/replay_dispatcher_proto.gd" 2>&1 | tee "$run/replay-dispatcher.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/replay-dispatcher.log"; then exit 1; fi
grep -Eq '^REPLAY DISPATCHER PASS checks=[1-9][0-9]*$' "$run/replay-dispatcher.log"
for case in action_registry_plate_fuse action_registry_defense_exercises; do
    "$godot" --headless --path "$root/game" --script "$root/tests/$case.gd" 2>&1 | tee "$run/$case.log"
    if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/$case.log"; then exit 1; fi
done
grep -Eq '^PLATE FUSE ISOLATED checks=[1-9][0-9]* failures=0$' "$run/action_registry_plate_fuse.log"
grep -Eq '^DEFENSE EXERCISES checks=[1-9][0-9]* failures=0$' "$run/action_registry_defense_exercises.log"
GODOT_BIN="$godot" bash "$root/tests/items_check.sh"
bash "$root/tools/verify-data.sh"
GODOT_BIN="$godot" bash "$root/tools/validator/test.sh"
"$godot" --headless --path "$root/game" --script "$root/tests/pack_items.gd" 2>&1 | tee "$run/pack-items.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/pack-items.log"; then exit 1; fi
grep -Fxq 'PACK ITEMS PASS' "$run/pack-items.log"

"$godot" --headless --path "$root/game" --script "$root/tests/duel_playable_smoke.gd" 2>&1 | tee "$run/duel.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/duel.log"; then exit 1; fi
grep -Eq '^DUEL PLAYABLE PASS checks=[1-9][0-9]* ' "$run/duel.log"
"$godot" --headless --path "$root/game" --script "$root/tests/pixel_hud.gd" 2>&1 | tee "$run/pixel-hud.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/pixel-hud.log"; then exit 1; fi
grep -Eq '^PIXEL HUD checks=[1-9][0-9]* failures=0$' "$run/pixel-hud.log"
GODOT_BIN="$godot" bash "$root/tests/meta_check.sh"
GODOT_BIN="$godot" bash "$root/tests/meta_threat_check.sh"
THREAT_TEST_ALREADY_IMPORTED=1 GODOT_BIN="$godot" bash "$root/tests/live_threat_check.sh"
"$godot" --headless --path "$root/game" --script "$root/tests/art_quarry.gd"
GODOT_BIN="$godot" bash "$root/tests/meta_store_check.sh"

for scenario in combat_elite combat_boss world_graph duel_quarry duel_playable_signatures; do
    extra=()
    if [[ $scenario == world_graph ]]; then extra=(-- "$root/data/world/sluice_v1.json"); fi
    "$godot" --headless --path "$root/game" --script "$root/tests/$scenario.gd" "${extra[@]}" 2>&1 | tee "$run/$scenario.log"
    if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/$scenario.log"; then exit 1; fi
done
grep -Eq '^ELITE PASS checks=[1-9][0-9]*$' "$run/combat_elite.log"
grep -Eq '^BOSS PASS checks=[1-9][0-9]*$' "$run/combat_boss.log"
grep -Eq 'World graph: [1-9][0-9]* assertions; .*failures=0$' "$run/world_graph.log"
grep -Eq '^DUEL QUARRY PASS checks=[1-9][0-9]*$' "$run/duel_quarry.log"
grep -Eq '^DUEL SIGNATURE ART PASS checks=[1-9][0-9]*$' "$run/duel_playable_signatures.log"
python3 "$root/tests/world_risk_model.py"

GODOT_BIN="$godot" bash "$root/tests/expedition_check.sh"
RESUME_ALREADY_IMPORTED=1 GODOT_BIN="$godot" bash "$root/tests/battle_resume_check.sh"
V2_TAPE_ALREADY_IMPORTED=1 GODOT_BIN="$godot" bash "$root/tests/training_v2_tape.sh"
GODOT_BIN="$godot" python3 "$root/tests/training_ticket_resume.py" --skip-import
"$godot" --headless --path "$root/game" --script "$root/tests/expedition_signature_resolution.gd" 2>&1 | tee "$run/signature-resolution.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/signature-resolution.log"; then exit 1; fi
grep -Eq '^EXPEDITION SIGNATURE RESOLUTION PASS checks=[1-9][0-9]*$' "$run/signature-resolution.log"
GODOT_BIN="$godot" bash "$root/tests/expedition_signature_check.sh"
mkdir -p "$run/hub-ledger" "$run/host-ledger"
"$godot" --headless --path "$root/game" --script "$root/tests/duel_playable_challenge.gd" 2>&1 | tee "$run/challenge.log"
"$godot" --headless --path "$root/game" --script "$root/tests/hub_route.gd" -- "$run/hub-ledger" 2>&1 | tee "$run/hub.log"
"$godot" --headless --path "$root/game" --script "$root/tests/host_expedition.gd" -- "$run/host-ledger" 2>&1 | tee "$run/host.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/"{challenge,hub,host}.log; then exit 1; fi
grep -Eq '^DUEL CHALLENGE PASS checks=[1-9][0-9]*$' "$run/challenge.log"
grep -Eq '^HOST EXPEDITION checks=[1-9][0-9]* failures=0 ' "$run/host.log"
GODOT_BIN="$godot" python3 "$root/tests/expedition_tip_crashes.py"
mkdir -p "$run/hub-gear-ledger"
"$godot" --headless --path "$root/game" --script "$root/tests/hub_gear.gd" -- "$run/hub-gear-ledger" 2>&1 | tee "$run/hub-gear.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/hub-gear.log"; then exit 1; fi
grep -Eq '^HUB GEAR: [1-9][0-9]* checks; 0 failed$' "$run/hub-gear.log"

for scene in pixel_folio pixel_scroll pixel_signature_ui pixel_signature_live_hud; do
    mkdir -p "$run/$scene-ledger"
    "$godot" --headless --path "$root/game" --script "$root/tests/$scene.gd" -- "$run/$scene-ledger" 2>&1 | tee "$run/$scene.log"
    if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/$scene.log"; then exit 1; fi
    grep -Eq '^PIXEL (FOLIO|SCROLL|SIGNATURE UI|SIGNATURE LIVE) checks=[1-9][0-9]* failures=0$' "$run/$scene.log"
done
mkdir -p "$run/visual-effects-ledger"
"$godot" --headless --path "$root/game" --script "$root/tests/visual_effects.gd" -- "$run/visual-effects-ledger" 2>&1 | tee "$run/visual-effects.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/visual-effects.log"; then exit 1; fi
grep -Eq '^VISUAL EFFECTS checks=[1-9][0-9]* failures=0$' "$run/visual-effects.log"
# Independent app profile, not a gameplay ledger supplied to the test host.
prefs_root="$run/visual-preferences-app-data"
mkdir -p "$prefs_root"
for phase in write read broken; do
    ARPG_PREF_TEST_ROOT="$prefs_root" XDG_DATA_HOME="$prefs_root" \
        "$godot" --headless --path "$root/game" --script "$root/tests/visual_preferences.gd" -- "$phase" 2>&1 | tee "$run/visual-prefs-$phase.log"
    if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/visual-prefs-$phase.log"; then exit 1; fi
    grep -Eq "^VISUAL PREFS $phase checks=[1-9][0-9]* failures=0$" "$run/visual-prefs-$phase.log"
done


mkdir -p "$run/fan-drill-ledger"
"$godot" --headless --path "$root/game" --script "$root/tests/fan_drill.gd" -- "$run/fan-drill-ledger" 2>&1 | tee "$run/fan-drill.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/fan-drill.log"; then exit 1; fi
grep -Eq '^FAN DRILL checks=[1-9][0-9]* failures=0$' "$run/fan-drill.log"
mkdir -p "$run/camp-practice-ledger"
"$godot" --headless --path "$root/game" --script "$root/tests/camp_practice_routes.gd" -- "$run/camp-practice-ledger" 2>&1 | tee "$run/camp-practice.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/camp-practice.log"; then exit 1; fi
grep -Eq '^CAMP PRACTICE checks=[1-9][0-9]* failures=0$' "$run/camp-practice.log"
GODOT_BIN="$godot" bash "$root/tools/early-response-check.sh" source


"$godot" --headless --path "$root/game" --script "$root/tests/terminal_linger.gd" 2>&1 | tee "$run/terminal-linger.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/terminal-linger.log"; then exit 1; fi
grep -Eq '^TERMINAL LINGER PASS checks=[1-9][0-9]*$' "$run/terminal-linger.log"

# Isolated prototype: viewport input only, no campaign profile or public build.
"$godot" --headless --path "$root/game" --script res://training/quiet_excavation/launch.gd -- --check 2>&1 | tee "$run/quiet-excavation.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/quiet-excavation.log"; then exit 1; fi
grep -Eq '^QUIET PLAYABLE [1-9][0-9]* 0 paid=6 lift=9$' "$run/quiet-excavation.log"

# Standalone traversal, no campaign data, checked in pure rules and viewport controls.
"$godot" --headless --path "$root/game" --script res://training/spillway_probe/check.gd 2>&1 | tee "$run/spillway-rules.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/spillway-rules.log"; then exit 1; fi
grep -Eq '^SPILLWAY_PROBE checks=[1-9][0-9]* failures=0$' "$run/spillway-rules.log"
"$godot" --headless --path "$root/game" --script res://training/spillway_probe/launch.gd -- --check 2>&1 | tee "$run/spillway-input.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/spillway-input.log"; then exit 1; fi
grep -Eq '^SPILLWAY_PLAYABLE checks=[1-9][0-9]* failures=0 keyboard=39 pad=56$' "$run/spillway-input.log"

spillway_home="$(mktemp -d "$run/arpg-spillway-ordinary.XXXXXXXX")"
mkdir -p "$spillway_home"/{home,appdata,config,cache,tmp}
(
  export ARPG_CAMP_SPILLWAY_ROOT="$spillway_home" HOME="$spillway_home/home" \
    XDG_DATA_HOME="$spillway_home/appdata" XDG_CONFIG_HOME="$spillway_home/config" \
    XDG_CACHE_HOME="$spillway_home/cache" TMPDIR="$spillway_home/tmp"
  timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" --quit-after 600 \
    --script "$root/tests/camp_spillway_ordinary.gd" -- "$spillway_home"
) 2>&1 | tee "$run/camp-spillway-ordinary.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/camp-spillway-ordinary.log"; then exit 1; fi
grep -Eq '^CAMP SPILLWAY ORDINARY checks=[1-9][0-9]* failures=0$' "$run/camp-spillway-ordinary.log"

evidence="$(mktemp -d "$run/arpg-heart-evidence.XXXXXXXX")"
GODOT_BIN="$godot" timeout --kill-after=5s 160s bash "$root/tests/study_ordinary_retreat_economy.sh" "$evidence"
arm_root="$(mktemp -d "$run/arpg-heart-paired.XXXXXXXX")"
cp -a -- "$evidence/profiles/route_boss_victory/boss_win" "$arm_root/echo"
cp -a -- "$evidence/profiles/economy_open_1/boss_win" "$arm_root/token"
ARPG_EARNED_PAIR_ROOT="$arm_root" timeout --kill-after=5s 90s "$godot" --headless --path "$root/game" \
    --script "$root/tests/earned_heart_signature_pairs.gd" -- "$arm_root" 2>&1 | tee "$run/earned-heart-paired.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/earned-heart-paired.log"; then exit 1; fi
grep -Fxq 'EARNED HEART PAIRED PREFIX PASS' "$run/earned-heart-paired.log"

echo_root="$(mktemp -d "$run/arpg-echo-result.XXXXXXXX")"
GODOT_BIN="$godot" bash "$root/tests/ordinary_echo_result.sh" "$echo_root" "$evidence"


first_root="$(mktemp -d "$run/arpg-ordinary-first.XXXXXXXX")"
mkdir -p "$first_root"/{counter-data,trapper-data,legacy-data,prior-data,home,config,cache,tmp}
prior_src="$echo_root/landing-appdata/godot/app_userdata/ARPG Test Game/expedition_v2"
prior_user="$first_root/prior-data/godot/app_userdata/ARPG Test Game"
[[ -f "$prior_src/genesis" && -z $(find "$prior_src" ! -type d ! -type f -print -quit) ]]
mkdir -p "$prior_user"
cp -a -- "$prior_src" "$prior_user/expedition_v2"
for phase in counter:record counter:cold trapper:record trapper:cold legacy:record prior:cold; do
  first_role="${phase%:*}"
  first_mode="${phase#*:}"
  ARPG_ORDINARY_FIRST_ROOT="$first_root" HOME="$first_root/home" \
    XDG_DATA_HOME="$first_root/$first_role-data" XDG_CONFIG_HOME="$first_root/config" \
    XDG_CACHE_HOME="$first_root/cache" TMPDIR="$first_root/tmp" \
    timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" \
    --script "$root/tests/ordinary_first_route.gd" -- "$first_role" "$first_mode" "$first_root" \
    2>&1 | tee "$first_root/$first_role-$first_mode.log"
  if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$first_root/$first_role-$first_mode.log"; then exit 1; fi
  grep -Eq "^ORDINARY FIRST ROUTE $first_role $first_mode checks=[1-9][0-9]* failures=0$" "$first_root/$first_role-$first_mode.log"
done

spillway_route="$(mktemp -d "$run/arpg-spillway-route.XXXXXXXX")"
ARPG_SPILLWAY_ROUTE_ROOT="$spillway_route" timeout --kill-after=5s 90s "$godot" --headless --path "$root/game" \
   --script "$root/tests/spillway_route_projection.gd" -- "$spillway_route" 2>&1 | tee "$run/spillway-route-projection.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/spillway-route-projection.log"; then exit 1; fi
grep -Eq '^SPILLWAY ROUTE PROJECTION checks=[1-9][0-9]* failures=0$' "$run/spillway-route-projection.log"


water_root="$(mktemp -d "$run/arpg-water-journal.XXXXXXXX")"
mkdir -p "$water_root"/{data,reject-data,home,config,cache,tmp}
water_user="$water_root/data/godot/app_userdata/ARPG Test Game"
mkdir -p "$water_user/quarry_campaign"
stock_in="$evidence/profiles/route_boss_victory/boss_win"
archive_in="$echo_root/campaign-proof.legacy/godot/app_userdata/ARPG Test Game/quarry_campaign/ward_study_campaign"
for water_fixture in "$stock_in" "$archive_in"; do
  [[ -f "$water_fixture/genesis" && -z $(find "$water_fixture" ! -type d ! -type f -print -quit) ]]
done
cp -a -- "$stock_in" "$water_user/expedition_v2"
cp -a -- "$archive_in" "$water_user/quarry_campaign/ward_study_campaign"
for water_phase in fence record settle cold refuse; do
  water_data="$water_root/data"
  if [[ "$water_phase" == cold ]]; then
    # Preserve the actual water_complete cut, not the next boss enter.
    reject_home="$water_root/reject-data/godot/app_userdata/ARPG Test Game/quarry_crossing"
    mkdir -p "$reject_home"
    cp -a -- "$water_user/quarry_crossing/water_crossing_v1" "$reject_home/water_crossing_v1"
    last_tip="$(find "$reject_home/water_crossing_v1/route" -maxdepth 1 -type f -name '[0-9][0-9][0-9][0-9][0-9][0-9].tip' | LC_ALL=C sort | tail -n1)"
    [[ -n "$last_tip" && -f "$last_tip" ]]
    rm -- "$last_tip"
  elif [[ "$water_phase" == refuse ]]; then
    water_data="$water_root/reject-data"
  fi
  ARPG_WATER_PROOF_ROOT="$water_root" HOME="$water_root/home" \
    XDG_DATA_HOME="$water_data" XDG_CONFIG_HOME="$water_root/config" \
    XDG_CACHE_HOME="$water_root/cache" TMPDIR="$water_root/tmp" \
    timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" \
    --script "$root/tests/spillway_campaign_journal.gd" -- "$water_phase" "$water_root" \
    2>&1 | tee "$water_root/$water_phase.log"
  if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$water_root/$water_phase.log"; then exit 1; fi
  grep -Eq "^SPILLWAY CAMPAIGN JOURNAL $water_phase checks=[1-9][0-9]* failures=0$" "$water_root/$water_phase.log"
done


water_ui="$(mktemp -d "$run/arpg-water-ui.XXXXXXXX")"
mkdir -p "$water_ui"/{data,home,config,cache,tmp}
ui_user="$water_ui/data/godot/app_userdata/ARPG Test Game"
mkdir -p "$ui_user/quarry_campaign"
cp -a -- "$stock_in" "$ui_user/expedition_v2"
cp -a -- "$archive_in" "$ui_user/quarry_campaign/ward_study_campaign"
for mode in gallery_scope create resume probe race focus attempt arena arena_cold settle_boss settled_boss; do
  ui_data="$water_ui/data"
  if [[ "$mode" == resume ]]; then
    # Freeze A/B's real crossing entrance before the ordinary success lane advances.
    for water_fork in race focus attempt; do
      fork_home="$water_ui/$water_fork-data/godot/app_userdata/ARPG Test Game/quarry_crossing"
      mkdir -p "$fork_home"
      cp -a -- "$ui_user/quarry_crossing/water_crossing_v1" "$fork_home/water_crossing_v1"
    done
  elif [[ "$mode" == race || "$mode" == focus || "$mode" == attempt ]]; then
    ui_data="$water_ui/$mode-data"
  elif [[ "$mode" == gallery_scope ]]; then
    ui_data="$water_ui/$mode-data"
    mkdir -p "$ui_data" # Fresh Water regression, not the crossing/boss journal.
  fi
  ARPG_WATER_UI_ROOT="$water_ui" HOME="$water_ui/home" \
    XDG_DATA_HOME="$ui_data" XDG_CONFIG_HOME="$water_ui/config" \
    XDG_CACHE_HOME="$water_ui/cache" TMPDIR="$water_ui/tmp" \
    timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" \
    --script "$root/tests/spillway_campaign_ui.gd" -- "$mode" "$water_ui" \
    2>&1 | tee "$water_ui/$mode.log"
  if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$water_ui/$mode.log"; then exit 1; fi
  grep -Eq "^SPILLWAY CAMPAIGN UI $mode checks=[1-9][0-9]* failures=0$" "$water_ui/$mode.log"
done

# Opt-in Trapper: fresh Linux source only, no old profiles or portable build.
water_trapper="$(mktemp -d "$run/arpg-water-trapper.XXXXXXXX")"
mkdir -p "$water_trapper"/{data,home,config,cache,tmp}
for role_phase in record cold battle settled; do
  ARPG_WATER_TRAPPER_ROOT="$water_trapper" HOME="$water_trapper/home" \
    XDG_DATA_HOME="$water_trapper/data" XDG_CONFIG_HOME="$water_trapper/config" \
    XDG_CACHE_HOME="$water_trapper/cache" TMPDIR="$water_trapper/tmp" \
    timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" \
    --script "$root/tests/spillway_trapper_source.gd" -- "$role_phase" "$water_trapper" \
    2>&1 | tee "$water_trapper/$role_phase.log"
  if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$water_trapper/$role_phase.log"; then exit 1; fi
  case "$role_phase" in
    record|cold) milestone=T0-unopened ;;
    battle|settled) milestone=T0-victory-395 ;;
  esac
  grep -Eq "^SPILLWAY TRAPPER SOURCE $role_phase checks=[1-9][0-9]* failures=0 entry_trapper=true crossing_ticks=56 crossing_hp=12 boss=$milestone$" "$water_trapper/$role_phase.log"
  if [[ "$role_phase" == battle ]]; then
    grep -Eq '^SPILLWAY TRAPPER BOSS LIVE ticks=395 hp=12 .*damage=30 tape_sha=[0-9a-f]{64} wal_sha=[0-9a-f]{64} reward=[0-9a-f]{64}$' "$water_trapper/$role_phase.log"
  fi
done

# Opt-in Pathfinder experiment: synthetic source checks only.
"$godot" --headless --path "$root/game" --script "$root/tests/pathfinder_shot_lab.gd" 2>&1 | tee "$run/pathfinder-shot.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/pathfinder-shot.log"; then exit 1; fi
grep -Eq '^PATHFINDER SHOT LAB checks=[1-9][0-9]* failures=0$' "$run/pathfinder-shot.log"

# Standalone Pathfinder viewport: only the fresh Linux source sandbox.
pathfinder_room="$(mktemp -d "$run/arpg-pathfinder-room.XXXXXXXX")"
mkdir -p "$pathfinder_room"/{data,config,cache,tmp}
ARPG_PATHFINDER_ROOM_ROOT="$pathfinder_room" XDG_DATA_HOME="$pathfinder_room/data" \
  XDG_CONFIG_HOME="$pathfinder_room/config" XDG_CACHE_HOME="$pathfinder_room/cache" \
  TMPDIR="$pathfinder_room/tmp" timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" \
  --log-file "$pathfinder_room/engine.log" --script "$root/tests/pathfinder_shot_viewport.gd" \
  2>&1 | tee "$pathfinder_room/viewport.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$pathfinder_room/viewport.log" "$pathfinder_room/engine.log"; then exit 1; fi
grep -Eq '^PATHFINDER ROOM VIEWPORT checks=[1-9][0-9]* failures=0 keyboard_shot=26 pad_shot=26 pad_light=38 replay=true no_files=true$' "$pathfinder_room/viewport.log"

# Source-only prototype: a replace-not-add trap modifier, no profile or Main.
"$godot" --headless --path "$root/game" --script "$root/tests/linked_fuse.gd" 2>&1 | tee "$run/linked-fuse.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/linked-fuse.log"; then exit 1; fi
grep -Eq '^LINKED FUSE LAB checks=[1-9][0-9]* failures=0$' "$run/linked-fuse.log"

# Playable linked fuse comparison; shell points engine logging outside user://.
fuse_room="$(mktemp -d "$run/arpg-linked-fuse-room.XXXXXXXX")"
mkdir -p "$fuse_room"/{data,config,cache,tmp}
ARPG_LINKED_FUSE_ROOM_ROOT="$fuse_room" XDG_DATA_HOME="$fuse_room/data" \
  XDG_CONFIG_HOME="$fuse_room/config" XDG_CACHE_HOME="$fuse_room/cache" \
  TMPDIR="$fuse_room/tmp" timeout --kill-after=5s 45s "$godot" --headless --path "$root/game" \
  --log-file "$fuse_room/engine.log" --script "$root/tests/linked_fuse_viewport.gd" \
  2>&1 | tee "$fuse_room/viewport.log"
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$fuse_room/viewport.log" "$fuse_room/engine.log"; then exit 1; fi
grep -Eq '^LINKED FUSE VIEWPORT checks=[1-9][0-9]* failures=0 keyboard=43 pad=43 stock_upper=39 stock_lower=0 replay=true no_files=true$' "$fuse_room/viewport.log"
grep -Fxq 'LINKED FUSE GUIDANCE t44=denied t49=placed neutral_edge=true dash_gate=true radial_pair=true' "$fuse_room/viewport.log"
