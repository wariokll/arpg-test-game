#!/usr/bin/env python3
"""Protocol rehearsal/analyser; never collects desktop frames or inputs."""
import argparse
import json
import math
from pathlib import Path
import tempfile

BUDGET_NS = 16_666_667
SOURCES = {"headless_rehearsal", "windows_etw", "linux_wayland"}


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def ts(value):
    return type(value) is int and value >= 0


def score(header, rows):
    require(isinstance(header, dict), "capture header required")
    require(header.get("schema") == "first_present_v1", "unknown trace schema")
    require(header.get("source") in SOURCES, "unknown declared trace source")
    clock = header.get("clock_id")
    require(isinstance(clock, str) and clock, "clock id required")
    planned = header.get("planned_ids")
    require(isinstance(planned, list) and planned and all(isinstance(x, str) and x for x in planned)
            and len(set(planned)) == len(planned), "plan must list distinct marker/input IDs")
    planned_set = set(planned)
    used_samples, used_presents = set(), set()
    first_latencies = []
    statuses = {"hit":0, "miss":0, "unknown":0}
    reason_counts = {"deadline_without_present":0, "boundary_uncertain":0, "uncorrelated":0, "censored":0, "missing_row":0}
    for row in rows:
        require(isinstance(row, dict), "sample must be an object")
        ident = row.get("sample_id")
        require(isinstance(ident, str) and ident in planned_set and ident not in used_samples,
                "unexpected or repeated sample")
        used_samples.add(ident)
        require(row.get("clock_id") == clock, "unreconciled clock")
        src, ack, until = (row.get(k) for k in ("input_ns","wal_ack_ns","watch_end_ns"))
        require(ts(src) and ts(until) and src <= until and
                (ack is None or ts(ack) and src <= ack <= until), "invalid input/ACK/window time")
        e = row.get("error_bound_ns")
        require(ts(e), "calibration uncertainty required")
        complete, candidates = (row.get(k) for k in ("complete", "candidates"))
        require(type(complete) is bool and isinstance(candidates, list), "observation coverage required")
        frames = set()
        shown_times = []
        for candidate in candidates:
            require(isinstance(candidate, dict), "frame candidate must be an object")
            require(candidate.get("marker_id") == ident, "unproven marker correlation")
            submit, resolved = (candidate.get(k) for k in ("submit_ns","resolve_ns"))
            require(ack is not None and ts(submit) and ts(resolved) and ack <= submit <= resolved <= until,
                    "marker before validated ACK or impossible frame timing")
            frame = candidate.get("frame_id")
            require(isinstance(frame,str) and frame and frame not in frames, "unknown or repeated frame")
            frames.add(frame)
            status = candidate.get("status")
            require(status in ("presented","discarded"), "candidate confirmation not recognized")
            present_id = candidate.get("present_id")
            if status == "presented":
                require(isinstance(present_id, str) and present_id and present_id not in used_presents,
                        "presentation must map to this unique probe")
                used_presents.add(present_id)
                shown_times.append(resolved)
            else:
                require(present_id is None, "discarded frame must not have a displayed id")
        if not complete:
            statuses["unknown"] += 1
            reason_counts["uncorrelated"] += 1
        elif shown_times:
            latency = min(shown_times)-src
            first_latencies.append(latency)
            if latency-e > BUDGET_NS:
                statuses["miss"] += 1
            elif latency+e <= BUDGET_NS:
                statuses["hit"] += 1
            else:
                statuses["unknown"] += 1
                reason_counts["boundary_uncertain"] += 1
        elif until-src-e >= BUDGET_NS:
            statuses["miss"] += 1
            reason_counts["deadline_without_present"] += 1
        else:
            statuses["unknown"] += 1
            reason_counts["censored"] += 1
    absent = len(planned)-len(used_samples)
    statuses["unknown"] += absent
    reason_counts["missing_row"] += absent
    first_latencies.sort()
    percentiles = {f"p{int(p*100)}":first_latencies[math.ceil(p*len(first_latencies))-1]
                   for p in (0.50,0.95,0.99)} if first_latencies else {}
    return {"source_declared":header["source"],"planned":len(planned),"confirmed_first_presents":len(first_latencies),
            "presented_only_point_ns":percentiles,"over_budget_counts":statuses,"details":reason_counts,
            "definite_miss_percent":round(100*statuses["miss"]/len(planned), 3),
            "possible_miss_percent":round(100*(statuses["miss"]+statuses["unknown"])/len(planned), 3),
            "acceptance":"not_evaluated", "budget_ns":BUDGET_NS}


