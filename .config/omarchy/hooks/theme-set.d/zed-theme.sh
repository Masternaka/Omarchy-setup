#!/bin/bash
set -euo pipefail

SRC="$HOME/.local/state/omarchy/current/theme/zed.json"
DST_DIR="$HOME/.config/zed/themes"
DST="$DST_DIR/omarchy.json"

[[ -f "$SRC" ]] || exit 0

mkdir -p "$DST_DIR"
cp "$SRC" "$DST"
