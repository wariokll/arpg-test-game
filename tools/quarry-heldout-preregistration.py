"""Frozen preregistration manifest/coverage validator. Never executes game code."""
import argparse
import hashlib
import itertools
import json
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PLAN = ROOT / "tools/quarry-heldout-preregistration-v1.json"
PLAN_SHA = "50cd329e13206af0343d5abf9760e518f223063fc8291fed01561bdef13e13a8"
CLASSES = ("counter", "trapper")
HEX40 = re.compile(r"[0-9a-f]{40}")
HEX64 = re.compile(r"[0-9a-f]{64}")
FIELDS = ("seed", "origin", "condition", "route", "input_role", "kit")
COUNT_FIELDS = ("ticks", "boss_damage_total", "boss_profile_damage", "profile_opportunities",
                "retained_new_bases", "first_signature", "pending_lost", "wear")
TERMINALS = ("boss_victory", "evacuated", "death_before_boss", "death_at_boss", "draw_unresolved")
# Authority error or a truncated recording is failure to collect, never an apparent loss.
NORMAL_EXIT = {"beacon_exit", "elite_exit"}
GITHUB_RUN = re.compile(r"https://github\.com/wariokll/arpg-test-game/actions/runs/[1-9][0-9]*(?:/job/[1-9][0-9]*)?")


def require(ok, label):
    if not ok:
        raise ValueError(label)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_plan():
    require(sha(PLAN) == PLAN_SHA, "preregistration changed; do not unlock this holdout")
    spec = json.loads(PLAN.read_bytes())
    policy = spec["input"]
    require(sha(ROOT / policy["policy_source"]) == policy["policy_source_sha256"],
            "frozen controller file changed; review before execution, never after seeing holdout")
    return spec


def design(spec, seeds):
    return {
        (s, c, condition["name"], r, p, k): condition
        for condition in spec["conditions"]
        for s, c, r, p, k in itertools.product(seeds, CLASSES, condition["plans"], condition["inputs"], condition["kits"])
    }


def check_unlock(spec,p):
    require(p.get("preregister_sha256") == PLAN_SHA and p.get("policy_sha256")==spec["input"]["policy_source_sha256"],
            "root approval is for a different protocol/controller")
    head = p.get("main_sha", "")
    require(isinstance(head, str) and HEX40.fullmatch(head) and head==spec["activation"]["main_sha"]
            and p.get("main_tree")==spec["activation"]["main_tree"] and p.get("main_verified_by_root") is True,
            "exact published main SHA and actual root verification are required")
    require(p.get("analysis_only_not_published_by_harness") is True and p.get("holdout_unopened_before_approval") is True,
            "root must attest the blind gate and no harness publishing")
    jobs = p.get("ci_jobs", {})
    require(set(jobs)==set(spec["activation"]["ci_jobs"]), "native/source checks incomplete")
    for named, job in jobs.items():
        link = job.get("url", "")
        require(job.get("head_sha")==head and job.get("workflow")==spec["activation"]["ci_workflow"]
                and job.get("repository")=="wariokll/arpg-test-game" and job.get("conclusion")=="success"
                and isinstance(link, str) and GITHUB_RUN.fullmatch(link), f"native CI {named} not tied to the exact SHA")
    proof = p.get("live_prefix_checks", {})
    require(set(proof)==set(spec["activation"]["required_live_prefixes"]), "missing live signature evidence")
    for check, evidence in proof.items():
        require(evidence.get("main_sha")==head and evidence.get("pass") is True
                and hex_match(evidence.get("evidence_sha256"), HEX64), f"unverified live signature check: {check}")
    return head


def hex_match(s, rx):
    return isinstance(s,str) and rx.fullmatch(s) is not None


