#!/bin/bash
# ====================================================================
#  PyeCloud-Kaggle - start the HeavenOS desktop and print a public URL.
#
#  Starts: Xvfb :1 -> XFCE session -> Plank dock -> x11vnc -> noVNC
#          -> Cloudflare quick tunnel (https://<random>.trycloudflare.com)
#
#  No Kaggle port is exposed. The tunnel URL only works while this
#  session runs.
# ====================================================================
set -u

export DISPLAY=:1
LOG_DIR="/tmp/pyecloud"
mkdir -p "$LOG_DIR"

VNC_PASSWORD="${PYECLOUD_VNC_PASSWORD:-pyecloud}"
SCREEN="${PYECLOUD_SCREEN:-1600x900x24}"
CHROME_FLAGS="--no-sandbox --test-type --disable-gpu-sandbox --disable-dev-shm-usage --password-store=basic"

export XDG_RUNTIME_DIR="/tmp/runtime-root"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

# 1. Virtual display
if ! pgrep -f "Xvfb $DISPLAY" >/dev/null 2>&1; then
    echo "[1/5] Starting Xvfb $DISPLAY ($SCREEN)..."
    setsid nohup Xvfb "$DISPLAY" -screen 0 "$SCREEN" -ac +extension GLX +render -noreset \
        > "$LOG_DIR/xvfb.log" 2>&1 &
    sleep 2
fi

# 2. Desktop session
if ! pgrep -x xfce4-session >/dev/null 2>&1; then
    echo "[2/5] Starting the XFCE session..."
    setsid nohup dbus-launch --exit-with-session xfce4-session \
        > "$LOG_DIR/xfce.log" 2>&1 &
    sleep 5
fi

# 3. Dock
if ! pgrep -x plank >/dev/null 2>&1; then
    echo "[3/5] Starting the Plank dock..."
    setsid nohup plank > "$LOG_DIR/plank.log" 2>&1 &
    sleep 2
fi

# 4. VNC server, local only
if ! pgrep -x x11vnc >/dev/null 2>&1; then
    echo "[4/5] Starting x11vnc..."
    mkdir -p "$HOME/.vnc"
    x11vnc -storepasswd "$VNC_PASSWORD" "$HOME/.vnc/passwd" >/dev/null 2>&1
    setsid nohup x11vnc -display "$DISPLAY" -localhost -rfbport 5900 \
        -rfbauth "$HOME/.vnc/passwd" -forever -shared -noxdamage \
        > "$LOG_DIR/x11vnc.log" 2>&1 &
    sleep 2
fi

# 5. noVNC and the public tunnel
if ! pgrep -f "websockify.*6080" >/dev/null 2>&1; then
    echo "[5/5] Starting noVNC..."
    setsid nohup websockify --web=/usr/share/novnc 6080 127.0.0.1:5900 \
        > "$LOG_DIR/websockify.log" 2>&1 &
    sleep 2
fi

if ! pgrep -x cloudflared >/dev/null 2>&1; then
    echo "      Opening the Cloudflare tunnel..."
    : > "$LOG_DIR/cloudflared.log"
    setsid nohup cloudflared tunnel --no-autoupdate --url http://127.0.0.1:6080 \
        > "$LOG_DIR/cloudflared.log" 2>&1 &
fi

URL=""
for _ in $(seq 1 40); do
    URL="$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' "$LOG_DIR/cloudflared.log" | head -n 1)"
    [ -n "$URL" ] && break
    sleep 1
done

echo ""
echo "======================================================================"
if [ -n "$URL" ]; then
    echo "  Desktop : ${URL}/vnc.html"
    echo "  Password: $VNC_PASSWORD"
else
    echo "  Tunnel URL not ready yet. Run this again in a few seconds:"
    echo "  grep -oE 'https://[a-z0-9-]+\\.trycloudflare\\.com' $LOG_DIR/cloudflared.log"
fi
echo "  Local   : http://127.0.0.1:6080/vnc.html"
echo "  Logs    : $LOG_DIR/"
echo "======================================================================"
