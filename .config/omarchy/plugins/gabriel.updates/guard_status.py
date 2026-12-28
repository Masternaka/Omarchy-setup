"""Read local AUR Guard state without executing a recipe or calling Gemini."""
import json
import os
from pathlib import Path
import subprocess
import sys

GUARD = Path.home() / ".local/bin/aur-guard"
LOG = Path.home() / ".local/state/aur-guard/historique.jsonl"


def configured():
    if not GUARD.is_file() or not os.access(GUARD, os.X_OK):
        return False
    try:
        proc = subprocess.run(["yay", "-Pg"], capture_output=True, timeout=5, check=True)
        config = json.loads(proc.stdout)
        return isinstance(config, dict) and config.get("makepkgbin") == str(GUARD)
    except (OSError, subprocess.SubprocessError, ValueError):
        return False


def last_review():
    try:
        with LOG.open("rb") as stream:
            stream.seek(max(0, stream.seek(0, 2) - 131072))
            lines = stream.read().splitlines()
    except OSError:
        return None
    for line in reversed(lines):
        try:
            row = json.loads(line)
        except ValueError:
            continue
        if not isinstance(row, dict) or row.get("decision") not in ("autorisé", "bloqué"):
            continue
        if not all(isinstance(row.get(k), str) for k in ("paquet", "date", "risque")):
            continue
        return dict(package=row["paquet"][:90], date=row["date"][:19],
                    blocked=row["decision"] == "bloqué", risk=row["risque"][:20])
    return None


if __name__ == "__main__":
    active = configured()
    if sys.argv[1:] == ["--require"]:
        if not active:
            sys.exit("AUR Guard is not configured in yay. System update cancelled.")
    else:
        print(json.dumps(dict(active=active, last=last_review())))