def check_rows(spec, seed_set, records, head):
    expected = design(spec, seed_set)
    rows = {}
    groups = defaultdict(list)
    prereq = defaultdict(set)
    fixture_stock = defaultdict(set)
    frozen_graph = defaultdict(set)
    selected_across = defaultdict(set)
    for row in records:
        require(isinstance(row, dict) and set(FIELDS).issubset(row), "malformed evidence row")
        key = tuple(row[k] for k in FIELDS)
        require(key in expected and key not in rows, f"foreign or duplicate arm: {key}")
        condition = expected[key]
        s,c,case,route,policy,kit = key
        require(type(s) is int and s in seed_set, "wrong or coerced seed")
        require(row.get("main_sha")==head and row.get("main_tree")==spec["activation"]["main_tree"] and row.get("preregister_sha256")==PLAN_SHA and
                row.get("policy_sha256")==spec["input"]["policy_source_sha256"], f"mixed provenance in {key}")
        require(row.get("tier")==condition["tier"] and type(row["tier"]) is int and
                row.get("policy_id")==spec["input"][policy][c] and row.get("collection")==condition["collection"]
                and row.get("insurance")==condition["insurance"],f"treatment drift: {key}")
        require(row.get("run_id")==f"quarry_holdout_{s}" and hex_match(row.get("graph_sha256"),HEX64)
                and hex_match(row.get("focal_authority_inputs_sha256"),HEX64)
                and hex_match(row.get("authority_evidence_sha256"),HEX64), f"invalid route seed/run/replay metadata: {key}")
        require(row.get("outcome") in TERMINALS and row.get("accepted_authority_replay") is True and
                type(row.get("boss_reached")) is bool and type(row.get("contract_wins")) is int and
                row["contract_wins"]==int(row["outcome"]=="boss_victory"), f"unauthentic terminal: {key}")
        boss = row["boss_reached"]
        require(not (row["outcome"] in ("boss_victory","death_at_boss") and not boss)
                and not (row["outcome"]=="death_before_boss" and boss), f"wrong boss reach: {key}")
        require(route not in NORMAL_EXIT or not (boss or row["contract_wins"]), f"early route credited contract {key}")
        require(all(type(row.get(k)) is int and row[k]>=0 for k in COUNT_FIELDS)
                and row["boss_profile_damage"]<=row["boss_damage_total"], f"invalid measurements: {key}")
        require(boss or not any(row[k] for k in ("boss_damage_total","boss_profile_damage","profile_opportunities")),
                f"boss damage without encounter: {key}")
        require(row["first_signature"] in (0,1), "first signature counted twice")
        require(row.get("observed_successor_utility") in ("measured", "unmeasured"), "loot proxy passed as utility")
        require(row.get("successor_seed")==s+spec["successor_probe"]["seed_offset"]
                if row["observed_successor_utility"]=="measured" else row.get("successor_seed") is None,
                "successor input not from the predeclared draw")
        require(hex_match(row.get("successor_evidence_sha256"),HEX64) if row["observed_successor_utility"]=="measured"
                else row.get("successor_evidence_sha256") is None, "missing or mislabeled successor task")
        require(row.get("pre_farm_seed_ids") == ([s+20000,s+40000] if route=="farm_twice_then_direct" else []),
                f"substitution of paired farm draws: {key}")
        if condition["collection"]=="qualified":
            require(hex_match(row.get("qualification_sha256"),HEX64),f"no genuine prerequisite: {key}")
            prereq[(s,c)].add(row["qualification_sha256"])
        else:
            require(row.get("qualification_sha256") is None, f"fresh kit includes previous clear: {key}")
        require(hex_match(row.get("starting_collection_sha256"),HEX64),f"missing starting collection: {key}")
        fixture_stock[s,c,condition["collection"]].add(row["starting_collection_sha256"])
        selected = row.get("selected_instance")
        active = row.get("active_rule")
        items = spec["input"]["build_slots"]
        expected_base = {"empty":None,"neutral":items["neutral"],"profile":items[c],
                         "offspec":items["trapper" if c=="counter" else "counter"]}[kit]
        require(row.get("selected_base")==expected_base, f"wrong selected item: {key}")
        if kit=="empty":
            require(selected is None and row.get("budget_sha256") is None and row.get("rating")==0 and condition["tier"]==0,
                    f"empty or illegal empty threat arm: {key}")
        else:
            require(hex_match(selected,HEX64) and hex_match(row.get("budget_sha256"),HEX64)
                    and row.get("rating")==8, f"missing actual rated item: {key}")
        require(active==(spec["input"]["profile_rules"][c] if kit=="profile" else None), f"live signature not present or leaked: {key}")
        groups[key[:-1]].append(row)
        frozen_graph[s].add(row["graph_sha256"])
        selected_across[s,c,condition["collection"],kit].add((selected, row.get("budget_sha256")))
        rows[key] = row
    if len(rows) != len(expected):
        missing = sorted(expected.keys() - rows.keys())
        raise ValueError(f"{len(missing)} planned arms missing; first: {missing[:5]!r}. No estimate may drop them.")
    for key, group in groups.items():
        require(len({r["graph_sha256"] for r in group})==1, f"seed pair has different graph: {key}")
        kits = [r for r in group if r["kit"]!="empty"]
        if len(kits)>1:
            require(len({r["budget_sha256"] for r in kits})==1 and
                    len({r["selected_instance"] for r in kits})==len(kits),f"not different equal-budget items: {key}")
    require(all(len(h)==1 for h in frozen_graph.values()), "focal seed changes graph across route or class arms")
    require(all(len(h)==1 for h in selected_across.values()), "equipment or budget changes between route/threat pairs")
    require(all(len(h)==1 for h in prereq.values()), "same seed/class pair split qualification history")
    require(all(len(h)==1 for h in fixture_stock.values()), "same seed/class collection splits before the experiment")
    return len(rows), len(groups)


