"""Read verified completed evidence only; describe conditional input models, not people."""
import argparse
from collections import Counter, defaultdict
import hashlib
import importlib.util
import json
from pathlib import Path
import random
import statistics
import sys

sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
load=importlib.util.spec_from_file_location("prereg",HERE/"quarry-heldout-preregistration.py")
prereg=importlib.util.module_from_spec(load)
load.loader.exec_module(prereg)


def mean(values): return statistics.mean(values)
def pct(x): return f"{100*x:.2f}"
def interval(xs):
    a=sorted(xs)
    return a[int(.025*len(a))-1],a[int(.975*len(a))-1]


def boot(a,b, fn, plan):
    rng=random.Random(plan["thresholds"]["bootstrap_seed"])
    result=fn(a,b)
    sims=[]
    for _ in range(plan["thresholds"]["multiple_seeds_bootstrap_repeats"]):
        ii=rng.choices(range(len(a)),k=len(a))
        val=fn([a[i] for i in ii],[b[i] for i in ii])
        if val is not None: sims.append(val)
    return result, interval(sims) if len(sims)>=1000 else None


def fstat(x): return "unmeasured" if x is None else f"{x:.2f}"
def show(result):
    point,band=result
    return fstat(point)+(f" [{band[0]:.2f}, {band[1]:.2f}]" if band else " [no informative CI]")


def win_delta(a,b): return 100*(mean([r["contract_wins"] for r in a])-mean([r["contract_wins"] for r in b]))


def ratio(records, numerator, denominator):
    div=sum(r[denominator] for r in records)
    return sum(r[numerator] for r in records)/div if div else None


def ratio_gain(a,b):
    v=ratio(a,"boss_profile_damage","profile_opportunities")
    base=ratio(b,"boss_profile_damage","profile_opportunities")
    return 100*(v/base-1) if base and v is not None else None


def absolute_profile(a,b):
    x=ratio(a,"boss_profile_damage","profile_opportunities")
    y=ratio(b,"boss_profile_damage","profile_opportunities")
    return x-y if x is not None and y is not None else None


def share(records):
    answer=ratio(records,"boss_profile_damage","boss_damage_total")
    return 100*answer if answer is not None else None


def share_delta(a,b):
    x,y=share(a),share(b)
    return x-y if x is not None and y is not None else None


def mean_delta(a,b,key): return mean([r[key] for r in a])-mean([r[key] for r in b])


def novelty_delta(a,b):
    x=ratio(a,"retained_new_bases","ticks")
    y=ratio(b,"retained_new_bases","ticks")
    return 1000*(x-y) if x is not None and y is not None else None


def pair_utility(a,b):
    # Both arms have a real matched trial; do not make a rate across the invalid ones.
    paired=[(r["successor"]["swap_win"]-r["successor"]["keep_win"],
             x["successor"]["swap_win"]-x["successor"]["keep_win"])
            for r,x in zip(a,b) if r["observed_successor_utility"]==x["observed_successor_utility"]=="measured"]
    return (len(paired),100*mean([r-x for r,x in paired])) if paired else (0,None)


