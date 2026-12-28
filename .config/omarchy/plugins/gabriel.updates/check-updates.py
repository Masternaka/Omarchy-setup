#!/usr/bin/env python3
import json
import shutil
import subprocess
import sys

MAX_ITEMS = 100
TIMEOUT_SECS = 30


def check(source, args):
    if not shutil.which(args[0]):
        return {"unavailable": True}
    try:
        proc = subprocess.run(args, capture_output=True, text=True,
                              timeout=TIMEOUT_SECS, check=False)
    except (OSError, subprocess.SubprocessError, UnicodeError):
        return {"error": True}
    no_updates = (
        (source == "arch" and proc.returncode == 2)
        or (source == "aur" and proc.returncode == 1
            and not proc.stdout.strip() and not proc.stderr.strip())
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
    enabled = sys.argv[1:] or commands
    print(json.dumps({key: check(key, cmd) for key, cmd in commands.items()
                      if key in enabled}))


if __name__ == "__main__":
    main()
