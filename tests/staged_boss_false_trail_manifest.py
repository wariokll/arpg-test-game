#!/usr/bin/env python3
"""Verify the pinned implementation closure of the isolated False Trail stage."""
import argparse
import hashlib
from pathlib import Path
import re

MAIN = "training/boss_false_trail/trail_replay.gd"
FILES = {
    "core/combat/fixture_combat.gd",
    "core/combat/quarry_boss.gd",
    "core/combat/quarry_elite.gd",
    "core/combat/signature_rules.gd",
    "core/content/catalog.gd",
    "core/content/catalog_v1.json",
    "core/skills/skill_frames_v2.gd",
    "training/expedition_v2_stage/boundary.gd",
    MAIN,
}
PIN_RE = re.compile(rb'^const MANIFEST_SHA := "([a-f0-9]{64})"$', re.M)
RES_RE = re.compile(rb'\b(?:preload|load)\(\s*"res://([a-zA-Z0-9_/.-]+)"\s*\)')


def resolve(root):
    src = {}
    pending = [MAIN]
    while pending:
        name = pending.pop()
        if name not in src:
            data = (root / name).read_bytes()
            src[name] = data
            pending.extend(match.decode("ascii") for match in RES_RE.findall(data))
    if set(src) != FILES:
        raise SystemExit(f"dependency closure changed; review manifest: {sorted(set(src) ^ FILES)}")
    match = PIN_RE.search(src[MAIN])
    if match is None or len(PIN_RE.findall(src[MAIN])) != 1:
        raise SystemExit("invalid False Trail manifest declaration")
    start, stop = match.span(1)
    input_bytes = src[MAIN]
    src[MAIN] = input_bytes[:start] + b"UNSET" + input_bytes[stop:]
    total = hashlib.sha256(b"arpg/staged-quarry-boss-false-trail/manifest/1\n")
    for name in sorted(src):
        total.update(f"{name} {hashlib.sha256(src[name]).hexdigest()}\n".encode("ascii"))
    return match[1].decode("ascii"), total.hexdigest()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent / "game")
    p.add_argument("--print-computed", action="store_true")
    opts = p.parse_args()
    stored, current = resolve(opts.root)
    if opts.print_computed:
        print(current)
    elif current != stored:
        raise SystemExit("False Trail source manifest mismatch; old rules cannot be reused without review")
    else:
        print(f"STAGED BOSS FALSE TRAIL SOURCE MANIFEST PASS {stored}")


if __name__ == "__main__":
    main()
