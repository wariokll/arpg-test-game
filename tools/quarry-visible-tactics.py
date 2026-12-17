"""Engineering only. Paired visible-cue evidence on 8601–8608."""
from collections import Counter
import hashlib
import itertools
import json
from pathlib import Path
import statistics
import sys

SEEDS=range(8601,8609)
CLASSES=("counter","trapper")
TIERS=(0,1)
KITS=("neutral","profile")


def need(condition,label):
    if not condition: raise ValueError(label)


def read(path):
    digest=hashlib.sha256()
    rows={}
    pass_count=0
    for line in path.read_text().splitlines():
        pass_count+=int(line=="VISIBLE TACTICS PASS")
        if not line.startswith("VISIBLE_TRACE "):
            if "BALANCE ERROR" in line or "SCRIPT ERROR:" in line: raise ValueError("nonclean log")
            continue
        r=json.loads(line[len("VISIBLE_TRACE "):])
        key=r["seed"],r["class"],r["tier"],r["kit"]
        need(key not in rows,"duplicate pair")
        need(r["terminal"] in ("victory","death","draw") and len(r["authority_sha"])==64,"no actual outcome after Authority")
        e=r["events"]
        m=r["applied"]
        need(e["shots_outside_cue"]==e["flank_without_mine"]==0,"hidden action")
        if r["class"]=="counter":
            need(e["seen_reply_cues"]==e["parry"] and e["response_hits"]<=m["reply_commands"]<=e["seen_reply_cues"],
                 "counter responds only to visible cue")
        else:
            need(e["seen_mine_cues"]==e["actual_mines"] and e["mine_hits"]<=e["actual_mines"]<=m["mine_commands"],
                 "trap maneuver followed a visible actual mine")
            need(m["flank_steps"]<=5*e["seen_mine_cues"],"flank repeats without a new observation")
        rows[key]=r
        digest.update((line+"\n").encode())
    need(set(rows)==set(itertools.product(SEEDS,CLASSES,TIERS,KITS)) and pass_count==1, "incomplete matrix")
    for s,c,t in itertools.product(SEEDS,CLASSES,TIERS):
        a,b=[rows[s,c,t,k] for k in KITS]
        for field in ("rank_sha","budget_sha","graph_sha"):
            need(a[field]==b[field],"mismatched pairing "+field)
    for c in CLASSES:
        g=[x for key,x in rows.items() if key[1]==c]
        for key in ("delay_applied","direction_applied"):
            need(sum(x["applied"][key] for x in g)>0,"error not exercised")
    return rows,digest.hexdigest()


def describe(rows):
    for c,t,k in itertools.product(CLASSES,TIERS,KITS):
        g=[rows[s,c,t,k] for s in SEEDS]
        print(c,t,k,dict(Counter(r["terminal"] for r in g)),"damage",sum(r["damage"] for r in g),
              "median ticks",statistics.median(r["ticks"] for r in g),
              "events",{h:sum(r["events"][h] for r in g) for h in g[0]["events"]},
              "applied",{h:sum(r["applied"][h] for r in g) for h in g[0]["applied"]})
    for c,t in itertools.product(CLASSES,TIERS):
        g=[(s,rows[s,c,t,"neutral"],rows[s,c,t,"profile"]) for s in SEEDS]
        print(c,t,"neutral loses/profile wins",[s for s,a,b in g if a["terminal"]!="victory" and b["terminal"]=="victory"],
              "neutral wins/profile loses",[s for s,a,b in g if a["terminal"]=="victory" and b["terminal"]!="victory"])
    print("PASS visible-only schema, stable matched ranks, immutable Core/Authority, no held-out claim")


if __name__=="__main__":
    rows,digest=read(Path(sys.argv[1]))
    print(f"Engineering 8601–8608: {len(rows)} rows; SHA256 {digest}")
    describe(rows)
