"""Pair and validate the live-boss route evidence. One independent unit = one unique seed."""
import hashlib
import json
import random
import statistics
import sys
from pathlib import Path

CLASSES = ("counter", "trapper")
MODES = ("fresh", "qualified_empty", "equipped0", "equipped1")
ROUTES = ("beacon", "direct", "elite", "flex")
RISK = ("stake_exit", "stake_boss", "covered")
SPLITS = {"train":range(3011,3019), "control":range(4011,4035), "heldout":range(5011,5111)}


def require(ok, label):
    if not ok:
        raise ValueError(label)


def read(folder, split):
    rows, farms, qualification = {}, {}, {}
    digest = hashlib.sha256()
    completed = 0
    for line in (folder / f"{split}.log").read_text().splitlines():
        if line == f"LIVE BALANCE PASS {split}":
            completed+=1
        for prefix, dst, fields in [
            ("BALANCE ROW ", rows, ("seed", "origin", "mode", "policy")),
            ("BALANCE FARM ", farms, ("seed", "origin")),
            ("QUALIFIED ", qualification, ("origin",)),
        ]:
            if line.startswith(prefix):
                item = json.loads(line[len(prefix):])
                key = tuple(item[k] for k in fields)
                require(key not in dst, f"duplicate row: {key}")
                dst[key] = item
                digest.update((line + "\n").encode())
    seeds = SPLITS[split]
    require(set(rows) == {(s, c, m, p) for s in seeds for c in CLASSES for m in MODES
                           for p in (ROUTES + RISK if m.startswith("equipped") else ROUTES)}, "row matrix")
    require(set(farms) == {(s, c) for s in seeds for c in CLASSES}, "farm matrix")
    require(set(qualification) == {(c,) for c in CLASSES} and completed == 1, "completion/qualification")
    for (s,c,m,p), row in rows.items():
        now_early = rows[s,c,m,"beacon"]
        require(row["path"][:2] == now_early["path"][:2] and row["beacon"] == now_early["beacon"], "paired prefix")
        require(row["ticks"] == sum(f[2] for f in row["fights"]), "combat ticks accounted for")
        require(row["tier"] == int(m=="equipped1") and
                (row["rating"] >= 5 if m.startswith("equipped") else row["rating"] == 0), "authority/gear not active")
        if p in ("beacon", "direct", "elite"):
            require(row["items"] == ("beacon", "direct", "elite").index(p)+1 and
                    row["milestone"] == int(p!="beacon"), "settlement and exact mandatory clear")
        if p in RISK:
            require(row["pending"] == rows[s,c,m,"elite"]["pending"] and row["pending"], "matched actual stake")
            require(row["milestone"] == 0 and (row["outcome"],row["items"],row["wear"]) ==
                    {"stake_exit":("evacuated",2,0), "stake_boss":("dead",1,1), "covered":("dead",1,0)}[p], "risk settlement")
            if p!="stake_exit":
                require(row["boss"] == rows[s,c,m,"covered"]["boss"],"insurance should not change battle")
        boss = row["boss"]
        if boss:
            require(row["fights"][-1] == ["breach", "quarry_boss", boss["ticks"]] and boss["tier"] == row["tier"]
                    and boss["first_hp"] == 12, "wrong battle observed")
            if p not in RISK:
                require(boss["outcome"]=="victory" and boss["damage"]=={"riposte" if c=="counter" else "mine":30}
                        and boss["phases"][1][0]=="quarry_impale", "two-phase or profile damage lost")
        if m == "equipped0" and p in ROUTES:
            comparable = rows[s,c,"qualified_empty",p]
            require(all(row[k]==comparable[k] for k in ["fights","boss","outcome","items","wear","new_bases","path","milestone"]),
                    "selected kit changed a same-threat result; re-evaluate isolation")
        if m == "equipped1" and p in ROUTES:
            base = rows[s,c,"equipped0",p]
            require(row["fights"][:1] == base["fights"][:1] and row["path"]==base["path"] and row["items"]==base["items"]
                    and row["milestone"]==base["milestone"] and row["pending"]==base["pending"], "mismatched voluntary threat plans")
            if boss:
                require(boss["trace_sha"]!=base["boss"]["trace_sha"] and boss["phases"]!=base["boss"]["phases"], "no threat change")
    for (s,c), farm in farms.items():
        straight=rows[s,c,"fresh","direct"]
        require(farm["milestone"]==1 and farm["path"]==straight["path"] and farm["boss"]==straight["boss"]
                and farm["ticks"]==straight["ticks"]+farm["pre_ticks"] and farm["pre_ticks"]==2*straight["fights"][0][2],
                "farm must delay the same focal contract")
    print(f"{split}: {len(seeds)} seeds, {len(rows)} expedition rows, {len(farms)} paired extra farm chains, SHA256 {digest.hexdigest()}")
    return rows, farms, qualification


