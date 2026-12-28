#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LOCK_DIR="${XDG_RUNTIME_DIR:-/tmp}"
LOCK_FILE="$LOCK_DIR/gabriel.updates.lock"

do_system=0
do_flatpak=0
do_history=0

for arg in "$@"; do
  case "$arg" in
    --system) do_system=1 ;;
    --flatpak) do_flatpak=1 ;;
    --guard-history) do_history=1 ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

if (( do_history )); then
  exec "$HOME/.local/bin/aur-guard" historique
fi

if (( !do_system && !do_flatpak )); then
  exit 0
fi

exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  echo "Une mise à jour est déjà en cours dans un autre terminal." >&2
  exit 1
fi

refresh_widget() {
  omarchy-shell gabriel.updates refresh >/dev/null 2>&1 || true
}
trap refresh_widget EXIT

status=0
if (( do_system )); then
  python3 "$SCRIPT_DIR/guard_status.py" --require || status=$?
  if (( status == 0 )); then
    omarchy-update || status=$?
  fi
fi

if (( status == 0 && do_flatpak )); then
  flatpak update || status=$?
fi

exit "$status"
