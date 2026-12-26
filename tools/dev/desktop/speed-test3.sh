#!/usr/bin/env bash
# Controlled speed test: sim/real ratio inside the (enemy-free) Pelagiad tavern, then 3 door cycles
# (leave, tap the door, enter), each timed in real seconds. Dev command file + log only.
#   bash tools/dev/desktop/speed-test3.sh "1 4 8 10"
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
CONFIG_DIR="${OMW_CONFIG_DIR:-$USERPROFILE/Documents/My Games/OpenMW}"
LOG="$CONFIG_DIR/openmw.log"; CMD="$REPO/mods/idle_openmw/dev_command.txt"
send() { echo "$1" > "$CMD"; sleep "${2:-3}"; }
last() { grep "global: simTime" "$LOG" | tail -1 | sed -E 's/^\[([0-9:.]+) .*simTime = ([0-9.]+)/\1 \2/' | awk -F'[: ]' '{printf "%.3f %s", $1*3600+$2*60+$3, $4}'; }
waitfor() { # pattern timeoutSeconds countBefore -> seconds or TIMEOUT
  local t0=$SECONDS
  while (( SECONDS - t0 < $2 )); do
    [[ "$(grep -c "$1" "$LOG")" -gt "$3" ]] && { echo $((SECONDS - t0)); return; }
    sleep 1
  done; echo TIMEOUT
}
for scale in $1; do
  echo > "$CMD"
  bash "$REPO/tools/dev/desktop/into-world.sh" --cell "Pelagiad, Halfway Tavern" >/dev/null 2>&1 || { echo "x$scale launch failed"; continue; }
  sleep 4; send "speed $scale" 4
  send "speed ?a" 2; read ar as <<<"$(last)"
  sleep 10
  send "speed ?b" 2; read br bs <<<"$(last)"
  ratio="$(awk "BEGIN{printf \"%.2f\", ($bs-$as)/($br-$ar)}")"
  res=""
  for cycle in 1 2 3; do
    n=$(grep -c "exit -> OUT" "$LOG"); echo "act go_out" > "$CMD"; o="$(waitfor "exit -> OUT" 45 $n)"
    sleep 2
    n=$(grep -c "Loading cell Pelagiad, Halfway" "$LOG"); echo "tapdoor 1" > "$CMD"; i="$(waitfor "Loading cell Pelagiad, Halfway" 45 $n)"
    sleep 3
    res="$res out${cycle}=${o}s in${cycle}=${i}s"
  done
  err="$(grep -ciE "lua error|stack traceback" "$LOG")"; dead="$(grep -c "Dead" "$LOG")"
  echo "scale $scale: sim/real=$ratio |$res | lua-errors=$err dead-lines=$dead"
done
