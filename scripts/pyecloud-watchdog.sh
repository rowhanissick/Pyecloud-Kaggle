#!/bin/bash
# Crash recovery: restart a desktop process when it stops.
# Note: a restarted quick tunnel gets a new public URL. Run selfcheck.sh
# or start_desktop.sh to see it again.
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/common.sh"

export DISPLAY=:1
export XDG_RUNTIME_DIR="/tmp/runtime-root"
mkdir -p "$XDG_RUNTIME_DIR"

while true; do
    sleep 20

    # Leave when the desktop was stopped (no X server and no VNC).
    if ! pgrep -f "Xvfb $DISPLAY" >/dev/null 2>&1 && ! pgrep -x x11vnc >/dev/null 2>&1; then
        exit 0
    fi

    if ! pgrep -f "Xvfb $DISPLAY" >/dev/null 2>&1; then
        setsid nohup Xvfb "$DISPLAY" -screen 0 "${PYECLOUD_SCREEN:-1600x900x24}" \
            -ac +extension GLX +render -noreset > "$LOG_DIR/xvfb.log" 2>&1 &
        sleep 2
    fi
    if ! pgrep -x xfce4-session >/dev/null 2>&1; then
        setsid nohup dbus-launch --exit-with-session xfce4-session \
            > "$LOG_DIR/xfce.log" 2>&1 &
        sleep 4
    fi
    if ! pgrep -x picom >/dev/null 2>&1; then
        bash /usr/local/bin/pyecloud-glass >/dev/null 2>&1 || true
    fi
    if ! pgrep -x plank >/dev/null 2>&1; then
        setsid nohup plank > "$LOG_DIR/plank.log" 2>&1 &
    fi
    if ! pgrep -x x11vnc >/dev/null 2>&1 && [ -s "$HOME/.vnc/passwd" ]; then
        setsid nohup x11vnc -display "$DISPLAY" -localhost -rfbport 5900 \
            -rfbauth "$HOME/.vnc/passwd" -forever -shared -noxdamage \
            -wait 10 -defer 10 -nowf > "$LOG_DIR/x11vnc.log" 2>&1 &
        sleep 1
    fi
    if ! pgrep -f "websockify.*6080" >/dev/null 2>&1; then
        setsid nohup websockify --web=/usr/share/novnc 6080 127.0.0.1:5900 \
            > "$LOG_DIR/websockify.log" 2>&1 &
    fi
    if ! pgrep -x cloudflared >/dev/null 2>&1; then
        if [ -n "${CLOUDFLARE_TUNNEL_TOKEN:-}" ]; then
            setsid nohup cloudflared tunnel --no-autoupdate run \
                --token "$CLOUDFLARE_TUNNEL_TOKEN" > "$LOG_DIR/cloudflared.log" 2>&1 &
        else
            setsid nohup cloudflared tunnel --no-autoupdate --url http://127.0.0.1:6080 \
                > "$LOG_DIR/cloudflared.log" 2>&1 &
        fi
    fi
done
