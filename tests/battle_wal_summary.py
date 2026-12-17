#!/usr/bin/env python3
"""Summarize battle_wal_timing.sh outputs with nearest-rank percentiles."""
import argparse
import json
import math
from pathlib import Path


def distribution(values):
    order = sorted(values)
    return [order[math.ceil(len(order) * p) - 1] for p in (0.50, 0.95, 0.99, 1.0)]


def rows(folder, mode):
    data = [json.loads(line) for line in (folder / f"{mode}.jsonl").read_text().splitlines()]
    if not data:
        raise ValueError(f"{folder}/{mode}.jsonl has no rows")
    for row in data:
        stages = row["stages"]
        if mode == "mirror" and (not stages or sum(stages.values()) != row["commit_total"]):
            raise ValueError(f"{folder}/{mode}.jsonl: phase sum is not from the measured tick")
        if mode == "real" and stages:
            raise ValueError(f"{folder}/{mode}.jsonl: production must not be phase-instrumented")
        row["run"] = folder.name
    return data


def format_dist(values):
    return " / ".join(f"{n / 1000:.3f}" for n in distribution(values))


def summarize(mode, data):
    over = sum(r["commit_total"] >= 1000000 / 60 for r in data)
    print(
        f"{mode} n={len(data)} commit {format_dist(r['commit_total'] for r in data)} ms"
        f"; wake {format_dist(r['wake_late'] for r in data)} ms; over budget {over}/{len(data)}"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("label")
    parser.add_argument("directories", type=Path, nargs="+")
    args = parser.parse_args()
    print(args.label, "p50 / p95 / p99 / max")
    merged = {"real": [], "mirror": []}
    for directory in args.directories:
        for mode, combined in merged.items():
            dataset = rows(directory, mode)
            combined.extend(dataset)
            summarize(f"{directory.name} {mode}", dataset)
    for mode, dataset in merged.items():
        summarize("pooled " + mode, dataset)
    mirror = merged["mirror"]
    for stage in mirror[0]["stages"]:
        print(f"  {stage:21s} {format_dist(r['stages'][stage] for r in mirror)} ms")
    # Candidate operations a real multi-tick transaction might share.
    # This is not a measured improvement or a sum of unrelated percentiles.
    shareable = ("root", "mkdir_lock", "route_tip_guard_sha", "progress_lookup",
                 "open_and_tail", "flush", "readback", "close", "unlock")
    print("  same-tick shareable candidate",
          format_dist(sum(row["stages"][key] for key in shareable) for row in mirror), "ms")
    for mode, data in merged.items():
        for row in sorted(data, key=lambda x: x["commit_total"], reverse=True)[:5]:
            values = sorted(row["stages"].items(), key=lambda item: item[1], reverse=True)
            detail = ", ".join(f"{stage} {usec / 1000:.3f}" for stage, usec in values[:3])
            print(
                f"  worst {mode} {row['run']} tick {row['tick']}:"
                f" commit {row['commit_total'] / 1000:.3f} ms,"
                f" wake {row['wake_late'] / 1000:.3f} ms; {detail}"
            )


if __name__ == "__main__":
    main()
