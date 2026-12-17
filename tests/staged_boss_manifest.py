#!/usr/bin/env python3
"""Fail if any source participating in the staged boss contract drifts."""
import hashlib
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent / "game"
FILES = (
    "core/combat/fixture_combat.gd",
    "core/combat/quarry_boss.gd",
    "core/combat/quarry_elite.gd",
    "core/combat/signature_rules.gd",
    "core/content/catalog.gd",
    "core/content/catalog_v1.json",
    "core/skills/skill_frames_v2.gd",
    "training/expedition_v2_stage/boundary.gd",
    "training/expedition_v2_stage/boss_replay.gd",
)
h = hashlib.sha256(b"arpg/staged-quarry-boss-baseline/manifest/1\n")
for name in FILES:
    source = (ROOT / name).read_bytes()
    if name == FILES[-1]:
        match = re.search(rb'^const MANIFEST_SHA := "([a-f0-9]{64})"$', source, re.M)
        if match is None:
            raise SystemExit("invalid staged manifest declaration")
        expected = match[1].decode("ascii")
        start, stop = match.span(1)
        source = source[:start] + b"UNSET" + source[stop:]
    h.update(f"{name} {hashlib.sha256(source).hexdigest()}\n".encode("ascii"))
if h.hexdigest() != expected:
    raise SystemExit("staged boss manifest mismatch; review rule changes and replay compatibility")
print(f"STAGED BOSS SOURCE MANIFEST PASS {expected}")
