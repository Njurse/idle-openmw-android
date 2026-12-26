#!/usr/bin/env bash
# Per simulation speed: sim/real ratio, door cycle (enter + leave), and 60 real seconds of play
# (swings / landed). Only the dev command file and the log are used.
#   bash tools/dev/desktop/speed-test2.sh "1 4 10"
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
CONFIG_DIR="${OMW_CONFIG_DIR:-$USERPROFILE/Documents/My Games/OpenMW}"
LOG="$CONFIG_DIR/openmw.log"; CMD="$REPO/mods/idle_openmw/dev_command.txt"
send() { echo "$1" > "$CMD"; sleep "${2:-3}"; }
simnow() { grep "global: simTime" "$LOG" | tail -1 | grep -oE "[0-9.]+$"; }
tsec() { sed -E 's/^\[([0-9:.]+) .*/\1/' | awk -F: '{printf "%.3f", $1*3600+$2*60+$3}'; }
for scale in $1; do
  echo > "$CMD"
  bash "$REPO/tools/dev/desktop/into-world.sh" --cell "Pelagiad" >/dev/null 2>&1 || { echo "x$scale launch failed"; continue; }
  sleep 4
  send "economy give iron longsword 1"; send "economy give p_restore_health_s 2"
  send "speed $scale" 4
  send "speed ?" 2; a_sim="$(simnow)"; a_real="$(grep "global: simTime" "$LOG" | tail -1 | tsec)"
  base="$(grep -c "Swing result" "$LOG")"; baseHit="$(grep -c "landed)" "$LOG")"
  # door cycle: tap the nearest door, then walk out again
  send "tapdoor 1" 1; t0=$SECONDS; entered="no"; left="no"
  for i in $(seq 1 60); do sleep 1; grep -q "Pelagiad, " <(grep "Loading cell" "$LOG" | tail -3) && { entered="yes"; break; }; done
  t_in=$((SECONDS - t0))
  if [[ "$entered" == "yes" ]]; then
    sleep 3; send "act go_out" 1; t1=$SECONDS
    for i in $(seq 1 60); do sleep 1; grep -q "exit -> OUT" "$LOG" && { left="yes"; break; }; done
    t_out=$((SECONDS - t1))
  fi
  sleep 50
  send "speed ??" 3; b_sim="$(simnow)"; b_real="$(grep "global: simTime" "$LOG" | tail -1 | tsec)"
  ratio="$(awk "BEGIN{ if ($b_real-$a_real>0) printf \"%.2f\", ($b_sim-$a_sim)/($b_real-$a_real); else print \"n/a\"}")"
  swings="$(grep "Swing result" "$LOG" | tail -n +$((base+1)) | wc -l)"
  landed="$(grep -c "Defeated" "$LOG")"
  hp="$(grep "heartbeat" "$LOG" | tail -1 | grep -oE "hp=[0-9.]+")"
  stuck="$(grep -ciE "No route|giving up on|stuck" "$LOG")"; err="$(grep -ciE "lua error|stack traceback" "$LOG")"
  echo "scale $scale: sim/real=$ratio  door-in=$entered(${t_in}s) out=$left(${t_out:-n/a}s)  swings=$swings kills=$landed  stuck-lines=$stuck lua-errors=$err"
done
