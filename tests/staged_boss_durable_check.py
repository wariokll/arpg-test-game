#!/usr/bin/env python3
"""Run after importing the game project. Uses only fresh local temp folders."""
import copy
import hashlib
import multiprocessing as mp
import os
from pathlib import Path
import signal
import tempfile

import staged_boss_durable_store as s


def tape(ticks):
    return b"".join(bytes((2, t & 255, t >> 8, 1, 49, 0, 0)) for t in range(1, ticks+1))


def caller(root, ticket, raw, conn, crash=None, go=None):
    def hook(point):
        if point == crash:
            conn.send(("barrier",point))
            signal.pause()
    try:
        if go is not None:
            if not go.wait(10):
                raise RuntimeError("race never released")
        conn.send(("receipt",s.submit(root,ticket,raw,hook)))
    except s.Refused as exc:
        conn.send(("refusal",str(exc)))
    finally:
        conn.close()


def receive(connection, accepted=20):
    assert connection.poll(accepted), "fixture timeout"
    return connection.recv()


def fixture(root, scope):
    root.mkdir()
    (root / s.LOCK).write_bytes(s.LOCK_STAMP)
    (root / s.STATE).write_bytes(s.record(scope))
    return root


def snapshot(root):
    return {p.name: (("link",os.readlink(p)) if p.is_symlink() else (p.stat().st_ino,p.read_bytes()))
            for p in root.iterdir()}


def rejects(root, ticket, raw, why):
    before = snapshot(root)
    try:
        s.submit(root,ticket,raw)
    except s.Refused as exc:
        assert str(exc) == why,(exc,why)
    else:
        raise AssertionError("expected " + why)
    assert snapshot(root) == before, "refusal must be byte- and inode-identical"


def run():
    host = mp.get_context("fork")
    scope = s.bridge()
    ticket = scope["ticket"]
    r = tape(139)
    q = bytearray(r)
    q[4] = 40
    q = bytes(q)
    golden = s.bridge(r)
    assert golden == {"ok":True,"outcome":"death","tick":139,
                      "proof_sha":"d80a17c8ecf7ccfa581c9cfa4f9d72b05ba20396021dec97deb973404962a831"}
    other = s.bridge(q)
    assert other["outcome"] == golden["outcome"] and other["proof_sha"] != golden["proof_sha"]
    open_bytes,final = s.record(scope),s.record(scope,golden,r)
    receipt = hashlib.sha256(final).hexdigest()
    with tempfile.TemporaryDirectory(prefix="arpg-durable-boss-gate-") as scratch:
        base = Path(scratch)
        for point in ["pending_open","partial_write","pending_synced","state_renamed","dir_synced"]:
            path = fixture(base / point,scope)
            read,write = host.Pipe(duplex=False)
            p = host.Process(target=caller,args=(path,ticket,r,write,point))
            p.start()
            write.close()
            try:
                assert receive(read) == ("barrier",point)
                os.kill(p.pid,signal.SIGKILL)
                p.join(timeout=5)
                assert p.exitcode == -signal.SIGKILL
            finally:
                read.close()
                if p.is_alive():
                    p.kill()
                    p.join()
            expected = final if point in {"state_renamed","dir_synced"} else open_bytes
            assert (path / s.STATE).read_bytes() == expected
            rr,rw = host.Pipe(duplex=False)
            fresh = host.Process(target=caller,args=(path,ticket,r,rw))
            fresh.start()
            rw.close()
            try:
                assert receive(rr) == ("receipt",receipt)
                fresh.join(timeout=5)
                assert fresh.exitcode == 0
            finally:
                rr.close()
                if fresh.is_alive():
                    fresh.kill()
                    fresh.join()
            assert (path / s.STATE).read_bytes() == final
            assert not (path / s.TEMP).exists()
            before=snapshot(path)
            assert s.submit(path,ticket,r) == receipt and snapshot(path) == before
            print("SIGKILL PASS",point,flush=True)

        for diff in (False,True):
            path=fixture(base / f"race-{diff}",scope)
            go=host.Event()
            reads,processes=[],[]
            try:
                for data in (r,q if diff else r):
                    rr,rw=host.Pipe(duplex=False)
                    proc=host.Process(target=caller,args=(path,ticket,data,rw,None,go))
                    proc.start()
                    rw.close()
                    reads.append(rr)
                    processes.append(proc)
                go.set()
                got=[receive(rr) for rr in reads]
                if diff:
                    assert sorted(x[0] for x in got) == ["receipt","refusal"] and ("refusal","settled_conflict") in got
                else:
                    assert got == [("receipt",receipt)]*2
                for proc in processes:
                    proc.join(timeout=5)
                    assert proc.exitcode == 0
                print("TWO SUBMITTERS PASS", "different" if diff else "same",flush=True)
            finally:
                for rr in reads:
                    rr.close()
                for proc in processes:
                    if proc.is_alive():
                        proc.kill()
                        proc.join()

        path=fixture(base / "refusals",scope)
        stale=copy.deepcopy(ticket)
        stale["attempt"]=2
        rejects(path,stale,r,"foreign_ticket")
        rejects(path,ticket,tape(138),"nonterminal")
        rejects(path,ticket,tape(140),"post_terminal_frame")
        (path / s.STATE).write_bytes(b"expedition_journal_v2\n")
        rejects(path,ticket,r,"bad_record")
        (path / s.STATE).unlink()
        rejects(path,ticket,r,"inaccessible_attempt.state")
        (path / s.STATE).write_bytes(s.record(scope,dict(golden,outcome="victory"),r))
        rejects(path,ticket,r,"replay_mismatch")
        (path / s.STATE).write_bytes(open_bytes)
        (path / s.LOCK).unlink()
        (path / s.LOCK).symlink_to(path / s.STATE)
        rejects(path,ticket,r,"inaccessible_attempt.lock")
        (path / s.LOCK).unlink()
        (path / s.LOCK).write_bytes(s.LOCK_STAMP)
        (path / s.TEMP).symlink_to(path / s.STATE)
        rejects(path,ticket,r,"foreign_pending")
        print("BYTE-EXACT REFUSALS PASS 8",flush=True)
    print("STAGED BOSS DURABLE CHECK PASS (Linux process kill only; no game data or rewards)")


if __name__ == "__main__":
    run()
