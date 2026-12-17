#!/usr/bin/env python3
"""Check bounded game declarations and compile an identical, reviewed JSON resource."""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCHEMA = Path(__file__).with_name("catalog.schema.json")
BUNDLE = ROOT / "game/core/content/catalog_v1.json"
GROUPS = ("effects", "enemies", "skills")
MAX_FILES, MAX_BYTES, MAX_DEPTH, MAX_WORK = 32, 262144, 8, 32


class Invalid(ValueError):
    pass


def fail(where, reason):
    raise Invalid(f"{where}: {reason}")


def parse_bytes(raw, where):
    def pairs(xs):
        result = {}
        for k, v in xs:
            if k in result:
                fail(where, f"duplicate object key {k}")
            result[k] = v
        return result

    try:
        # Even mathematically integral floats and nonstandard infinities are invalid.
        return json.loads(raw.decode("utf-8"), object_pairs_hook=pairs,
                          parse_float=lambda _: fail(where, "integer literal required"),
                          parse_constant=lambda _: fail(where, "invalid constant"))
    except (UnicodeError, RecursionError, ValueError) as error:
        if isinstance(error, Invalid):
            raise
        fail(where, str(error))


def from_disk(root):
    result = {"schema": 1}
    for group in GROUPS:
        files = sorted((root / group).glob("*.json"))
        if not 1 <= len(files) <= MAX_FILES:
            fail(group, f"require 1..{MAX_FILES} JSON shards")
        records = []
        for path in files:
            with path.open("rb") as f:
                raw = f.read(MAX_BYTES + 1)
            if len(raw) > MAX_BYTES:
                fail(path.name, "shard exceeds byte budget")
            shard = parse_bytes(raw, path)
            if (not isinstance(shard, dict) or set(shard) != {"schema", "records"}
                    or type(shard["schema"]) is not int or shard["schema"] != 1
                    or not isinstance(shard["records"], list) or not shard["records"]):
                fail(path, "expected nonempty v1 {schema,records} shard")
            records.extend(shard["records"])
            if len(records) > 512:
                fail(group, "too many records")
        result[group] = records
    return result


# This closed schema only uses this explicit JSON Schema subset. Unknown keywords
# are errors, never silently skipped. No package installation or network needed.
def check(value, s, p):
    def known(keys):
        unsupported = set(s) - {"$schema", "title", "type", *keys}
        if unsupported:
            fail(p, "unsupported schema keywords " + str(sorted(unsupported)))
    typ = s["type"]
    if typ == "object":
        known(["properties", "required", "additionalProperties"])
        if type(value) is not dict:
            fail(p, "object required")
        allowed = set(s["properties"])
        if set(value) != allowed or set(s["required"]) != allowed or s["additionalProperties"]:
            fail(p, f"unexpected/missing fields {sorted(set(value) ^ allowed)}")
        for key in sorted(value):
            check(value[key], s["properties"][key], f"{p}.{key}")
    elif typ == "array":
        known(["items", "minItems", "maxItems", "uniqueItems"])
        if type(value) is not list or not s["minItems"] <= len(value) <= s["maxItems"]:
            fail(p, "array length out of range")
        for i, v in enumerate(value):
            check(v, s["items"], f"{p}[{i}]")
        if s["uniqueItems"] and len(set(value)) != len(value):
            fail(p, "duplicate array entry")
    elif typ == "string":
        known(["pattern", "enum"])
        if (type(value) is not str or ("enum" in s and value not in s["enum"])
                or ("pattern" in s and not re.fullmatch(s["pattern"], value, re.ASCII))):
            fail(p, "unrecognized string or ID")
    elif typ == "integer":
        known(["minimum", "maximum", "const"])
        if type(value) is not int or not s.get("minimum", value) <= value <= s.get("maximum", value):
            fail(p, "integer outside permitted range")
        if value != s.get("const", value):
            fail(p, "unsupported schema version")
    else:
        fail(p, f"unsupported schema type {typ}")


