"""Summarize new engineering paired caps. This does not read the previous holdout."""
import hashlib
import itertools
import json
from pathlib import Path
import statistics
import sys

CLASSES=("counter","trapper")
TIERS=(0,1)
ARMS=("plain","geometry","axis_only","timing_only")
KITS=("neutral","profile")
PRIMARY=("plain","geometry")


def check(ok,label):
    if not ok: raise ValueError(label)


def load(path,first,last):
    check(8301<=first<=last<=8399,"engineering only")
    rows={}
    h=hashlib.sha256()
    completed=0
    for line in path.read_text().splitlines():
        if line=="GEOMETRY ENGINEERING PASS": completed+=1
        if not line.startswith("GEOMETRY_ENGINEERING "):
            if "SCRIPT ERROR:" in line or "BALANCE ERROR" in line: raise ValueError("nonclean log")
            continue
        x=json.loads(line[len("GEOMETRY_ENGINEERING "):])
        key=x["seed"],x["class"],x["tier"],x["strategy"],x["kit"]
        check(key not in rows,"duplicate pair")
        check(x["terminal"]==x["verdict"] and x["terminal"] in ("victory","death","draw"),"unsettled")
        check(x["rules"]==([] if x["kit"]=="neutral" else ["counterpulse" if x["class"]=="counter" else "trap_fan"]),
              "real geometry rule not active as assigned")
        rows[key]=x
        h.update((line+"\n").encode())
    expected=set(itertools.product(range(first,last+1),CLASSES,TIERS,ARMS,KITS))
    check(set(rows)==expected and completed==1,"incomplete matrix")
    for s,c,t in itertools.product(range(first,last+1),CLASSES,TIERS):
        families=[rows[s,c,t,a,k] for a,k in itertools.product(ARMS,KITS)]
        for field in ("base_rank_domain","budget_sha","graph_sha"):
            check(len({x[field] for x in families})==1,f"not truly paired: {field}")
    return rows,h.hexdigest()


def describe(rows,first,last):
    for c,t in itertools.product(CLASSES,TIERS):
        outcomes={}
        print(c,t,"strategy kit win/death/draw damage counters")
        for a,k in itertools.product(ARMS,KITS):
            g=[rows[s,c,t,a,k] for s in range(first,last+1)]
            d=[sum(x["terminal"]==o for x in g) for o in ("victory","death","draw")]
            outcomes[a,k]=d[0]
            print(a,k,"/".join(map(str,d)),sum(x["boss_damage"] for x in g), "ticks_median",
                  statistics.median(x["boss_ticks"] for x in g), "diag",
                  {key:sum(x["diag"][key] for x in g) for key in g[0]["diag"] if
                   sum(x["diag"][key] for x in g)})
        w=lambda a,k: outcomes[a,k]
        interaction=(w("geometry","profile")-w("plain","profile"))-(w("geometry","neutral")-w("plain","neutral"))
        print("primary 2x2 win-count interaction:",interaction,"engineering pairs, not held-out or human")
    return "PASS exact paired rank labels / rules / equal budgets / 2x2 plus diagnostic strata"


if __name__=="__main__":
    lo,hi=map(int,sys.argv[2:])
    records,digest=load(Path(sys.argv[1]),lo,hi)
    print(f"Engineering {lo}–{hi}; {len(records)} rows, SHA256 {digest}")
    print(describe(records,lo,hi))
