#!/bin/bash
# Lock the desktop after PYECLOUD_LOCK_IDLE minutes without input.
# Set PYECLOUD_LOCK_IDLE=0 to turn it off. Default: 10 minutes.
set -u
export DISPLAY="${DISPLAY:-:1}"

IDLE_MIN="${PYECLOUD_LOCK_IDLE:-10}"
[ "$IDLE_MIN" = "0" ] && exit 0
command -v xprintidle >/dev/null 2>&1 || exit 0
[ -f "$HOME/.pyecloud-lock.hash" ] || exit 0

IDLE_MS=$(( IDLE_MIN * 60 * 1000 ))

while true; do
    sleep 10
    # Leave when the desktop is gone.
    pgrep -x x11vnc >/dev/null 2>&1 || exit 0
    # Already locked: wait for the unlock.
    pgrep -f pyecloud-lock >/dev/null 2>&1 && continue

    idle="$(xprintidle 2>/dev/null || echo 0)"
    if [ "$idle" -ge "$IDLE_MS" ]; then
        setsid nohup python3 /usr/local/bin/pyecloud-lock </dev/null >/dev/null 2>&1 &
    fi
done
