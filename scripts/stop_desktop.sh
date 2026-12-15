#!/bin/bash
# PyeCloud - stop the desktop, the helpers and the public tunnel.
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/common.sh"

echo "Closing the tunnel and the desktop..."

# Stop an active screen recording cleanly.
if [ -f "$LOG_DIR/record.pid" ]; then
    kill "$(cat "$LOG_DIR/record.pid" 2>/dev/null)" 2>/dev/null || true
    rm -f "$LOG_DIR/record.pid"
fi

pkill -f pyecloud-session-limit 2>/dev/null || true
pkill -f pyecloud-watchdog 2>/dev/null || true
pkill -f pyecloud-idle-lock 2>/dev/null || true
pkill -f pyecloud-lock 2>/dev/null || true
pkill -x pulseaudio 2>/dev/null || true
pkill -f heaven-welcome.py 2>/dev/null || true
pkill -x autocutsel 2>/dev/null || true
pkill -x cloudflared 2>/dev/null || true
pkill -f "websockify.*6080" 2>/dev/null || true
pkill -x x11vnc 2>/dev/null || true
pkill -x plank 2>/dev/null || true
pkill -x picom 2>/dev/null || true
pkill -x xfce4-session 2>/dev/null || true
pkill -f "Xvfb :1" 2>/dev/null || true
rm -f "$HOME/.pyecloud-lock.hash" "$HOME/.vnc/passwd" 2>/dev/null || true

echo "Done."
