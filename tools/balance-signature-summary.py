"""Verify matching exact-prefix metrics; never infer win rates from these engineering probes."""
import hashlib
import json
import sys
from pathlib import Path

CASES = {
    "counter": {"front_reach": (0, 6), "side_cost": (6, 0), "ordinary": (1, 1)},
    "trapper": {"centre": (6, 0), "upper_lobe": (0, 6), "lower_lobe": (0, 6), "late_lobe": (6, 0)},
}
REOPEN = {
    "live-benefit": {"counter": "front_reach", "trapper": "upper_lobe"},
    "live-price": {"counter": "side_cost", "trapper": "late_lobe"},
    "live-coverage": {"counter": "ordinary", "trapper": "centre"},
}


def require(ok, label):
    if not ok:
        raise ValueError(label)


def read(folder, job, seed, tiers):
    rows = {}
    evidence = hashlib.sha256()
    for line in (folder / f"{job}.log").read_text().splitlines():
        if line.startswith("SIGNATURE BALANCE {"):
            row = json.loads(line[len("SIGNATURE BALANCE "):])
            key = row["tier"], row["origin"], row["scenario"]
            require(row["seed"] == seed and key not in rows and row["mode"] == job.split("-")[0], "mixed/duplicated results")
            evidence.update((line + "\n").encode())
            rows[key] = row
    require(set(rows) == {(t,c,s) for t in tiers for c,cases in CASES.items() for s in cases}, "incomplete matrix")
    return rows, evidence.hexdigest()


def main():
    directory, seed, tier, run_mode = sys.argv[1:]
    seed = int(seed)
    tiers = (0, 1) if tier == "both" else (int(tier),)
    jobs = ("unstamped", "isolated", *REOPEN) if run_mode == "live" else ("unstamped", "isolated")
    matrix = {}
    for job in jobs:
        rows, digest = read(Path(directory), job, seed, tiers)
        matrix[job] = rows
        print(f"{job}: {len(rows)} exact prefix pairs; records SHA256 {digest}")
    print("tier class paired scenario | frames | unstamped neutral/profile | activated neutral/profile | arm tick, neutral/profile")
    for key, lab in matrix["isolated"].items():
        t,c,s = key
        off = matrix["unstamped"][key]
        for job, rows in matrix.items():
            r = rows[key]
            require(r["frames"]==lab["frames"] and r["sha256"]==lab["sha256"] and r["neutral"]==lab["neutral"] and
                    r["outcome"]=="prefix_only" and min(r["health"])>0, "not identical frozen input and neutral control")
            should_persist = REOPEN.get(job, {}).get(c) == s
            require(r["persisted"] == should_persist, "claimed irreversible settlement or wrong checkpoint probe")
            if job == "unstamped":
                require(r["neutral"]==r["profile"], "inactive stamped control not neutral")
            else:
                require(r["profile"]==lab["profile"] and r["health"]==lab["health"], "live and isolated metric differs")
                require((r["neutral"]["damage"],r["profile"]["damage"])==CASES[c][s], "benefit/price pattern drift")
        a,b = lab["neutral"], lab["profile"]
        print(f"{t} {c} {s} | {lab['frames']} | {a['damage']}/{off['profile']['damage']} | "
              f"{a['damage']}/{b['damage']} | {a['armed']}/{b['armed']}")
    print("PASS identical authorized frame hashes; no terminal win-rate or held-out claim.")


if __name__ == "__main__":
    main()
