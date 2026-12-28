"""Read local AUR Guard state without executing a recipe or calling Gemini."""
import json
import os
from pathlib import Path
import subprocess
import sys

GUARD = Path.home() / ".local/bin/aur-guard"
LOG = Path.home() / ".local/state/aur-guard/historique.jsonl"


def _yay_config_path():
    custom = os.getenv("YAY_CONFIG")
    if custom:
        return Path(custom)
    xdg = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config")
    return xdg / "yay/config.json"


def _read_makepkgbin_from_file():
    path = _yay_config_path()
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if isinstance(config, dict) and isinstance(config.get("makepkgbin"), str):
        return config["makepkgbin"]
    return None


def configured():
    if not GUARD.is_file() or not os.access(GUARD, os.X_OK):
        return False
    expected = str(GUARD)
    from_file = _read_makepkgbin_from_file()
    if from_file is not None:
        return from_file == expected
    try:
        proc = subprocess.run(["yay", "-Pg"], capture_output=True, timeout=5, check=True)
        config = json.loads(proc.stdout)
        return isinstance(config, dict) and config.get("makepkgbin") == expected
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
