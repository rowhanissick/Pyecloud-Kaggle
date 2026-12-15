#!/bin/bash
# ====================================================================
#  PyeCloud-Kaggle - start the HeavenOS desktop and print a public URL.
#
#  Start order: Xvfb :1 -> XFCE session -> theme/wallpaper -> Plank dock
#  -> picom glass -> x11vnc -> noVNC -> Cloudflare quick tunnel.
#
#  Env:
#    PYECLOUD_VNC_PASSWORD  asked at start when not set (no default)
#    PYECLOUD_SCREEN        default 1600x900x24
# ====================================================================
set -u

export DISPLAY=:1
LOG_DIR="/tmp/pyecloud"
mkdir -p "$LOG_DIR"

VNC_PASSWORD="${PYECLOUD_VNC_PASSWORD:-}"
SCREEN="${PYECLOUD_SCREEN:-1600x900x24}"
WALLPAPER="/usr/share/backgrounds/pyecloud-lotus.png"

export XDG_RUNTIME_DIR="/tmp/runtime-root"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

# 1. Virtual display
if ! pgrep -f "Xvfb $DISPLAY" >/dev/null 2>&1; then
    echo "[1/6] Starting Xvfb $DISPLAY ($SCREEN)..."
    setsid nohup Xvfb "$DISPLAY" -screen 0 "$SCREEN" -ac +extension GLX +render -noreset \
        > "$LOG_DIR/xvfb.log" 2>&1 &
    sleep 2
fi

# 2. Desktop session
if ! pgrep -x xfce4-session >/dev/null 2>&1; then
    echo "[2/6] Starting the XFCE session..."
    setsid nohup dbus-launch --exit-with-session xfce4-session \
        > "$LOG_DIR/xfce.log" 2>&1 &
    sleep 6
fi

# 3. Theme and wallpaper (live, in case the XML was ignored)
echo "[3/6] Applying the HeavenOS theme and wallpaper..."
xfconf-query -c xsettings -p /Net/ThemeName -s Arc-Dark 2>/dev/null || true
xfconf-query -c xsettings -p /Net/IconThemeName -s Papirus-Dark 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/theme -s Arc-Dark 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/button_layout -s "CMH|" 2>/dev/null || true
if [ -f "$WALLPAPER" ]; then
    for prop in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep -E 'last-image$'); do
        xfconf-query -c xfce4-desktop -p "$prop" -s "$WALLPAPER" 2>/dev/null || true
    done
fi
pkill -x xfdesktop 2>/dev/null && sleep 1
setsid nohup xfdesktop > "$LOG_DIR/xfdesktop.log" 2>&1 &
xfce4-panel -r 2>/dev/null || true
sleep 2

# 4. Dock
echo "[4/6] Starting the Plank dock..."
pkill -x plank 2>/dev/null
sleep 1
setsid nohup plank > "$LOG_DIR/plank.log" 2>&1 &
sleep 2

# 5. Glass compositor
echo "[5/6] Starting the glass compositor..."
DISPLAY="$DISPLAY" bash /usr/local/bin/pyecloud-glass

# 6. VNC, noVNC and the tunnel
if ! pgrep -x x11vnc >/dev/null 2>&1; then
    echo "[6/6] Starting x11vnc, noVNC and the tunnel..."
    # No fixed password. Use PYECLOUD_VNC_PASSWORD if it is set, else ask.
    if [ -z "$VNC_PASSWORD" ]; then
        if [ ! -t 0 ]; then
            echo "ERROR: no VNC password set."
            echo "Set PYECLOUD_VNC_PASSWORD, or run this in a terminal so it can ask."
            exit 1
        fi
        printf 'Set the VNC password (max 8 chars): '
        IFS= read -r -s VNC_PASSWORD
        printf '\n'
    fi
    if [ -z "$VNC_PASSWORD" ]; then
        echo "ERROR: empty password. Run again and type a password."
        exit 1
    fi
    mkdir -p "$HOME/.vnc"
    x11vnc -storepasswd "$VNC_PASSWORD" "$HOME/.vnc/passwd" >/dev/null 2>&1
    setsid nohup x11vnc -display "$DISPLAY" -localhost -rfbport 5900 \
        -rfbauth "$HOME/.vnc/passwd" -forever -shared -noxdamage \
        > "$LOG_DIR/x11vnc.log" 2>&1 &
    sleep 2
fi

if ! pgrep -f "websockify.*6080" >/dev/null 2>&1; then
    setsid nohup websockify --web=/usr/share/novnc 6080 127.0.0.1:5900 \
        > "$LOG_DIR/websockify.log" 2>&1 &
    sleep 2
fi

if ! pgrep -x cloudflared >/dev/null 2>&1; then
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
    if [ -n "$VNC_PASSWORD" ]; then
        echo "  Password: $VNC_PASSWORD"
    else
        echo "  Password: already set when x11vnc started"
    fi
else
    echo "  Tunnel URL not ready yet. Run this again in a few seconds:"
    echo "  grep -oE 'https://[a-z0-9-]+\\.trycloudflare\\.com' $LOG_DIR/cloudflared.log"
fi
echo "  Local   : http://127.0.0.1:6080/vnc.html"
echo "  Check   : bash /usr/local/bin/pyecloud-selfcheck"
echo "======================================================================"
