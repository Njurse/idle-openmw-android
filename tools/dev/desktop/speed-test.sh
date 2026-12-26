#!/usr/bin/env bash
# Leave the Pelagiad tavern at several simulation speeds; report real seconds, sim seconds, outcome.
#   bash tools/dev/desktop/speed-test.sh "1 2 4 8"
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
CONFIG_DIR="${OMW_CONFIG_DIR:-$USERPROFILE/Documents/My Games/OpenMW}"
LOG="$CONFIG_DIR/openmw.log"; CMD="$REPO/mods/idle_openmw/dev_command.txt"
ts() { echo "$1" | sed -E 's/^\[([0-9:.]+) .*/\1/' | awk -F: '{printf "%.3f", $1*3600+$2*60+$3}'; }
for scale in $1; do
  echo > "$CMD"
  bash "$REPO/tools/dev/desktop/into-world.sh" --cell "Pelagiad, Halfway Tavern" >/dev/null 2>&1 || { echo "x$scale launch failed"; continue; }
  sleep 5
  echo "speed $scale" > "$CMD"; sleep 4
  echo "act go_out" > "$CMD"
  start=""; end=""; outcome="timeout"
  for i in $(seq 1 120); do
    sleep 1
    if [[ -z "$start" ]]; then l="$(grep "exit -> looking for a way out" "$LOG" | tail -1)"; [[ -n "$l" ]] && start="$(ts "$l")"; fi
    l="$(grep -E "exit -> (OUT|FAILED)" "$LOG" | tail -1)"
    if [[ -n "$l" ]]; then end="$(ts "$l")"; outcome="$(echo "$l" | grep -oE 'OUT|FAILED.*' | cut -c1-60)"; break; fi
  done
  sim="$(grep "global: speed state" "$LOG" | tail -1 | grep -oE "scale[^,]*= [0-9.]+|simTime = [0-9.]+" | tr '\n' ' ')"
  tries="$(grep -c "exit -> using" "$LOG")"; walks="$(grep -c "No route\|giving up\|stuck" "$LOG")"
  real="n/a"; [[ -n "$start" && -n "$end" ]] && real="$(awk "BEGIN{printf \"%.1f\", $end - $start}")"
  echo "scale $scale: real ${real}s  outcome=$outcome  door-uses=$tries  stuck/giveup-lines=$walks  [$sim]"
done
