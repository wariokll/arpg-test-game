"""Engineering only. Explicitly separates unchanged Authority from the in-memory candidate."""
from collections import Counter
import hashlib
import itertools
import json
from pathlib import Path
import statistics
import sys

SEEDS=range(8501,8513)
TIERS=(0,1)
KITS=("neutral","current","candidate")
CONTROLS={"front_reach":[0,6,6],"side":[6,0,0],"ordinary":[1,1,1]}


def need(ok,label):
    if not ok: raise ValueError(label)


def read(path):
    rows={}
    ctrl={}
    digest=hashlib.sha256()
    completed=0
    for line in path.read_text().splitlines():
        if line.startswith("TWO_ZONE_CONTROL "):
            _,tier,case,values=line.split(" ",3)
            key=int(tier),case
            need(key not in ctrl,"duplicate exact control")
            ctrl[key]=json.loads(values)
        if line=="TWO ZONE TRAINING PASS": completed+=1
        if not line.startswith("TWO_ZONE_ROW "):
            if "SCRIPT ERROR:" in line or "BALANCE ERROR" in line: raise ValueError("nonclean log")
            continue
        r=json.loads(line[len("TWO_ZONE_ROW "):])
        key=r["seed"],r["tier"],r["kit"]
        need(key not in rows,"duplicate pair")
        need(r["terminal"] in ("victory","death","draw") and sum(r["phase_ticks"])==r["ticks"],"no actual terminal")
        need((r["authority_settlement"] is None)==(key[2]=="candidate"), "candidate leaked into live verification or control missing")
        need(all(0<=r["hits"][k]<=r["windows"][k] and
                 r["hits"][k]+r["axis_losses"][k]+r["range_losses"][k]<=r["windows"][k]
                 for k in (0,1)), "combat event windows/damage incoherent")
        if key[2]!="candidate":
            need(not sum(r["candidate_added_hits"]),"unexpected training hit in actual live control")
        rows[key]=r
        digest.update((line+"\n").encode())
    need(set(rows)==set(itertools.product(SEEDS,TIERS,KITS)) and completed==1,"incomplete matrix")
    need(ctrl=={(t,c):v for t in TIERS for c,v in CONTROLS.items()},"golden negative/positive controls drift")
    for s,t in itertools.product(SEEDS,TIERS):
        trio=[rows[s,t,k] for k in KITS]
        n,o,c=trio
        for field in ("rank_sha","budget_sha","graph_sha"):
            need(len({r[field] for r in trio})==1,f"not truly paired: {field}")
        need(c["challenge"]==o["challenge"]!=n["challenge"],"candidate not measured on same actual issued ticket")
        if not sum(c["candidate_added_hits"]):
            need(c["terminal"]==o["terminal"] and c["frame_sha"]==o["frame_sha"]
                 and c["event_sha"]==o["event_sha"],"unaffected-path negative control drift")
    return rows,digest.hexdigest()


def describe(rows):
    for t,k in itertools.product(TIERS,KITS):
        g=[rows[s,t,k] for s in SEEDS]
        counts=lambda f:[[sum(r[f][i] for r in g) for i in [0,1]]]
        terminal=Counter(r["terminal"] for r in g)
        print(t,k,dict(terminal),"windows",*counts("windows"),"hits",*counts("hits"),
              "axis losses",*counts("axis_losses"),"range losses",*counts("range_losses"),
              "candidate-only hits",*counts("candidate_added_hits"),"damage",sum(r["damage"] for r in g),
              "median ticks",statistics.median(r["ticks"] for r in g))
    for t in TIERS:
        touched=[s for s in SEEDS if sum(rows[s,t,"candidate"]["candidate_added_hits"])]
        print(t,"new hits per matched seed:",[
              (s,rows[s,t,"current"]["terminal"],rows[s,t,"candidate"]["terminal"],
               rows[s,t,"candidate"]["damage"]-rows[s,t,"current"]["damage"],
               rows[s,t,"candidate"]["ticks"]-rows[s,t,"current"]["ticks"]) for s in touched])
    print("PASS phase accounting, identical early controller/ranks, unchanged live controls, candidate is training-only")


if __name__=="__main__":
    rows,digest=read(Path(sys.argv[1]))
    print(f"Engineering 8501–8512: {len(rows)} rows; SHA256 {digest}")
    describe(rows)