def print_main(groups,c,plan):
    thresholds=plan["thresholds"]
    def fetch(case,route,policy,kit): return groups[c,case,route,policy,kit]
    print(c.upper(), "model",plan["input"]["primary"][c])
    new=fetch("mandatory_fresh","direct","primary","empty")
    wins=sum(r["contract_wins"] for r in new)
    print("first clear zero kit:",wins,"/100; conditional model threshold",wins>=thresholds["mandatory_fresh_class_wins_of_100_min"])
    for case in ("mastered_direct","voluntary_direct"):
        a=fetch(case,"direct","primary","profile")
        b=fetch(case,"direct","primary","neutral")
        print(case,"profile / neutral wins:",sum(r["contract_wins"] for r in a),sum(r["contract_wins"] for r in b),
              "delta pp:",show(boot(a,b,win_delta,plan)))
        print("profile/neutral damage per opportunity:",fstat(ratio(a,"boss_profile_damage","profile_opportunities")),
              fstat(ratio(b,"boss_profile_damage","profile_opportunities")),
              "absolute delta:",show(boot(a,b,absolute_profile,plan)),"relative %:",show(boot(a,b,ratio_gain,plan)))
        print("profile/neutral damage share %:",fstat(share(a)),fstat(share(b)),
              "delta pp:",show(boot(a,b,share_delta,plan)))
        if case=="mastered_direct":
            empty=fetch(case,"direct","primary","empty")
            ablated=fetch(case,"direct","ablation","profile")
            print("mastered profile - empty pp:",show(boot(a,empty,win_delta,plan)),
                  "threshold/cap:",win_delta(a,empty)>=thresholds["mastered_profile_vs_empty_win_gain_percentage_points_min"],
                  sum(r["contract_wins"] for r in a)<=thresholds["mastered_profile_win_percent_max"])
            print("mastered primary - ablation same gear pp:",show(boot(a,ablated,win_delta,plan)))
    direct=fetch("mastered_direct","direct","primary","profile")
    early=fetch("mastered_routes","beacon_exit","primary","profile")
    farm=fetch("mastered_routes","farm_twice_then_direct","primary","profile")
    print("beacon - direct new bases / 1000 active ticks:",show(boot(early,direct,novelty_delta,plan)))
    matched=[(x,y) for x,y in zip(farm,direct) if x["contract_wins"] and y["contract_wins"]]
    print("farm - direct: focal clear on both arms",len(matched),
          "beats direct, conditional among both clears:",
          sum(x["ticks"]<y["ticks"] for x,y in matched),
          "tick delta median:",statistics.median([x["ticks"]-y["ticks"] for x,y in matched]) if matched else "unmeasured")
    print("beacon vs direct successor eligible pairs, paired conditional win-effect delta pp:", pair_utility(early,direct))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out",type=Path)
    args=parser.parse_args()
    p=prereg.read_plan()
    receipt=json.loads((args.out/"receipt.json").read_bytes())
    proof=json.loads((args.out/"ROOT-APPROVAL.json").read_bytes())
    head=prereg.check_unlock(p,proof)
    lock_sha=prereg.sha(HERE/"quarry-heldout-runner-lock.json")
    data_file=args.out/"rows.jsonl"
    prereg.require(receipt["rows"]==9200 and receipt["runner_lock_sha256"]==proof.get("runner_lock_sha256")==lock_sha
                   and receipt["rows_sha256"]==prereg.sha(data_file),"no validated frozen complete capture")
    rows=[json.loads(line) for line in data_file.read_text().splitlines()]
    seeds=set(range(p["seeds"]["first"],p["seeds"]["last"]+1))
    prereg.check_rows(p,seeds,rows,head)
    groups=defaultdict(list)
    for r in sorted(rows,key=lambda a:a["seed"]):
        groups[r["origin"],r["condition"],r["route"],r["input_role"],r["kit"]].append(r)
    print("Exact authority simulation, fixed named models. No humans; conditional thresholds only; intervals descriptive.")
    print("Preregister",prereg.PLAN_SHA,"rows",receipt["rows_sha256"],"CI uses common 100 seed indices per comparison.")
    for c in ("counter","trapper"): print_main(groups,c,p)
    print("Secondary matrix: class condition route policy kit | win/death before/death boss/draw/evac | phase2 | ticks median | new bases/1k | lost/wear | successor measured")
    for group,r in sorted(groups.items()):
        cnt=Counter(x["outcome"] for x in r)
        outcomes="/".join(str(cnt[k]) for k in ("boss_victory","death_before_boss","death_at_boss","draw_unresolved","evacuated"))
        novelty=ratio(r,"retained_new_bases","ticks")
        print(" ".join(group),"|",outcomes,"|",sum(1 in x["boss_phases"] for x in r),"|",statistics.median([x["ticks"] for x in r]),
              "|",fstat(None if novelty is None else novelty*1000),"|",sum(x["pending_lost"] for x in r),sum(x["wear"] for x in r),
              "|",sum(x["observed_successor_utility"]=="measured" for x in r))


if __name__=="__main__":
    main()
