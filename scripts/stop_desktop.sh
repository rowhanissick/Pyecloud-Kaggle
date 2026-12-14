#!/bin/bash
# PyeCloud-Kaggle - stop the desktop and close the public tunnel.
set -u

echo "Closing the tunnel and the desktop..."
pkill -x cloudflared 2>/dev/null || true
pkill -f "websockify.*6080" 2>/dev/null || true
pkill -x x11vnc 2>/dev/null || true
pkill -x plank 2>/dev/null || true
pkill -x xfce4-session 2>/dev/null || true
pkill -f "Xvfb :1" 2>/dev/null || true

echo "Done."
