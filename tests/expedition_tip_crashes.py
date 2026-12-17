"""Kill real Linux Godot processes at each route record publication boundary."""
import os
from pathlib import Path
import selectors
import signal
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
CMD = [os.getenv("GODOT_BIN", "godot"), "--headless", "--path", str(ROOT / "game"),
       "--script", str(ROOT / "tests/expedition_tip_process.gd"), "--"]
PHASES = ("opened", "flushed", "verified", "renamed")

def expect(condition, explanation):
    if not condition:
        raise RuntimeError(explanation)

def complete(env, mode, profile, *args):
    run = subprocess.run([*CMD, mode, str(profile), *args], env=env, capture_output=True,
                         text=True, timeout=20, check=False)
    expect(run.returncode == 0 and f"EXPEDITION PROCESS PASS {mode}" in run.stdout
           and "ERROR:" not in run.stderr, run.stdout + run.stderr)

def kill_at(env, mode, profile, phase, target):
    with subprocess.Popen([*CMD, mode, str(profile), phase, target], env=env,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as child:
        buffer = b""
        try:
            with selectors.DefaultSelector() as sel:
                sel.register(child.stdout, selectors.EVENT_READ)
                limit = time.monotonic() + 12
                while b"EXPEDITION CRASH READY" not in buffer and time.monotonic() < limit:
                    if not sel.select(max(0, limit - time.monotonic())):
                        break
                    chunk = os.read(child.stdout.fileno(), 65536)
                    if not chunk:
                        break
                    buffer += chunk
            expect(b"EXPEDITION CRASH READY" in buffer, buffer.decode(errors="replace"))
        finally:
            if child.poll() is None:
                child.kill()
        expect(child.wait(timeout=4) == -signal.SIGKILL, "process not killed at boundary")

def exercise(target, phase):
    with tempfile.TemporaryDirectory(prefix="arpg-expedition-cut-") as temp:
        root = Path(temp)
        profile = root / "profile"
        profile.mkdir(mode=0o700)
        env = dict(os.environ, XDG_DATA_HOME=str(root/"xdg-data"), XDG_CACHE_HOME=str(root/"xdg-cache"),
                   XDG_CONFIG_HOME=str(root/"xdg-config"))
        is_boot = target in ("genesis", "000000.tip")
        if not is_boot:
            complete(env, "setup", profile)
        previous = {f.name:f.read_bytes() for f in profile.glob("*.tip")}
        kill_at(env, "crash_boot" if is_boot else "crash", profile, phase, target)
        expect((profile/"route.lock").is_dir(), "SIGKILL did not leave route lock")
        for name, contents in previous.items():
            expect((profile/name).read_bytes() == contents, "prior marker changed")
        expect((profile/target).is_file() == (phase == "renamed"), "rename state differs")
        (profile/"route.lock").rename(root/"quarantined.lock")
        pending = profile/"route.pending"
        expect(pending.is_file() == (phase != "renamed"), "unexpected temp state")
        if pending.exists():
            rejected = subprocess.run([*CMD, "boot", str(profile)], env=env, capture_output=True,
                                      timeout=20, check=False)
            expect(rejected.returncode != 0 and b"PROCESS PASS" not in rejected.stdout,
                   "stale route.pending was silently accepted")
            pending.rename(root/"quarantined.pending")
        if is_boot:
            complete(env, "boot", profile)
        else:
            complete(env, "recover", profile,
                     "not_yet" if target.endswith(".event") and phase != "renamed" else "committed")
        for name, contents in previous.items():
            expect((profile/name).read_bytes() == contents, "recovery overwrote prior marker")

if __name__ == "__main__":
    for target in ("genesis", "000000.tip", "000005.event", "000005.tip"):
        for phase in PHASES:
            exercise(target, phase)
            print(f"EXPEDITION REAL SIGKILL PASS {target} {phase}", flush=True)
