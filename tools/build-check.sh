#!/usr/bin/env bash
# Produce and mount source-smoke PCKs; does not release an executable.
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
run="$(mktemp -d "${TMPDIR:-/tmp}/arpg-pack.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
godot="$(command -v "${GODOT_BIN:-godot}")"
bash "$root/tools/verify-data.sh"
"$godot" --headless --path "$root/game" --editor --import --quit 2>&1 | tee "$run/import.log"
for platform in Linux Windows; do
    pack="$run/$platform.pck"
    "$godot" --headless --path "$root/game" --export-pack "$platform pack smoke" "$pack" 2>&1 | tee "$run/$platform.export.log"
    test -s "$pack"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/bootstrap.gd") 2>&1 | tee "$run/$platform.validate.log"
    grep -Fxq 'BOOTSTRAP PASS' "$run/$platform.validate.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/content_catalog.gd") 2>&1 | tee "$run/$platform.content.log"
    grep -Fxq 'CONTENT GODOT PASS' "$run/$platform.content.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/pack_items.gd") 2>&1 | tee "$run/$platform.items.log"
    grep -Fxq 'PACK ITEMS PASS' "$run/$platform.items.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/duel_playable_smoke.gd") 2>&1 | tee "$run/$platform.duel.log"
    grep -Eq '^DUEL PLAYABLE PASS checks=[1-9][0-9]* ' "$run/$platform.duel.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/pixel_hud.gd") 2>&1 | tee "$run/$platform.pixel-hud.log"
    grep -Eq '^PIXEL HUD checks=[1-9][0-9]* failures=0$' "$run/$platform.pixel-hud.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/art_quarry.gd") 2>&1 | tee "$run/$platform.art.log"
    grep -Eq '^quarry checks=[1-9][0-9]* failures=0$' "$run/$platform.art.log"
    for scenario in combat_elite combat_boss world_graph duel_quarry duel_playable_signatures; do
        extra=()
        if [[ $scenario == world_graph ]]; then extra=(-- "$root/data/world/sluice_v1.json"); fi
        (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/$scenario.gd" "${extra[@]}") 2>&1 | tee "$run/$platform.$scenario.log"
    done
    grep -Eq '^ELITE PASS checks=[1-9][0-9]*$' "$run/$platform.combat_elite.log"
    grep -Eq '^BOSS PASS checks=[1-9][0-9]*$' "$run/$platform.combat_boss.log"
    grep -Eq 'World graph: [1-9][0-9]* assertions; .*failures=0$' "$run/$platform.world_graph.log"
    grep -Eq '^DUEL QUARRY PASS checks=[1-9][0-9]*$' "$run/$platform.duel_quarry.log"
    grep -Eq '^DUEL SIGNATURE ART PASS checks=[1-9][0-9]*$' "$run/$platform.duel_playable_signatures.log"
    for scene in pixel_folio pixel_scroll pixel_signature_ui pixel_signature_live_hud terminal_linger; do
        mkdir -p "$run/$platform.$scene-ledger"
        (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/$scene.gd" -- "$run/$platform.$scene-ledger") 2>&1 | tee "$run/$platform.$scene.log"
    done
    grep -Eq '^PIXEL FOLIO checks=[1-9][0-9]* failures=0$' "$run/$platform.pixel_folio.log"
    grep -Eq '^PIXEL SCROLL checks=[1-9][0-9]* failures=0$' "$run/$platform.pixel_scroll.log"
    grep -Eq '^PIXEL SIGNATURE UI checks=[1-9][0-9]* failures=0$' "$run/$platform.pixel_signature_ui.log"
    grep -Eq '^PIXEL SIGNATURE LIVE checks=[1-9][0-9]* failures=0$' "$run/$platform.pixel_signature_live_hud.log"
    grep -Eq '^TERMINAL LINGER PASS checks=[1-9][0-9]*$' "$run/$platform.terminal_linger.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/skill_pair_lab.gd") 2>&1 | tee "$run/$platform.skill-pair-lab.log"
    grep -Eq '^SKILL PAIR LAB checks=[1-9][0-9]* failures=0$' "$run/$platform.skill-pair-lab.log"
    for case in intent_drills skill_frames_v2; do
        (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/$case.gd") 2>&1 | tee "$run/$platform.$case.log"
    done
    grep -Eq '^INTENT DRILLS checks=[1-9][0-9]* failures=0$' "$run/$platform.intent_drills.log"
    grep -Eq '^SKILL FRAME V2 checks=[1-9][0-9]* failures=0$' "$run/$platform.skill_frames_v2.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/expedition_signature_resolution.gd") 2>&1 | tee "$run/$platform.signature-resolution.log"
    grep -Eq '^EXPEDITION SIGNATURE RESOLUTION PASS checks=[1-9][0-9]*$' "$run/$platform.signature-resolution.log"
    GODOT_BIN="$godot" bash "$root/tests/expedition_signature_check.sh" "$pack"
    mkdir -p "$run/$platform.resume-notice-ledger"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/battle_resume_notice.gd" -- "$run/$platform.resume-notice-ledger") 2>&1 | tee "$run/$platform.resume-notice.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/action_registry_v2.gd") 2>&1 | tee "$run/$platform.action-registry.log"
    grep -Eq '^BATTLE RESUME NOTICE checks=[1-9][0-9]* failed=0$' "$run/$platform.resume-notice.log"
    grep -Eq '^ACTION REGISTRY V2 checks=[1-9][0-9]* failures=0$' "$run/$platform.action-registry.log"
    mkdir -p "$run/$platform.visual-effects-ledger"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/visual_effects.gd" -- "$run/$platform.visual-effects-ledger") 2>&1 | tee "$run/$platform.visual-effects.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/replay_dispatcher_proto.gd") 2>&1 | tee "$run/$platform.replay-dispatcher.log"
    grep -Eq '^VISUAL EFFECTS checks=[1-9][0-9]* failures=0$' "$run/$platform.visual-effects.log"
    grep -Eq '^REPLAY DISPATCHER PASS checks=[1-9][0-9]*$' "$run/$platform.replay-dispatcher.log"
    for case in action_registry_plate_fuse action_registry_defense_exercises; do
        (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/$case.gd") 2>&1 | tee "$run/$platform.$case.log"
    done
    grep -Eq '^PLATE FUSE ISOLATED checks=[1-9][0-9]* failures=0$' "$run/$platform.action_registry_plate_fuse.log"
    grep -Eq '^DEFENSE EXERCISES checks=[1-9][0-9]* failures=0$' "$run/$platform.action_registry_defense_exercises.log"
    prefs_root="$run/$platform.preferences"
    mkdir -p "$prefs_root"
    for phase in write read broken; do
        (cd -- "$run"; ARPG_PREF_TEST_ROOT="$prefs_root" XDG_DATA_HOME="$prefs_root" "$godot" --headless --main-pack "$pack" --script "$root/tests/visual_preferences.gd" -- "$phase") 2>&1 | tee "$run/$platform.visual-prefs-$phase.log"
        grep -Eq "^VISUAL PREFS $phase checks=[1-9][0-9]* failures=0$" "$run/$platform.visual-prefs-$phase.log"
    done
    mkdir -p "$run/$platform.fan-drill-ledger"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/fan_drill.gd" -- "$run/$platform.fan-drill-ledger") 2>&1 | tee "$run/$platform.fan-drill.log"
    grep -Eq '^FAN DRILL checks=[1-9][0-9]* failures=0$' "$run/$platform.fan-drill.log"
    mkdir -p "$run/$platform.camp-practice-ledger"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/camp_practice_routes.gd" -- "$run/$platform.camp-practice-ledger") 2>&1 | tee "$run/$platform.camp-practice.log"
    grep -Eq '^CAMP PRACTICE checks=[1-9][0-9]* failures=0$' "$run/$platform.camp-practice.log"
    GODOT_BIN="$godot" bash "$root/tools/early-response-check.sh" pack "$pack"
    GODOT_BIN="$godot" bash "$root/tests/training_v2_tape.sh" "$pack"
    GODOT_BIN="$godot" python3 "$root/tests/training_ticket_resume.py" --pack "$pack"
    mkdir -p "$run/$platform.host-ledger"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/duel_playable_challenge.gd") 2>&1 | tee "$run/$platform.challenge.log"
    (cd -- "$run"; "$godot" --headless --main-pack "$pack" --script "$root/tests/host_expedition.gd" -- "$run/$platform.host-ledger") 2>&1 | tee "$run/$platform.host.log"
    grep -Eq '^DUEL CHALLENGE PASS checks=[1-9][0-9]*$' "$run/$platform.challenge.log"
    grep -Eq '^HOST EXPEDITION checks=[1-9][0-9]* failures=0 ' "$run/$platform.host.log"
done
if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$run/"*.log; then exit 1; fi
echo 'PACK SMOKE PASS (Linux/Windows PCK; no native executable tested)'
