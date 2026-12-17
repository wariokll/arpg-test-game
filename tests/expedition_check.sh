#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
t=$(mktemp -d "${TMPDIR:-/tmp}/arpg-expedition.XXXXXXXX")
trap 'rm -rf -- "$t"' EXIT
export XDG_DATA_HOME="$t/user" XDG_CONFIG_HOME="$t/config" XDG_CACHE_HOME="$t/cache"
mkdir "$t/profiles"
"${GODOT_BIN:-godot}" --headless --path "$repo/game" --script "$repo/tests/expedition_authority.gd" -- "$t/profiles" 2>&1 | tee "$t/test.log"
! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$t/test.log"
grep -Eq '^EXPEDITION AUTHORITY: [1-9][0-9]* checks, 0 failures$' "$t/test.log"
