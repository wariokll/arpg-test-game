#!/usr/bin/env python3
"""Compare already-due groups without inferring renderer FPS."""
from pathlib import Path
import argparse
import json
import math


def fmt(values):
    seq = sorted(values)
    return "/".join(f"{seq[math.ceil(q*len(seq))-1]/1000:.3f}" for q in (0.50, 0.95, 0.99, 1.0))


def p99(values):
    seq = sorted(values)
    return seq[math.ceil(0.99*len(seq))-1]/1000


def load(path):
    rows = [json.loads(line) for line in path.read_text().splitlines()]
    batches = [x for x in rows if x["kind"] == "batch"]
    acks = [x for x in rows if x["kind"] == "ack"]
    if not batches or sum(x["size"] for x in batches) != len(acks):
        raise ValueError(f"{path}: does not account for each tick")
    if len({x["tick"] for x in acks}) != len(acks):
        raise ValueError(f"{path}: ACK repeated a tick")
    return batches, acks


def summarize(label, batches, acks):
    service = [b["service_us"] for b in batches]
    service_hz = len(acks)*1_000_000/sum(service)
    catchup = [b for b in batches if b["ready"]>1]
    catch_rate = (sum(x["size"] for x in catchup)*1_000_000 /
                  sum(x["service_us"] for x in catchup)) if catchup else 0
    callback_groups = [a for a in acks if a["callback_first"] and a["ready"]>1]
    normal = [a["due_to_ack_us"] for a in acks if a["ready"]==1]
    first = (
        f"{p99(a['release_to_ack_us'] for a in callback_groups):.3f}" if callback_groups else "—"
    )
    print(f"{label} ACKs={len(acks)} actual sizes="
          f"{','.join(str(x) for x in sorted({b['size'] for b in batches}))} "
          f"service ticks/s={service_hz:.1f} catch-up service ticks/s={catch_rate:.1f} "
          f"span ms={fmt(service)} "
          f"due→ACK ms={fmt(a['due_to_ack_us'] for a in acks)} "
          f"capture→ACK ms={fmt(a['capture_to_ack_us'] for a in acks)} "
          f"release→first catch-up ACK p99={first} ms "
          f"ordinary due→ACK p99={p99(normal):.3f} ms")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("label")
    parser.add_argument("directories", type=Path, nargs="+")
    parser.add_argument("--ordinary", action="store_true")
    args = parser.parse_args()
    print(args.label, "p50/p95/p99/max (ms)")
    combined = {cap: ([], []) for cap in (1, 2, 4)}
    deltas = {cap: [] for cap in (2, 4)}
    for directory in args.directories:
        base = {}
        for cap in (1, 2, 4):
            batches, acks = load(directory / f"cap{cap}.jsonl")
            if args.ordinary and any(x["size"] != 1 or x["ready"] != 1 for x in batches):
                raise ValueError("ordinary callback was intentionally buffered")
            if any(x["size"] > min(cap, x["ready"]) for x in batches):
                raise ValueError("group took frames outside the due capacity")
            summarize(f"{directory.name} cap {cap}", batches, acks)
            combined[cap][0].extend(batches)
            combined[cap][1].extend(acks)
            if cap == 1:
                base = {a["tick"]: a for a in acks}
                continue
            if set(base) != {a["tick"] for a in acks}:
                raise ValueError("unmatched synthetic tick IDs")
            for ack in acks:
                older = base[ack["tick"]]
                if older["ready"] != ack["ready"] or older["callback_first"] != ack["callback_first"]:
                    raise ValueError("release plan differs across caps")
                deltas[cap].append(ack["due_to_ack_us"]-older["due_to_ack_us"])
    for cap, (batches, acks) in combined.items():
        summarize(f"pooled cap {cap}", batches, acks)
        if cap > 1:
            print(f"pooled cap {cap} minus cap 1, paired by deterministic tick, due→ACK ms={fmt(deltas[cap])}")


if __name__ == "__main__":
    main()
