"""Run locked Quarry engineering or blinded closed seed matrix; never writes product files."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
load = importlib.util.spec_from_file_location("prereg", HERE / "quarry-heldout-preregistration.py")
prereg = importlib.util.module_from_spec(load)
load.loader.exec_module(prereg)
LOCK = HERE / "quarry-heldout-runner-lock.json"
SCRIPT = ROOT / "tests/quarry_holdout_runner.gd"
CORE_GIT = "f89116cba7e5a8dc0a1c84760cb3444eeb1da00e"
ERROR = re.compile(r"SCRIPT ERROR:|(^|\s)ERROR:|^BALANCE ERROR:", re.MULTILINE)


def run_command(*args):
    return subprocess.check_output(args,cwd=ROOT,text=True).strip()


def check_workspace(plan, freeze=True):
    tested_tree = run_command("git", "rev-parse", CORE_GIT + "^{tree}")
    prereg.require(tested_tree==plan["activation"]["main_tree"],"wrong private mirror product tree")
    prereg.require(not run_command("git","diff","--name-only",CORE_GIT,"--","game","data"),
                   "product differs from preregistered source")
    prereg.require(not run_command("git","ls-files","--others","--exclude-standard","--","game","data"),
                   "untracked product inputs")
    godot = os.environ.get("GODOT_BIN","godot")
    prereg.require(run_command(godot,"--version")=="4.8.stable.official.6b1d9928d","wrong engine build")
    if freeze:
        lock=json.loads(LOCK.read_bytes())
        prereg.require(lock["main_sha"]==plan["activation"]["main_sha"] and
                       lock["main_tree"]==plan["activation"]["main_tree"] and lock["manifest_sha256"]==prereg.PLAN_SHA,
                       "runner locks a different preregistration")
        for path, digest in lock["files"].items():
            prereg.require(prereg.sha(ROOT/path)==digest,f"frozen runtime input or runner changed: {path}")
    return godot


def only_locked_spec():
    plan=prereg.read_plan()
    godot=check_workspace(plan)
    return plan,godot


def extract(log,mode,first,last):
    raw=log.read_text()
    prereg.require(not ERROR.search(raw), f"non-clean Godot output at {log}")
    lines=raw.splitlines()
    prereg.require(lines.count(f"HOLDOUT_RANGE_PASS {first} {last}")==1,f"incomplete shard {first}–{last}")
    for value in range(first,last+1):
        prereg.require(lines.count(f"HOLDOUT_SEED_PASS {value} rows=92")==1,f"not all 92 for {value}")
    emitted=[json.loads(line[len("HOLDOUT_ROW "):]) for line in lines if line.startswith("HOLDOUT_ROW ")]
    prereg.require(len(emitted)==92*(last-first+1),f"wrong raw row count for {mode} {first}-{last}")
    return emitted


def shard(godot,plan,mode,lo,hi,out,proof):
    with tempfile.TemporaryDirectory(prefix="quarry-engine-") as tmp:
        env=os.environ.copy()
        env.update({f"XDG_{n}_HOME":str(Path(tmp)/n.lower()) for n in ("CACHE","CONFIG","DATA")})
        log=out/f"{lo}-{hi}.log"
        with log.open("x") as stream:
            child=subprocess.run([godot,"--headless","--path",str(ROOT/"game"),"--script",str(SCRIPT),
                                  "--",mode,str(prereg.PLAN),str(lo),str(hi),str(proof)],
                                 env=env,stdout=stream,stderr=subprocess.STDOUT,check=False)
        if child.returncode:
            sys.stderr.write("\n".join(log.read_text().splitlines()[-4:])+"\n")
            raise RuntimeError(f"Shard {lo}–{hi} stopped. Do not remove the seed or average partial rows.")
        subset=extract(log,mode,lo,hi)
        result=prereg.check_rows(plan,set(range(lo,hi+1)),subset,plan["activation"]["main_sha"])
        print(f"VERIFIED {lo}–{hi}: {result[0]} rows ({result[1]} strata)",flush=True)
        return subset


def serialise(rows):
    return "".join(json.dumps(r,sort_keys=True,ensure_ascii=False,separators=(",",":"))+"\n"
                   for r in sorted(rows,key=lambda r:tuple(r[k] for k in prereg.FIELDS)))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode",choices=("engineering","closed"))
    parser.add_argument("out",type=Path)
    parser.add_argument("--seed",type=int,default=8123,help="Engineering 8101–8199 only.")
    parser.add_argument("--unlock",type=Path,help="Root's exact CI, main, and live-prefix approval.")
    parser.add_argument("--engineering-receipt",type=Path,help="92-row same-runner receipt from engineering mode.")
    parser.add_argument("--jobs",type=int,default=4,choices=range(1,9))
    args=parser.parse_args()
    plan,godot=only_locked_spec()
    lock_sha=prereg.sha(LOCK)
    if args.mode=="engineering":
        prereg.require(8101<=args.seed<=8199 and args.unlock is None,"engineering mode cannot open acceptance seeds")
        bounds=[(args.seed,args.seed)]
    else:
        prereg.require(args.unlock and args.engineering_receipt, "closed run requires exact root approval and engineering receipt")
        approved=json.loads(args.unlock.read_bytes())
        prereg.check_unlock(plan,approved)
        prereg.require(approved.get("runner_lock_sha256")==lock_sha,"root approval must cover this exact runner lock")
        receipt=json.loads(args.engineering_receipt.read_bytes())
        engineering_dump=args.engineering_receipt.parent/"rows.jsonl"
        prereg.require(8101<=receipt["engineering_seed"]<=8199 and receipt["rows"]==92
                       and receipt["runner_lock_sha256"]==lock_sha and receipt["preregister_sha256"]==prereg.PLAN_SHA
                       and engineering_dump.is_file() and prereg.sha(engineering_dump)==receipt["rows_sha256"],
                       "engineering 92-row receipt absent or refers to another runner")
        eng_rows=[json.loads(line) for line in engineering_dump.read_text().splitlines()]
        prereg.check_rows(plan,{receipt["engineering_seed"]},eng_rows,plan["activation"]["main_sha"])
        first,last=plan["seeds"]["first"],plan["seeds"]["last"]
        bounds=[(low,min(low+4,last)) for low in range(first,last+1,5)]
    args.out.mkdir(exist_ok=False)
    capsule=args.out/"ROOT-APPROVAL.json"
    if args.mode=="closed": capsule.write_text(json.dumps(approved,sort_keys=True)+"\n")
    with ThreadPoolExecutor(max_workers=args.jobs if args.mode=="closed" else 1) as pool:
        futures=[pool.submit(shard,godot,plan,"unsealed" if args.mode=="closed" else "engineering",a,b,args.out,capsule)
                 for a,b in bounds]
        rows=[r for f in futures for r in f.result()]
    group={i for lo,hi in bounds for i in range(lo,hi+1)}
    n, pairs=prereg.check_rows(plan,group,rows,plan["activation"]["main_sha"])
    path=args.out/"rows.jsonl"
    path.write_text(serialise(rows))
    receipt={"preregister_sha256":prereg.PLAN_SHA,"runner_lock_sha256":lock_sha,"rows":n,"strata":pairs,
             "main_sha":plan["activation"]["main_sha"],"main_tree":plan["activation"]["main_tree"],
             "rows_sha256":prereg.sha(path)}
    if args.mode=="engineering": receipt["engineering_seed"]=args.seed
    (args.out/"receipt.json").write_text(json.dumps(receipt,sort_keys=True,indent=2)+"\n")
    print(json.dumps(receipt,sort_keys=True))


if __name__=="__main__":
    main()
