#!/usr/bin/env python3
"""Pin the new V1 candidate and all authoritative reducer/recovery dependencies."""
from pathlib import Path
import hashlib
import re
import sys

game = Path(__file__).resolve().parents[1] / "game"
kernel = "training/ward_v1_trial/ward_kernel.gd"
roots = [kernel, "core/expedition/authority.gd", "core/expedition/coordinator.gd",
         "core/expedition/battle_progress.gd"]
decl = re.compile(rb'^const RULE_SHA:="([0-9a-f]{64}|UNSET)"$', re.M)
path = re.compile(rb'(?:preload\("res://|extends "res://)([^"\r\n]+)"')
files = {}


def visit(name):
    if name in files:
        return
    src = (game / name).read_bytes()
    if name == kernel:
        assert len(decl.findall(src)) == 1
        src = decl.sub(b'const RULE_SHA:="UNSET"', src)
    files[name] = hashlib.sha256(src).hexdigest()
    if name.endswith(".gd"):
        possible_dynamic = re.findall(rb'(?<![.])\bload\(([^)]*)\)', src)
        if name == "core/meta/threat_policy.gd":
            assert possible_dynamic == [b"AUTHORITY_PATH"]
            assert b'const AUTHORITY_PATH := "res://core/expedition/authority.gd"' in src
            visit("core/expedition/authority.gd")
        elif name == "core/meta/checkpoint_store.gd":
            assert possible_dynamic == [b"root: String"]
        else:
            assert not possible_dynamic, (name, possible_dynamic)
        for dependency in path.findall(src):
            visit(dependency.decode("ascii"))


for root in roots:
    visit(root)
h = hashlib.sha256(b"arpg/quarry/ward-v1-study/manifest/1\n")
for name, dig in sorted(files.items()):
    h.update(f"{name} {dig}\n".encode("ascii"))
expected = h.hexdigest()
current = decl.search((game/kernel).read_bytes())[1].decode("ascii")
if sys.argv[1:] == ["--proposal"]:
    print(expected)
    quit()
if current != expected:
    raise SystemExit(f"ward study manifest mismatch: {current} != {expected}")
print(f"WARD STUDY MANIFEST PASS files={len(files)} {expected}")
