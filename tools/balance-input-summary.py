"""Exploratory training only: no acceptance or human win-rate estimate."""
import hashlib
import json
import statistics
import sys
from pathlib import Path

SPLITS = {"train":range(6101, 6113), "train-lane":range(6201, 6213)}
LANE = ("lane_limited","lane_mixed","lane_frequent","only_lane")
CLASSES = ("counter", "trapper")
MODES = ("empty0", "equipped0", "equipped1")
PROFILES = ("reference", "limited", "intermittent", "frequent", "walk_light", "only_delay", "only_angle", "only_drop")
REFERENCE = {("counter",0):400, ("counter",1):407, ("trapper",0):395, ("trapper",1):402}


def require(ok, label):
    if not ok:
        raise ValueError(label)


def profiles(split, origin):
    return PROFILES+LANE if split=="train-lane" and origin=="trapper" else PROFILES


def read(path, split):
    digest = hashlib.sha256()
    rows = {}
    markers = 0
    for line in path.read_text().splitlines():
        if line == "INPUT PROFILE TRAIN PASS":
            markers += 1
        if not line.startswith("INPUT TRAIN "):
            continue
        r = json.loads(line[12:])
        k = (r["seed"], r["class"], r["mode"], r["profile"])
        require(k not in rows, f"duplicate row {k}")
        rows[k] = r
        digest.update((line + "\n").encode())
    require(markers == 1 and set(rows) == {(s, c, m, p) for s in SPLITS[split] for c in CLASSES for m in MODES for p in profiles(split,c)},
            "invalid training matrix")
    return rows, digest.hexdigest()


def check(rows, split):
    for (s,c,m,p), row in rows.items():
        tier = int(m=="equipped1")
        require(row["tier"] == tier and row["ticks"] > 0 and row["outcome"] in ("victory","death","draw"), "invalid real terminal")
        require((row["boss_hp"]==0)==(row["outcome"]=="victory"), "boss HP not consistent")
        if m=="equipped0":
            # None of these input frames, timings, or combat outcomes may change due to gear currently.
            empty=rows[s,c,"empty0",p].copy()
            empty["mode"]=m
            require(row==empty,"equipped vs empty live result now differs, update neutral baseline deliberately")
        if p=="reference":
            require(row["outcome"]=="victory" and row["phases"]==[0,1] and row["ticks"]==REFERENCE[c,tier],
                    "reference no longer reproduces locked benchmark")
        if p=="walk_light":
            require(row["outcome"]=="death" and row["meter"]["light"]>0,"walk+light discrepancy")
        if p=="only_delay":
            require(not (row["meter"]["dropped"] or row["meter"]["angled"]), "delay-only polluted")
        if p=="only_angle":
            require(not (row["meter"]["dropped"] or row["meter"]["delayed"] or row["meter"]["move_deferred"]), "angle-only polluted")
        if p=="only_lane":
            require(not (row["meter"]["dropped"] or row["meter"]["delayed"] or row["meter"]["angled"]), "lane-only polluted")
        if p=="only_drop":
            require(not (row["meter"]["delayed"] or row["meter"]["angled"] or row["meter"]["move_deferred"]), "drop-only polluted")
    for c in CLASSES:
        g=[r for k,r in rows.items() if k[1]==c and k[3] in ("limited","intermittent","frequent")]
        meter=lambda key:sum(r["meter"][key] for r in g)
        require(meter("dropped") and meter("delayed") and meter("angled"),"error family unexercised")
        require(meter("guard_late_sent") and meter("follow_aim_frames") if c=="counter" else
                meter("mine_late_sent") and meter("mine_aim_sent") and meter("move_deferred"),"no realized control perturbation")


def describe(root, split):
    seeds=SPLITS[split]
    rows,digest=read(root/(split+".log"), split)
    check(rows, split)
    if split=="train-lane":
        require(any(r["meter"]["lane_frames"] for k,r in rows.items() if k[3]=="only_lane"), "strip interpretation never used")
    print(f"{split} seed {seeds.start}–{seeds.stop-1}; {len(rows)} rows; SHA256 {digest}")
    print("class|mode|profile|win/death/draw|phase2|boss HP median [min,max]|ticks median [min,max]|applied delay/aim/move/lane")
    for c in CLASSES:
        for m in ("empty0", "equipped1"):
            for p in profiles(split,c):
                group=[rows[s,c,m,p] for s in seeds]
                count=lambda x:sum(r["outcome"]==x for r in group)
                values=lambda k:[r[k] for r in group]
                fmt=lambda xs:f"{statistics.median(xs):g} [{min(xs)},{max(xs)}]"
                meter=lambda key:sum(r["meter"][key] for r in group)
                print("|".join(map(str,[c,m,p,"/".join(str(count(x)) for x in ("victory","death","draw")),
                    sum(1 in r["phases"] for r in group),fmt(values("boss_hp")),fmt(values("ticks")),
                    f"{meter('guard_late_sent')+meter('mine_late_sent')}/{meter('follow_aim_frames')+meter('mine_aim_sent')}/{meter('move_deferred')}/{meter('lane_frames')}"])))


def main():
    root=Path(sys.argv[1])
    for split in SPLITS:
        describe(root,split)
    print("PASS authentic outcomes, frozen reference, unchanged same-tier equipped replay, isolated error axes, no previous held-out seeds.")


if __name__=="__main__":
    main()
