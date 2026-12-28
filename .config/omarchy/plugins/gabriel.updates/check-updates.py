#!/usr/bin/env python3
from concurrent.futures import ThreadPoolExecutor
import json
import os
import shutil
import subprocess
import sys
import tempfile

MAX_ITEMS = 100
TIMEOUT_SECS = 30
BENIGN_AUR_STDERR = (
    "-> Flagged Out Of Date",
    "-> Missing AUR",
    "-> Orphan",
    "-> Packages not in AUR",
)


def is_benign_aur_stderr(stderr):
    lines = [line.strip() for line in stderr.splitlines() if line.strip()]
    return all(line.startswith(BENIGN_AUR_STDERR) for line in lines)


def check(source, args):
    if not shutil.which(args[0]):
        return {"unavailable": True}
    tmp_db = None
    env = None
    try:
        if source == "arch":
            tmp_db = tempfile.TemporaryDirectory(prefix="gabriel-updates-db-")
            env = os.environ.copy()
            env["CHECKUPDATES_DB"] = tmp_db.name
        proc = subprocess.run(
            args,
            capture_output=True,
            text=True,
            timeout=TIMEOUT_SECS,
            check=False,
            env=env,
        )
    except (OSError, subprocess.SubprocessError, UnicodeError):
        return {"error": True}
    finally:
        if tmp_db is not None:
            tmp_db.cleanup()

    no_updates = (
        (source == "arch" and proc.returncode == 2)
        or (
            source == "aur"
            and proc.returncode == 1
            and not proc.stdout.strip()
            and is_benign_aur_stderr(proc.stderr)
        )
    )
    if proc.returncode and not no_updates:
        return {"error": True}

    items = []
    for line in proc.stdout.splitlines():
        if source == "flatpak":
            line = " ".join(line.split("\t")[:2])
        label = " ".join(line.split())
        if label:
            items.append(label[:120])
    return {"total": len(items), "items": items[:MAX_ITEMS]}


def main():
    commands = {
        "arch": ["checkupdates", "--nocolor"],
        "aur": ["yay" if shutil.which("yay") else "paru", "-Qua"],
        "flatpak": ["flatpak", "remote-ls", "--updates", "--columns=application,version"],
    }
    enabled = [key for key in (sys.argv[1:] or commands) if key in commands]
    if not enabled:
        print("{}")
        return
    with ThreadPoolExecutor(max_workers=len(enabled)) as pool:
        futures = {key: pool.submit(check, key, commands[key]) for key in enabled}
        results = {key: futures[key].result() for key in enabled}
    print(json.dumps(results))


if __name__ == "__main__":
    main()
