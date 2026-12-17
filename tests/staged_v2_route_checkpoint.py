#!/usr/bin/env python3
"""Linux-only SQLite checkpoint/SIGKILL test; never opens game user data."""
import hashlib
import json
import multiprocessing as mp
import os
from pathlib import Path
import re
import select
import signal
import sqlite3
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT_BIN", "godot")
ARGS = [GODOT, "--headless", "--path", str(ROOT / "game"), "--script",
        str(ROOT / "tests/staged_v2_route_checkpoint.gd"), "--"]
SHA = re.compile(r"[a-f0-9]{64}\Z")
SCHEMA = """
CREATE TABLE ck (scope TEXT PRIMARY KEY NOT NULL, origin TEXT NOT NULL,
    tick INTEGER NOT NULL CHECK(tick BETWEEN 1 AND 3600),
    held INTEGER NOT NULL CHECK(held BETWEEN 0 AND 6),
    head TEXT NOT NULL, prefix BLOB NOT NULL CHECK(length(prefix)=tick*7)
) STRICT;
"""


def connect(path):
    # This isolated schema is solely for this test. Never use a pre-existing
    # filesystem or ordinary profile root as the path.
    db = sqlite3.connect(path, isolation_level=None, timeout=4)
    db.execute("PRAGMA journal_mode=DELETE")
    db.execute("PRAGMA synchronous=FULL")
    return db


def parse(obj):
    assert set(obj) == {"head","tick","held","scope","prefix","origin"}
    assert obj["origin"] in {"counter","trapper"} and SHA.fullmatch(obj["scope"]) and SHA.fullmatch(obj["head"])
    assert type(obj["tick"]) is int and type(obj["held"]) is int
    wire = bytes.fromhex(obj["prefix"])
    assert wire.hex() == obj["prefix"] and len(wire) == obj["tick"]*7
    return (obj["scope"],obj["origin"],obj["tick"],obj["held"],obj["head"],wire)


def mutate(path, old, new, fault=None, conn=None):
    assert old[0:2] == new[0:2] and new[2] == old[2]+1 and new[5][:-7] == old[5]
    db = connect(path)
    try:
        db.execute("BEGIN IMMEDIATE")
        changed = db.execute("""UPDATE ck SET tick=?,held=?,head=?,prefix=?
                                WHERE scope=? AND origin=? AND tick=? AND held=? AND head=? AND prefix=?""",
                             new[2:]+old)
        if changed.rowcount != 1:
            db.rollback()
            return False
        if fault == "before_commit":
            conn.send("barrier")
            signal.pause()
        db.commit()
        if fault == "after_commit_before_ack":
            conn.send("barrier")
            signal.pause()
        return True
    finally:
        db.close()


def stored(path):
    db = connect(path)
    try:
        assert db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
        rows = db.execute("SELECT scope,origin,tick,held,head,prefix FROM ck").fetchall()
        assert len(rows) == 1
        return rows[0]
    finally:
        db.close()


def collect(producer, count):
    buf, reports, deadline = bytearray(), [], time.monotonic()+15
    with producer.stdout as out:
        while len(reports)<count and time.monotonic()<deadline:
            ready, _, _ = select.select([out], [], [], max(0,deadline-time.monotonic()))
            if not ready:
                break
            block = os.read(out.fileno(),65536)
            if not block:
                break
            buf.extend(block)
            while b"\n" in buf:
                line, rest = buf.split(b"\n",1)
                buf = bytearray(rest)
                if line.startswith(b"CHECKPOINT "):
                    reports.append(parse(json.loads(line[len(b"CHECKPOINT "):])))
                assert b"ERROR:" not in line, line
    assert len(reports)==count,reports
    return reports


def resume(env,row):
    result = subprocess.run(ARGS+["resume",row[1],row[4],row[5].hex()],env=env,capture_output=True,timeout=12,check=True)
    assert not result.stderr and b"ERROR:" not in result.stdout, (result.stderr,result.stdout)
    line, = [l[len(b"RESUMED "):] for l in result.stdout.splitlines() if l.startswith(b"RESUMED ")]
    got = json.loads(line)
    asserted = {"scope":row[0],"tick":row[2],"held":row[3],"head":row[4]}
    assert got["restore"]==asserted
    assert got["receipt"]["outcome"]=="victory" and got["receipt"]["tick"]==(607 if row[1]=="counter" else 599)
    return got["receipt"]


def check(origin,base):
    home = base / origin
    home.mkdir()
    env = dict(os.environ,XDG_DATA_HOME=str(home),XDG_CONFIG_HOME=str(home),XDG_CACHE_HOME=str(home))
    producer = subprocess.Popen(ARGS+["produce",origin],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        prior, frame, unpersisted = collect(producer,3)
        assert frame[3] == 6 and unpersisted[2] == frame[2]+1
    finally:
        assert producer.poll() is None, producer.stderr.read()
        producer.kill()
        status = producer.wait(timeout=6)
        assert status == -signal.SIGKILL
        diagnostics = producer.stderr.read()
        assert not diagnostics
        producer.stderr.close()
    ctx = mp.get_context("fork")
    evidence = []
    for fault in ("before_commit","after_commit_before_ack"):
        path = base / f"{origin}-{fault}.db"
        db = connect(path)
        db.executescript(SCHEMA)
        db.execute("INSERT INTO ck VALUES(?,?,?,?,?,?)", prior)
        db.close()
        read, write = ctx.Pipe(False)
        saving = ctx.Process(target=mutate,args=(path,prior,frame,fault,write))
        saving.start()
        write.close()
        try:
            if not read.poll(8) or read.recv() != "barrier":
                raise RuntimeError(f"checkpoint writer missed {fault} barrier")
            saving.kill()
            saving.join(5)
            assert saving.exitcode == -signal.SIGKILL
        finally:
            read.close()
            if saving.is_alive():
                saving.kill()
                saving.join()
        row = stored(path)
        wanted = prior if fault=="before_commit" else frame
        assert row == wanted and row != unpersisted
        if wanted == frame:
            stale_accepted = mutate(path,prior,frame)
            assert not stale_accepted, "stale CAS must not write"
            assert stored(path)==row
        before_db = hashlib.sha256(path.read_bytes()).digest()
        receipt = resume(env,row)
        assert hashlib.sha256(path.read_bytes()).digest() == before_db, "resume must not edit checkpoint"
        if wanted == frame:
            test = bytearray(row[5])
            test[4] += 1 if test[4] % 3 < 2 else -1
            invalid = subprocess.run(ARGS+["resume",origin,row[4],test.hex()],env=env,
                                     capture_output=True,timeout=12,check=False)
            assert invalid.returncode == 5 and b"REFUSED ack_mismatch" in invalid.stdout
            assert hashlib.sha256(path.read_bytes()).digest() == before_db
        evidence.append(receipt)
        print(f"CHECKPOINT KILL PASS {origin} {fault} restored={row[2]} held={row[3]} receipt={receipt['digest'][:12]}")
    assert evidence[0]==evidence[1]


def main():
    if not __debug__:
        raise SystemExit("checkpoint rehearsal requires Python assertions; remove -O/PYTHONOPTIMIZE")
    with tempfile.TemporaryDirectory(prefix="arpg-route-checkpoint-private-") as p:
        for origin in ("counter","trapper"):
            check(origin,Path(p))
    print("V2 ROUTE CHECKPOINT PASS (test-only SQLite, producer and store SIGKILL; no app profiles)")


if __name__=="__main__":
    main()