def rate(rows, key):
    return 1000*sum(r[key] for r in rows)/sum(r["ticks"] for r in rows)


def paired(a,b,key):
    rng = random.Random(1729)
    def diff(ii):
        return rate([a[i] for i in ii],key)-rate([b[i] for i in ii],key)
    return diff(range(len(a))), sorted(diff(rng.choices(range(len(a)), k=len(a))) for _ in range(2000))


def main():
    root = Path(sys.argv[1])
    seeds = set().union(*SPLITS.values())
    require(len(seeds)==132 and len({s+j for s in seeds for j in (0,20000,40000)})==396
            and 3001 not in seeds, "overlapping draws")
    train = read(root, "train")
    control = read(root, "control")
    heldout = read(root, "heldout")
    require(train[2]==control[2]==heldout[2], "qualification changed between splits")
    describe("control", *control)
    describe("heldout", *heldout)
    print("PASS authentic kit/tier, paired battle scripts, loot settlement, wear and mandatory milestone; no human-time estimate.")


def describe(split, rows, farms, qualification):
    seeds = SPLITS[split]
    print(split+": class mode plan mean_ticks items/1k new_bases/1k first_signature/1k contract_wins")
    for c in CLASSES:
        print("qualification:", c, qualification[(c,)]["base"], qualification[(c,)]["ticks"])
        for m in MODES:
            group={p:[rows[s,c,m,p] for s in seeds] for p in ROUTES}
            for p, r in group.items():
                print(c,m,p,f"{statistics.mean(x['ticks'] for x in r):.2f}",
                      *(f"{rate(r,k):.2f}" for k in ("items","new_bases","first_signature")),
                      sum(x["milestone"] for x in r))
            a,b=group["beacon"],group["direct"]
            sign=[x["new_bases"]*y["ticks"]-y["new_bases"]*x["ticks"] for x,y in zip(a,b)]
            delta, ds=paired(a,b,"new_bases")
            print("beacon vs direct per-seed: better/tie/worse",sum(x>0 for x in sign),sum(x==0 for x in sign),
                  sum(x<0 for x in sign),f"rate delta {delta:+.2f} [{ds[49]:.2f}, {ds[1949]:.2f}]")
            clean=rows[seeds[0],c,m,"elite"]
            print("boss profile frames, final HP, phase warnings:",clean["boss"]["ticks"],
                  clean["boss"]["end_hp"],clean["boss"]["phases"])
            if m.startswith("equipped"):
                failed=rows[seeds[0],c,m,"stake_boss"]
                print("stake exit -> risky death frames:",rows[seeds[0],c,m,"stake_exit"]["ticks"],failed["ticks"],
                      "attempted boss frames:",failed["boss"]["ticks"],"; exact pending/insurance checks all seeds")
        extra = {farms[s,c]["pre_ticks"] for s in seeds}
        print("farm-before-milestone delay ticks:",sorted(extra))

if __name__=="__main__":
    main()
