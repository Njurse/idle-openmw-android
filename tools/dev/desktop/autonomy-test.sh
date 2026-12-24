#!/usr/bin/env bash
# Watch the character act on its own, in the isometric view, under a chosen risk stance.
#
# It starts the engine in the world (into-world.sh), then drives the running mod through
# the dev command channel (mods/idle_openmw/dev_command.txt, see scripts/idle/devVerbs.lua):
#   camera iso   fixed 45-degree heading, -45-degree tilt
#   roam on      wander when nothing more pressing needs doing
#   stance X     cautious | normal | bold
#   heartbeat N  report goal/health/position every N seconds
# and then follows the engine log, showing only the mod's lines, until Ctrl-C.
#
# Change stance live from another terminal while it runs:
#   echo "stance bold" > mods/idle_openmw/dev_command.txt
#
# Usage:
#   bash tools/dev/desktop/autonomy-test.sh [--stance cautious|normal|bold] [--beat 5] [--cell NAME] [--no-launch]

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
CONFIG_DIR="${OMW_CONFIG_DIR:-$USERPROFILE/Documents/My Games/OpenMW}"
LOG="$CONFIG_DIR/openmw.log"
CMD="$REPO/mods/idle_openmw/dev_command.txt"

stance=normal; beat=5; launch=1; cell='Seyda Neen'
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stance) stance="${2:?}"; shift ;;
    --beat) beat="${2:?}"; shift ;;
    --cell) cell="${2:?}"; shift ;;
    --no-launch) launch=0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
  shift
done
case "$stance" in cautious|normal|bold) ;; *) echo "stance must be cautious|normal|bold" >&2; exit 2 ;; esac

# The mod polls this file and runs a line when it CHANGES, so each send must differ from
# the last and be given a moment to be picked up.
send() { echo "$1" > "$CMD"; echo ">> $1"; sleep 3; }

if [[ "$launch" -eq 1 ]]; then
  bash "$REPO/tools/dev/desktop/into-world.sh" --cell "$cell"
fi

send "camera iso"
send "stance $stance"
send "roam on"
send "heartbeat $beat"

echo
echo "Watching the mod (Ctrl-C to stop). Try: echo \"stance bold\" > mods/idle_openmw/dev_command.txt"
echo "If it never meets a hostile, walk it near one (Seyda Neen has slaughterfish/rats) or"
echo "use the in-game console (~): player->sethealth 10  to see it retreat."
echo
tail -n 0 -f "$LOG" | grep --line-buffered "idle-openmw"
