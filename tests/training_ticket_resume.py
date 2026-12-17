#!/usr/bin/env python3
"""Interrupted two-process fixture. It cannot operate a live session."""
import argparse
import os
from pathlib import Path
import re
import signal
import subprocess
import tempfile
import time

ACK_RE = re.compile(r"^TRIAL ACK ([a-f0-9]{64}) ([a-f0-9]{64}) ([a-f0-9]{64})$", re.M)
PASS_RE = re.compile(r"^TRAINING TICKET RESUME checks=[1-9][0-9]* failures=0$", re.M)
ERR_RE = re.compile(r"(?:SCRIPT ERROR:|^ERROR:)", re.M)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    target_args = parser.add_mutually_exclusive_group()
    target_args.add_argument("--pack", type=Path)
    target_args.add_argument("--skip-import", action="store_true")
    args = parser.parse_args()
    repo = Path(__file__).resolve().parent.parent
    target = ["--main-pack", str(args.pack.resolve())] if args.pack else ["--path", str(repo / "game")]
    common = [args.godot, "--headless", *target]
    script = str(repo / "tests" / "training_ticket_resume.gd")
    with tempfile.TemporaryDirectory(prefix="arpg-training-ticket-") as path:
        root = Path(path)
        env = os.environ.copy()
        locations = {"XDG_DATA_HOME": "data", "XDG_CONFIG_HOME": "config", "XDG_CACHE_HOME": "cache"}
        for name, leaf in locations.items():
            folder = root / leaf
            folder.mkdir()
            env[name] = str(folder)
        if not (args.pack or args.skip_import):
            imported = subprocess.run(common + ["--editor", "--import", "--quit"], env=env, text=True,
                                      stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60, check=False)
            if imported.returncode or ERR_RE.search(imported.stdout):
                raise SystemExit(imported.stdout)
        capture = root / "producer.log"
        with capture.open("wb") as fd:
            process = subprocess.Popen(common + ["--script", script, "--", path, "producer"], env=env,
                                       stdout=fd, stderr=subprocess.STDOUT)
            try:
                deadline = time.monotonic() + 12
                match = None
                while time.monotonic() < deadline:
                    report = capture.read_text(encoding="utf-8", errors="replace")
                    if ERR_RE.search(report):
                        raise SystemExit(report)
                    match = ACK_RE.search(report)
                    if match is not None:
                        break
                    if process.poll() is not None:
                        raise SystemExit(report)
                    time.sleep(0.03)
                if match is None or process.poll() is not None:
                    raise SystemExit(capture.read_text(encoding="utf-8", errors="replace"))
            finally:
                # Only the specific fixture process we just spawned.
                if process.poll() is None:
                    process.kill()
                code = process.wait(timeout=5)
        if os.name == "posix" and code != -signal.SIGKILL:
            raise SystemExit(f"fixture producer expected SIGKILL, got {code}")
        got = subprocess.run(common + ["--script", script, "--", path, "consumer", *match.groups()], env=env,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=30, check=False)
        print(got.stdout, end="")
        if got.returncode or ERR_RE.search(got.stdout) or not PASS_RE.search(got.stdout):
            raise SystemExit(1)
        print("Training ticket resumed across two Godot processes; no live route.")


if __name__ == "__main__":
    main()
