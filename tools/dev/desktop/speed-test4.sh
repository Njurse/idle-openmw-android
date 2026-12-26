#!/usr/bin/env bash
# Does Lua's dt scale with the simulation speed? `heartbeat 5` fires every 5 SIMULATION seconds
# (it accumulates dt), so its real-time interval is 5/scale if dt is scaled.
#   bash tools/dev/desktop/speed-test4.sh "1 2 4 8 10"
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
CONFIG_DIR="${OMW_CONFIG_DIR:-$USERPROFILE/Documents/My Games/OpenMW}"
LOG="$CONFIG_DIR/openmw.log"; CMD="$REPO/mods/idle_openmw/dev_command.txt"
for scale in $1; do
  echo > "$CMD"
  bash "$REPO/tools/dev/desktop/into-world.sh" --cell "Pelagiad" >/dev/null 2>&1 || { echo "x$scale launch failed"; continue; }
  sleep 4; echo "speed $scale" > "$CMD"; sleep 4; echo "heartbeat 5" > "$CMD"; sleep 25
  # real seconds between successive heartbeats (dt==0 pauses excluded by taking the median)
  grep "idle-openmw: heartbeat goal" "$LOG" | sed -E 's/^\[([0-9:.]+) .*/\1/' | awk -F: '{print $1*3600+$2*60+$3}' \
    | awk 'NR>1{print $1-p} {p=$1}' | sort -n | awk '{a[NR]=$1} END{ if (NR) printf "scale '"$scale"': %d heartbeats, median real interval %.2fs (expect 5/scale = %.2fs)\n", NR+1, a[int((NR+1)/2)], 5/'"$scale"'; else print "scale '"$scale"': no heartbeats" }'
done
