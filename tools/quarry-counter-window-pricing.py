"""Engineering only: replay-accounted counter response windows on new 8401–8408."""
from collections import Counter
import hashlib
import itertools
import json
from pathlib import Path
import statistics
import sys

KEYS=("p0_warning","p0_parry","p0_hit","p1_started","p1_warning","p1_parry","p1_hit")
SEEDS=range(8401,8409)
KITS=("neutral","profile")
TIERS=(0,1)
MODES=(False,True)
CAUSES=("hit","range","axis","chosen_skip","terminal_censor","expired_without_legal_swing",
        "legal_swing_without_damage")


def need(ok,label):
    if not ok: raise ValueError(label)


def read(path):
    digest=hashlib.sha256()
    rows={}
    pass_count=0
    for line in path.read_text().splitlines():
        if line=="COUNTER WINDOW PASS": pass_count+=1
        if not line.startswith("COUNTER_WINDOW "):
            if "SCRIPT ERROR:" in line or "BALANCE ERROR" in line: raise ValueError("nonclean log")
            continue
        row=json.loads(line[len("COUNTER_WINDOW "):])
        key=row["seed"],row["tier"],row["earlier"],row["kit"]
        need(key not in rows,"duplicate")
        need(row["terminal"] in ("victory","death","draw") and sum(row["phase_ticks"])==row["boss_ticks"],"wrong actual terminal or clock")
        for w in row["windows"]:
            need(w["start"]<w["until"] and w["end"]>0 and w["cause"] in CAUSES and
                 (w["cause"]=="hit")==bool(w["answer"]), "window accounting")
        need(sum(w["answer"] for w in row["windows"])==row["damage"],"lost actual riposte damage")
        need(row["used_early"]==sum(w["early"] for w in row["windows"]),"early policy trace mismatch")
        if not row["earlier"]:
            need(not row["used_early"],"control should wait")
        rows[key]=row
        digest.update((line+"\n").encode())
    need(set(rows)==set(itertools.product(SEEDS,TIERS,MODES,KITS)) and pass_count==1,"incomplete matrix")
    for s,t in itertools.product(SEEDS,TIERS):
        four=[rows[s,t,on,k] for on,k in itertools.product(MODES,KITS)]
        for field in ("rank_id","budget_sha","graph_sha"):
            need(len({r[field] for r in four})==1,f"not paired: {field}")
        for k in KITS:
            old,new=rows[s,t,False,k],rows[s,t,True,k]
            if not old["declined_early"]:
                need(old["frame_sha"]==new["frame_sha"],"unperturbed negative control drift")
    return rows,digest.hexdigest()


def summary(values):
    return f"{statistics.median(values):g} [{min(values)}, {max(values)}], n={len(values)}" if values else "n=0"


def describe(rows):
    for t,on,k in itertools.product(TIERS,MODES,KITS):
        g=[rows[s,t,on,k] for s in SEEDS]
        print(t,on,k,"outcomes",dict(Counter(r["terminal"] for r in g)),
              "boss ticks",summary([r["boss_ticks"] for r in g]),
              "early/declined",sum(r["used_early"] for r in g),sum(r["declined_early"] for r in g))
        print("  milestones:", {stage:summary([r["stages"][stage] for r in g
                                               if r["stages"][stage] is not None]) for stage in KEYS})
        for ph in (0,1):
            for outcome in ("all","victory","death","draw"):
                ws=[w for r in g if outcome=="all" or r["terminal"]==outcome for w in r["windows"] if w["phase"]==ph]
                if not ws: continue
                print("  phase",ph,outcome,"opened",len(ws),dict(Counter(w["cause"] for w in ws)),
                      "movement target/actor",sum(w["target_moved_off"] for w in ws),sum(w["player_moved_off"] for w in ws),
                      "parry-to-hit",summary([w["attempt"]-w["start"] for w in ws if w["cause"]=="hit"]))
    for t,on in itertools.product(TIERS,MODES):
        g=[(s,rows[s,t,on,"neutral"],rows[s,t,on,"profile"]) for s in SEEDS]
        both=[(s,n,p) for s,n,p in g if n["terminal"]==p["terminal"]=="victory"]
        common=[(s,n,p) for s,n,p in g if n["stages"]["p1_started"] is not None and p["stages"]["p1_started"] is not None]
        first_hits=[p["stages"]["p0_hit"]-n["stages"]["p0_hit"] for _,n,p in g
                    if p["stages"]["p0_hit"] is not None and n["stages"]["p0_hit"] is not None]
        print("profile minus neutral",t,on,"both victories",[(s,p["boss_ticks"]-n["boss_ticks"]) for s,n,p in both],
              "first-hit delta",summary(first_hits))
        print("  common phase2 start delta",summary([p["stages"]["p1_started"]-n["stages"]["p1_started"] for _,n,p in common]),
              "remaining delta",summary([(p["boss_ticks"]-p["stages"]["p1_started"])-(n["boss_ticks"]-n["stages"]["p1_started"])
                                       for _,n,p in both]))
        for s,n,p in both:
            if p["boss_ticks"]-n["boss_ticks"]<150: continue
            def account(row):
                return [(phase,dict(Counter(w["cause"] for w in row["windows"] if w["phase"]==phase))) for phase in (0,1)]
            print("  +150 example",s,"neutral",n["boss_ticks"],n["stages"],account(n),"profile",p["boss_ticks"],p["stages"],account(p))
    print("PASS protocol: engineering only; genuine paired authority; no human/held-out acceptance")


if __name__=="__main__":
    rows,digest=read(Path(sys.argv[1]))
    print(f"Engineering 8401–8408: {len(rows)} rows; SHA256 {digest}")
    describe(rows)