def validate(catalog):
    check(catalog, json.loads(SCHEMA.read_text(encoding="utf-8")), "catalog")
    by_group = {}
    seen = set()
    for group in GROUPS:
        by_group[group] = {}
        for record in catalog[group]:
            ident = record["id"]
            if ident in seen:
                fail(group, "duplicate ID " + ident)
            by_group[group][ident] = record
            seen.add(ident)
    effects, enemies, skills = (by_group[g] for g in GROUPS)

    def targets(record, field, index):
        for ident in record[field]:
            if ident not in index:
                fail(record["id"], "unknown reference " + ident)
            yield index[ident]

    for e in effects.values():
        op, trig = e["operation"], e["trigger"]
        instant = op in ("damage", "push")
        expected_trigger = {"guard":"on_guard", "device":"on_enter"}.get(op, "none")
        if (trig != expected_trigger or bool(e["effect_ids"]) != (trig != "none")
                or (e["amount"] > 0) != instant
                or e["stack_rule"] != ("instant" if instant else "replace")
                or (e["duration_ticks"] == 0) != instant
                or (e["arm_ticks"] > 0) != (op == "device")
                or (not instant and e["arm_ticks"] >= e["duration_ticks"])):
            fail(e["id"], "inconsistent operation, duration, stacking or trigger")
        required_tag = {"guard":"defence", "window":"counter", "device":"trap", "root":"control",
                        "push":"displace", "evade":"movement"}.get(op)
        if required_tag and required_tag not in e["tags"]:
            fail(e["id"], "missing operation tag " + required_tag)
        list(targets(e, "effect_ids", effects))

    # Each listener is one-shot. Even when two branches share a descendant,
    # account for both paths. Depth is checked BEFORE recursion, also on memo hits.
    memo, visiting = {}, set()

    def weight(ident, path):
        if ident in visiting:
            fail(ident, "trigger cycle")
        if path > MAX_DEPTH:
            fail(ident, "trigger depth exceeded")
        if ident not in memo:
            visiting.add(ident)
            work, height = 1, 1
            for target in effects[ident]["effect_ids"]:
                child_work, child_height = weight(target, path + 1)
                work += child_work
                height = max(height, 1 + child_height)
                if work > MAX_WORK:
                    fail(ident, "trigger work exceeded")
            visiting.remove(ident)
            memo[ident] = (work, height)
        if path + memo[ident][1] - 1 > MAX_DEPTH:
            fail(ident, "trigger depth exceeded")
        return memo[ident]

    for ident in sorted(effects):
        weight(ident, 1)
    for skill in skills.values():
        required_tag = {"strike":"melee", "brace":"defence", "follow_up":"counter", "plant":"trap",
                        "shove":"displace", "dash":"movement", "telegraph":"area"}[skill["activation"]]
        if required_tag not in skill["tags"]:
            fail(skill["id"], "missing activation tag " + required_tag)
        roots = list(targets(skill, "effect_ids", effects))
        if sum(memo[e["id"]][0] for e in roots) > MAX_WORK:
            fail(skill["id"], "skill work exceeded")
        gates = list(targets(skill, "consume_status_ids", effects))
        if (any(e["operation"] != "window" for e in gates)
                or bool(gates) != (skill["activation"] == "follow_up")):
            fail(skill["id"], "invalid follow-up gate")
    for enemy in enemies.values():
        skill = skills.get(enemy["skill_id"])
        if not skill or skill["activation"] != "telegraph" or skill["shape"] != enemy["shape"]:
            fail(enemy["id"], "unknown or inconsistent telegraph skill")

    # Record order, object key order, tags and modifier sets do not affect bytes.
    # Effects are ordered instructions: explicitly do NOT reorder effect_ids.
    norm = {"schema": 1}
    for group in GROUPS:
        rows = []
        for ident, authored in sorted(by_group[group].items()):
            row = {**authored, "tags": sorted(authored["tags"])}
            if group == "enemies":
                row["threat_modifiers"] = sorted(row["threat_modifiers"])
            rows.append(row)
        norm[group] = rows
    return norm


def canonical(catalog):
    # Human-readable resource, with a final LF on every OS.
    return (json.dumps(validate(catalog), sort_keys=True, indent=2) + "\n").encode()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=ROOT / "data")
    parser.add_argument("--output", type=Path, default=BUNDLE)
    parser.add_argument("--write", action="store_true", help="regenerate resource; default checks freshness")
    args = parser.parse_args(argv)
    try:
        catalog = from_disk(args.data)
        output = canonical(catalog)
        if args.write:
            args.output.write_bytes(output)
        elif not args.output.is_file() or args.output.read_bytes() != output:
            fail(args.output.name, "compiled resource missing or stale (run with --write)")
    except (OSError, Invalid) as e:
        print(f"CATALOG FAIL: {e}", file=sys.stderr)
        return 1
    print("CATALOG PASS: " + ", ".join(f"{len(catalog[g])} {g}" for g in GROUPS))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