def read_trace(path):
    with path.open(encoding="utf-8") as fh:
        data = [json.loads(line) for line in fh if line.strip()]
    require(bool(data), "empty capture")
    return score(data[0], data[1:])


def rehearsal():
    planned = ["fast","exact","drop_then","uncertain","short_watch","long_watch","unjoined","missing"]
    head = {"schema":"first_present_v1","source":"headless_rehearsal","clock_id":"fake_monotonic_ns",
            "planned_ids":planned}

    def row(ident, arrival=None, error=0, complete=True, until=60_000_000, dropped=False):
        frame = {"status":"presented","marker_id":ident,"submit_ns":3_000_000,"frame_id":"draw-"+ident,
                 "present_id":"fake-present-"+ident,"resolve_ns":arrival}
        candidates = [frame] if arrival is not None else []
        if dropped:
            candidates.insert(0, {"status":"discarded","marker_id":ident,"submit_ns":2_500_000,
                                  "frame_id":"drop-"+ident,"present_id":None,"resolve_ns":7_000_000})
        return {"sample_id":ident,"clock_id":head["clock_id"],"input_ns":0,"wal_ack_ns":2_000_000,
                "watch_end_ns":until,"error_bound_ns":error,"complete":complete,"candidates":candidates}

    records = [
        row("fast",8_000_000), row("exact",BUDGET_NS), row("drop_then",25_000_000,dropped=True),
        row("uncertain",BUDGET_NS,500), row("short_watch",until=9_000_000), row("long_watch"),
        row("unjoined",6_000_000,complete=False),
    ]
    with tempfile.TemporaryDirectory(prefix="arpg-present-rehearsal-") as directory:
        path = Path(directory)/"markers.jsonl"
        with path.open("w",encoding="utf-8") as fh:
            for entry in [head,*records]:
                fh.write(json.dumps(entry)+"\n")
        result = read_trace(path)
    require(result["over_budget_counts"]=={"hit":2,"miss":2,"unknown":4}, "wrong censoring or deadline counts")
    require(result["confirmed_first_presents"]==4 and result["presented_only_point_ns"] ==
            {"p50":BUDGET_NS,"p95":25_000_000,"p99":25_000_000}, "wrong first-present or percentile")
    require(result["definite_miss_percent"]==25 and result["possible_miss_percent"]==75, "wrong bounds")
    bad_pre_ack = row("fast",8_000_000)
    bad_pre_ack["wal_ack_ns"] = 4_000_000
    bad_marker = row("fast",8_000_000)
    bad_marker["candidates"][0]["marker_id"]="different-pixel"
    different_clock = row("fast",8_000_000)
    different_clock["clock_id"]="unmapped_qpc"
    for bad in ([bad_pre_ack], [bad_marker], [different_clock], [records[0],records[0]]):
        try:
            score(head,bad)
        except ValueError:
            continue
        raise ValueError("invalid test data unexpectedly passed")
    print(json.dumps(result,sort_keys=True))
    print("PRESENT TRACE REHEARSAL PASS synthetic markers only; no native display or FPS measured")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    mode = cli.add_mutually_exclusive_group(required=True)
    mode.add_argument("--rehearse",action="store_true")
    mode.add_argument("--input",type=Path)
    args = cli.parse_args()
    if args.rehearse:
        rehearsal()
    else:
        try:
            print(json.dumps(read_trace(args.input),sort_keys=True))
        except (OSError,ValueError) as error:
            cli.exit(2,f"input-present trace rejected: {error}\n")
