#!/usr/bin/env python3
"""Pin the exact stream implementation and all directly referenced resources."""
import hashlib
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1] / "game"
STREAM = "training/expedition_v2_route/route_economy.gd"
DECL = re.compile(rb'^const ECONOMY_SHA := "([0-9a-f]{64}|UNSET)"$', re.M)
DEPENDENCY = re.compile(rb'(?:preload\("res://|extends "res://)([^"\r\n]+)"')
contents = {}


def add(name):
    if name in contents:
        return
    content = (ROOT / name).read_bytes()
    if name == STREAM:
        if len(DECL.findall(content)) != 1:
            raise SystemExit("route must have one manifest declaration")
        content = DECL.sub(b'const ECONOMY_SHA := "UNSET"', content)
    contents[name] = content
    if name.endswith(".gd"):
        if re.search(rb'(?<!pre)\bload\(', content):
            raise SystemExit(f"dynamic load requires explicit manifest coverage: {name}")
        for dependency in DEPENDENCY.findall(content):
            add(dependency.decode("ascii"))


add(STREAM)
digest = hashlib.sha256(b"arpg/quarry-economy-rehearsal/manifest/1\n")
for name, data in sorted(contents.items()):
    digest.update(f"{name} {hashlib.sha256(data).hexdigest()}\n".encode("ascii"))
expected = digest.hexdigest()
current = DECL.search((ROOT / STREAM).read_bytes())[1].decode("ascii")
if sys.argv[1:] == ["--proposal"]:
    print(expected)
else:
    if current != expected:
        raise SystemExit(f"route manifest mismatch: {current} != {expected}")
    print(f"STAGED V2 ECONOMY MANIFEST PASS files={len(contents)} {expected}")
