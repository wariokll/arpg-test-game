"""Linux-only process-interruption rehearsal for one authorized boss fixture.

This is not a game save implementation. No caller controls fixture authority,
XDG directories, or a production path; the supervisor provisions an isolated
temporary profile. No reward or unlock operation exists.
"""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess
import tempfile

MAGIC = b"QBSA\0v1\n"
LOCK_STAMP = b"staged-boss-fixture-lock/v1\n"
MAX_RECORD = 60000
STATE = "attempt.state"
LOCK = "attempt.lock"
TEMP = "attempt.pending"
REPO = Path(__file__).resolve().parent.parent


class Refused(Exception):
    pass


def encoded(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True, allow_nan=False).encode("ascii")


def bridge(raw=None):
    with tempfile.TemporaryDirectory(prefix="arpg-staged-boss-bridge-") as app_home:
        env = dict(os.environ, XDG_DATA_HOME=app_home, XDG_CONFIG_HOME=app_home, XDG_CACHE_HOME=app_home)
        command = [os.environ.get("GODOT_BIN", "godot"), "--headless", "--path", str(REPO / "game"),
                   "--script", str(REPO / "tests/staged_boss_durable_bridge.gd")]
        if raw is not None:
            command += ["--", raw.hex()]
        got = subprocess.run(command, env=env, capture_output=True, text=True, timeout=12, check=True)
    if got.stderr or "ERROR:" in got.stdout:
        raise RuntimeError(got.stderr + got.stdout)
    replies = [line[7:] for line in got.stdout.splitlines() if line.startswith("BRIDGE ")]
    if len(replies) != 1:
        raise RuntimeError(got.stdout)
    return json.loads(replies[0])


def record(context, result=None, raw=None):
    obj = {"scope": context, "result": result, "tape_hex": None if raw is None else raw.hex()}
    payload = MAGIC + encoded(obj)
    return payload + hashlib.sha256(payload).digest()


def _read(fd, n=MAX_RECORD):
    if not stat.S_ISREG(os.fstat(fd).st_mode) or os.fstat(fd).st_nlink != 1:
        raise Refused("foreign_file")
    with os.fdopen(os.dup(fd), "rb") as stream:
        value = stream.read(n + 1)
    if len(value) > n:
        raise Refused("file_length")
    return value


def _at(directory, name, flags=os.O_RDONLY):
    try:
        return os.open(name, flags | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600, dir_fd=directory)
    except OSError as exc:
        raise Refused("inaccessible_" + name) from exc


def _bytes_at(directory, name):
    fd = _at(directory, name)
    try:
        return _read(fd)
    finally:
        os.close(fd)


def _parse(data, context):
    if len(data)<len(MAGIC)+32 or not data.startswith(MAGIC) or hashlib.sha256(data[:-32]).digest()!=data[-32:]:
        raise Refused("bad_record")
    try:
        obj = json.loads(data[len(MAGIC):-32].decode("ascii"))
        if set(obj) != {"scope","result","tape_hex"} or encoded(obj["scope"]) != encoded(context):
            raise Refused("foreign_scope")
        if obj["tape_hex"] is None:
            if data != record(context):
                raise Refused("bad_open")
            return None
        raw = bytes.fromhex(obj["tape_hex"])
        result = obj["result"]
        if not _valid_input(raw) or data != record(context, result, raw):
            raise Refused("bad_final")
        if not isinstance(result, dict) or result.get("ok") is not True:
            raise Refused("bad_final")
        # On disk is evidence only; even an internally re-hashed false result is rejected.
        if encoded(bridge(raw)) != encoded(result):
            raise Refused("replay_mismatch")
        return raw
    except (TypeError, ValueError, UnicodeError) as exc:
        raise Refused("bad_record") from exc


def _valid_input(raw):
    return isinstance(raw, bytes) and 0 < len(raw) <= 25200 and len(raw) % 7 == 0


def submit(root, offered_ticket, raw, fault=lambda point: None):
    if not _valid_input(raw):
        raise Refused("invalid_input")
    context = bridge()
    if encoded(offered_ticket) != encoded(context["ticket"]):
        raise Refused("foreign_ticket")
    directory = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fd = _at(directory, LOCK)
        try:
            if _read(fd) != LOCK_STAMP:
                raise Refused("foreign_lock")
            fcntl.flock(fd, fcntl.LOCK_EX)
            current = _bytes_at(directory, STATE)
            settled = _parse(current, context)
            if settled is not None:
                if raw != settled:
                    raise Refused("settled_conflict")
                os.fsync(directory)
                return hashlib.sha256(current).hexdigest()
            verdict = bridge(raw)
            if verdict.get("ok") is not True:
                raise Refused(verdict["error"])
            new = record(context,verdict,raw)
            # Only our stable lock protects this private directory. Recover a prior
            # bounded regular pending file, never a special file or symlink.
            try:
                old = os.stat(TEMP, dir_fd=directory, follow_symlinks=False)
            except FileNotFoundError:
                pass
            else:
                if not stat.S_ISREG(old.st_mode) or old.st_nlink != 1 or old.st_size > MAX_RECORD or old.st_uid != os.geteuid():
                    raise Refused("foreign_pending")
                os.unlink(TEMP, dir_fd=directory)
            pending = _at(directory,TEMP,os.O_WRONLY | os.O_CREAT | os.O_EXCL)
            with os.fdopen(pending,"wb",buffering=0) as out:
                fault("pending_open")
                prefix = len(new)//2
                if out.write(new[:prefix]) != prefix:
                    raise OSError("short write before barrier")
                fault("partial_write")
                if out.write(new[prefix:]) != len(new)-prefix:
                    raise OSError("short write after barrier")
                os.fsync(out.fileno())
                fault("pending_synced")
            if _bytes_at(directory,TEMP) != new:
                raise Refused("pending_mismatch")
            os.replace(TEMP,STATE,src_dir_fd=directory,dst_dir_fd=directory)
            fault("state_renamed")
            os.fsync(directory)
            fault("dir_synced")
            return hashlib.sha256(new).hexdigest()
        finally:
            os.close(fd)
    finally:
        os.close(directory)
