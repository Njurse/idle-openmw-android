#!/usr/bin/env bash
# Run the idle character for a while in several seeded start towns and keep a small summary of each:
# log excerpt + one no-focus screenshot. Drives the game only through the dev command file.
#   bash tools/dev/desktop/multi-town.sh --seeds "1 2 3" --seconds 100
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
CONFIG_DIR="${OMW_CONFIG_DIR:-$USERPROFILE/Documents/My Games/OpenMW}"
LOG="$CONFIG_DIR/openmw.log"
CMD="$REPO/mods/idle_openmw/dev_command.txt"
OUT="$REPO/device-files/live-run"
seeds="1 2 3"; secs=100
while [[ $# -gt 0 ]]; do case "$1" in --seeds) seeds="$2"; shift 2;; --seconds) secs="$2"; shift 2;; *) shift;; esac; done
mkdir -p "$OUT"
for seed in $seeds; do
  cell="$(python "$REPO/tools/dev/desktop/random-start.py" --seed "$seed")"
  slug="$(echo "$cell" | tr 'A-Z ' 'a-z-')"
  echo "== seed $seed -> $cell"
  echo > "$CMD"
  bash "$REPO/tools/dev/desktop/into-world.sh" --cell "$cell" >/dev/null 2>&1 || { echo "launch failed for $cell"; continue; }
  sleep 4
  for c in "economy give iron longsword 1" "economy give p_restore_health_s 2" "camera iso" "stance normal" "roam on"; do echo "$c" > "$CMD"; sleep 3; done
  sleep "$secs"
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$REPO/tools/dev/desktop/shot-nofocus.ps1" -Out "$OUT/town-$slug.png" -Width 800 >/dev/null 2>&1
  grep "idle-openmw" "$LOG" | grep -E "Swing|Defeated|Survival|Giving up|Arrived|exit ->|goal|->|died|Lua error|error" \
    | grep -v "audio\|frame [0-9]" | cut -c1-200 | tail -60 > "$OUT/town-$slug.log"
  grep -ciE "lua error|stack traceback" "$LOG" | sed "s/^/lua errors: /" >> "$OUT/town-$slug.log"
  echo "   $(wc -l < "$OUT/town-$slug.log") log lines saved"
done
