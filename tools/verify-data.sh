#!/usr/bin/env bash
# Validate version-pinned data mirrors before a resource pack may be emitted.
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "$root/tools/validator/catalog.py"
if ! cmp -s "$root/data/items/catalog_v1.json" "$root/game/core/items/catalog_v1.json"; then
    echo 'Stale item mirror; copy data/items/catalog_v1.json to game/core/items/catalog_v1.json after review.' >&2
    exit 1
fi
python3 "$root/tests/world_catalog.py"