def selftest(spec):
    """Metadata-only. Toy seed is outside release range, no Game, RNG or real traces."""
    fake_sha = hashlib.sha256(b"structural fixture, not a played result").hexdigest()
    head = "b"*40
    # Deliberately separate toy snapshot for selftest, not the published main.
    spec = spec | {"activation": spec["activation"] | {"main_sha":head,"main_tree":"e"*40}}
    seed = -7
    items = spec["input"]["build_slots"]
    records=[]
    for key, condition in design(spec, [seed]).items():
        s,c,case,route,p,k = key
        selected_base = {"empty":None,"neutral":items["neutral"],"profile":items[c],
                         "offspec":items["counter" if c=="trapper" else "trapper"]}[k]
        records.append(dict(zip(FIELDS,key), main_sha=head, main_tree=spec["activation"]["main_tree"], preregister_sha256=PLAN_SHA,
            policy_sha256=spec["input"]["policy_source_sha256"], policy_id=spec["input"][p][c],
            tier=condition["tier"],collection=condition["collection"],insurance=condition["insurance"],
            run_id=f"quarry_holdout_{s}",graph_sha256=fake_sha,focal_authority_inputs_sha256=fake_sha,
            authority_evidence_sha256=fake_sha,outcome="evacuated" if route in NORMAL_EXIT else "death_before_boss",
            accepted_authority_replay=True,boss_reached=False,contract_wins=0,
            observed_successor_utility="unmeasured",successor_evidence_sha256=None,
            pre_farm_seed_ids=[s+20000,s+40000] if route=="farm_twice_then_direct" else [],
            qualification_sha256=fake_sha if condition["collection"]=="qualified" else None,
            starting_collection_sha256=fake_sha,selected_base=selected_base,
            selected_instance=hashlib.sha256(k.encode()).hexdigest() if selected_base else None,
            budget_sha256=fake_sha if selected_base else None,rating=8 if selected_base else 0,
            active_rule=spec["input"]["profile_rules"][c] if k=="profile" else None,
            **dict.fromkeys(COUNT_FIELDS,0)))
    require(check_rows(spec,{seed},records,head)[0]==len(records), "valid toy matrix rejected")
    targets = [records[1:], records+[records[0]], [records[0]|{"main_sha":"c"*40}]+records[1:]]
    profile_index=next(i for i,r in enumerate(records) if r["kit"]=="profile")
    neutral_index=next(i for i,r in enumerate(records) if r["kit"]=="neutral")
    for i, patch in [(profile_index,{"active_rule":None}),
                     (neutral_index,{"budget_sha256":"a"*64}),
                     (neutral_index,{"graph_sha256":"a"*64}),
                     (neutral_index,{"starting_collection_sha256":"a"*64})]:
        bad = records.copy()
        bad[i] = bad[i]|patch
        targets.append(bad)
    for bad in targets:
        try:
            check_rows(spec,{seed},bad,head)
        except ValueError:
            continue
        raise RuntimeError("negative coverage test accepted")
    empty_gate_rejected=False
    try:
        check_unlock(spec,{})
    except ValueError:
        empty_gate_rejected=True
    require(empty_gate_rejected,"empty authority approved")
    toy_gate = {"preregister_sha256":PLAN_SHA,"policy_sha256":spec["input"]["policy_source_sha256"],
        "main_sha":head,"main_tree":spec["activation"]["main_tree"],"main_verified_by_root":True,"analysis_only_not_published_by_harness":True,
        "holdout_unopened_before_approval":True,
        "ci_jobs":{job:{"head_sha":head,"workflow":spec["activation"]["ci_workflow"],
                         "repository":"wariokll/arpg-test-game","conclusion":"success",
                         "url":"https://github.com/wariokll/arpg-test-game/actions/runs/1"}
                   for job in spec["activation"]["ci_jobs"]},
        "live_prefix_checks":{k:{"main_sha":head,"pass":True,"evidence_sha256":fake_sha}
                              for k in spec["activation"]["required_live_prefixes"]}}
    require(check_unlock(spec,toy_gate)==head,"correct fixture unlock incorrectly rejected")
    toy_gate["ci_jobs"]["windows-source"]["head_sha"]="a"*40
    try:
        check_unlock(spec,toy_gate)
    except ValueError:
        print(f"Metadata fixture only: admitted {len(records)} toy rows; rejected {len(targets)} invalid matrices and 2 invalid unlocks.")
        return
    raise RuntimeError("mismatched native run approved")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--selftest",action="store_true")
    parser.add_argument("--coverage",type=Path)
    parser.add_argument("--root-unlock",type=Path)
    args = parser.parse_args()
    spec = read_plan()
    seeds = set(range(spec["seeds"]["first"],spec["seeds"]["last"]+1))
    require(len(seeds)==spec["seeds"]["independent_units"]==100, "holdout must keep all 100 independent seed pairs")
    print(f"Frozen preregistration SHA256 {PLAN_SHA}; policy source SHA256 {spec['input']['policy_source_sha256']}.")
    print(f"Planned {len(design(spec,seeds))} rows across 100 unique seeds. This utility does not launch the game.")
    if args.selftest:
        selftest(spec)
    if args.coverage is not None:
        require(args.root_unlock is not None, "locked: exact main and successful native CI have not been attested")
        head = check_unlock(spec,json.loads(args.root_unlock.read_bytes()))  # Approval BEFORE opening evidence.
        rows = [json.loads(line) for line in args.coverage.read_text().splitlines() if line.strip()]
        n,g = check_rows(spec,seeds,rows,head)
        print(f"Coverage only: {n} rows / {g} pair strata, 100 independent seeds. No gameplay or claim was reproduced by this checker.")
    elif args.root_unlock is not None:
        parser.error("--root-unlock requires --coverage")


if __name__ == "__main__":
    main()
