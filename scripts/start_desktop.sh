#!/bin/bash
# ====================================================================
#  PyeCloud - start the HeavenOS desktop and print a public URL.
#  Works on Kaggle and Google Colab.
#
#  Start order: Xvfb :1 -> XFCE session -> theme/wallpaper -> autocutsel
#  -> Plank dock -> picom glass -> x11vnc -> noVNC -> tunnel -> welcome.
#
#  Env:
#    PYECLOUD_VNC_PASSWORD       asked in the terminal when not set
#    PYECLOUD_SCREEN             default 1600x900x24
#    CLOUDFLARE_TUNNEL_TOKEN     use a named tunnel instead of a quick one
#    PYECLOUD_PUBLIC_URL         public URL printed with a named tunnel
#    PYECLOUD_LOCK_IDLE          idle minutes before the lock screen (0 = off)
# ====================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/common.sh"

export DISPLAY=:1
SCREEN="${PYECLOUD_SCREEN:-1600x900x24}"
THEME_NAME="$(cat "$HOME/.config/pyecloud/theme" 2>/dev/null || echo Arc-Dark)"
WALLPAPER="$(cat "$HOME/.config/pyecloud/wallpaper" 2>/dev/null || echo /usr/share/backgrounds/pyecloud-lotus.png)"
[ -f "$WALLPAPER" ] || WALLPAPER="/usr/share/backgrounds/pyecloud-lotus.png"
VNC_PASSWORD="${PYECLOUD_VNC_PASSWORD:-}"
LOCK_IDLE="${PYECLOUD_LOCK_IDLE:-10}"
TUNNEL_TOKEN="${CLOUDFLARE_TUNNEL_TOKEN:-}"
PUBLIC_URL="${PYECLOUD_PUBLIC_URL:-}"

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

# Screen blanking off: a blanked screen looks frozen over VNC.
xset s off -dpms s noblank 2>/dev/null || true

# 2. Desktop session
if ! pgrep -x xfce4-session >/dev/null 2>&1; then
    echo "[2/6] Starting the XFCE session..."
    setsid nohup dbus-launch --exit-with-session xfce4-session \
        > "$LOG_DIR/xfce.log" 2>&1 &
    sleep 5
fi

# 3. Theme and wallpaper (live, in case the XML was ignored)
echo "[3/6] Applying the HeavenOS theme and wallpaper..."
xfconf-query -c xsettings -p /Net/ThemeName -s "$THEME_NAME" 2>/dev/null || true
xfconf-query -c xsettings -p /Net/IconThemeName -s Papirus-Dark 2>/dev/null || true
xfconf-query -c xsettings -p /Gtk/EnableAnimations -s false 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/theme -s "$THEME_NAME" 2>/dev/null || true
xfconf-query -c xfwm4 -p /general/button_layout -s "CMH|" 2>/dev/null || true
for prop in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep -E 'last-image$'); do
    xfconf-query -c xfce4-desktop -p "$prop" -s "$WALLPAPER" 2>/dev/null || true
done
pkill -x xfdesktop 2>/dev/null && sleep 1
setsid nohup xfdesktop > "$LOG_DIR/xfdesktop.log" 2>&1 &
xfce4-panel -r 2>/dev/null || true
sleep 1

# Clipboard bridge: apps <-> x11vnc <-> noVNC browser clipboard.
if command -v autocutsel >/dev/null 2>&1; then
    pkill -x autocutsel 2>/dev/null || true
    setsid nohup autocutsel -fork > /dev/null 2>&1 &
    setsid nohup autocutsel -selection PRIMARY -fork > /dev/null 2>&1 &
fi

# Audio device: apps get a sound sink. (noVNC does not carry sound.)
if command -v pulseaudio >/dev/null 2>&1; then
    if ! pgrep -x pulseaudio >/dev/null 2>&1; then
        setsid nohup pulseaudio --system --disallow-exit --exit-idle-time=-1 \
            > "$LOG_DIR/pulseaudio.log" 2>&1 &
        sleep 1
    fi
    if command -v pactl >/dev/null 2>&1; then
        pactl load-module module-null-sink sink_name=pyecloud >/dev/null 2>&1 || true
        pactl set-default-sink pyecloud >/dev/null 2>&1 || true
    fi
fi

# Optional: Google Drive folder (Colab) shows up in the Files app.
if [ -d /content/drive/MyDrive ]; then
    ln -sfn /content/drive/MyDrive "$WORK_DIR/Drive" 2>/dev/null || true
fi

# 4. Dock
if ! pgrep -x plank >/dev/null 2>&1; then
    echo "[4/6] Starting the Plank dock..."
    setsid nohup plank > "$LOG_DIR/plank.log" 2>&1 &
    sleep 1
fi

# 5. Glass compositor
echo "[5/6] Starting the glass compositor..."
DISPLAY="$DISPLAY" bash /usr/local/bin/pyecloud-glass

# 6. VNC, noVNC and the tunnel
if ! pgrep -x x11vnc >/dev/null 2>&1; then
    echo "[6/6] Starting x11vnc, noVNC and the tunnel..."

    # No fixed password. Use PYECLOUD_VNC_PASSWORD if set, else ask.
    if [ -z "$VNC_PASSWORD" ]; then
        if [ ! -t 0 ]; then
            echo "ERROR: no VNC password set."
            echo "Set PYECLOUD_VNC_PASSWORD, or run this in a terminal so it can ask."
            exit 1
        fi
        printf 'Set the VNC password (max 8 chars): '
        IFS= read -r -s VNC_PASSWORD
        printf '\n'
        printf 'Repeat the VNC password: '
        IFS= read -r -s VNC_CONFIRM
        printf '\n'
        if [ "$VNC_PASSWORD" != "$VNC_CONFIRM" ]; then
            echo "ERROR: passwords do not match. Run again."
            exit 1
        fi
    fi
    if [ -z "$VNC_PASSWORD" ]; then
        echo "ERROR: empty password. Run again and type a password."
        exit 1
    fi

    # Lock screen checks the same password (hash only, never plain text).
    mkdir -p "$HOME"
    printf '%s' "$VNC_PASSWORD" | sha256sum | awk '{print $1}' > "$HOME/.pyecloud-lock.hash"
    chmod 600 "$HOME/.pyecloud-lock.hash"

    mkdir -p "$HOME/.vnc"
    x11vnc -storepasswd "$VNC_PASSWORD" "$HOME/.vnc/passwd" >/dev/null 2>&1
    # Smoother stream: slower poll, no wireframe, no xdamage.
    setsid nohup x11vnc -display "$DISPLAY" -localhost -rfbport 5900 \
        -rfbauth "$HOME/.vnc/passwd" -forever -shared -noxdamage \
        -wait 10 -defer 10 -nowf \
        > "$LOG_DIR/x11vnc.log" 2>&1 &
    sleep 2
fi
unset VNC_PASSWORD VNC_CONFIRM

if ! pgrep -f "websockify.*6080" >/dev/null 2>&1; then
    setsid nohup websockify --web=/usr/share/novnc 6080 127.0.0.1:5900 \
        > "$LOG_DIR/websockify.log" 2>&1 &
    sleep 1
fi

URL=""
if ! pgrep -x cloudflared >/dev/null 2>&1; then
    : > "$LOG_DIR/cloudflared.log"
    if [ -n "$TUNNEL_TOKEN" ]; then
        setsid nohup cloudflared tunnel --no-autoupdate run --token "$TUNNEL_TOKEN" \
            > "$LOG_DIR/cloudflared.log" 2>&1 &
    else
        setsid nohup cloudflared tunnel --no-autoupdate --url http://127.0.0.1:6080 \
            > "$LOG_DIR/cloudflared.log" 2>&1 &
    fi
fi
if [ -n "$TUNNEL_TOKEN" ] || [ -n "$PUBLIC_URL" ]; then
    URL="$PUBLIC_URL"
else
    for _ in $(seq 1 30); do
        URL="$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' "$LOG_DIR/cloudflared.log" 2>/dev/null | head -n 1)"
        [ -n "$URL" ] && break
        sleep 1
    done
fi

echo ""
echo "======================================================================"
if [ -n "$URL" ]; then
    # noVNC settings tuned for a smooth, low-bandwidth stream.
    echo "  Desktop : ${URL}/vnc.html?autoconnect=true&resize=scale&quality=5&compression=1"
    echo "  Password: the one you set (not shown here)"
else
    echo "  Tunnel URL not ready yet. Run this again in a few seconds:"
    echo "  grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' $LOG_DIR/cloudflared.log"
fi
echo "  Local   : http://127.0.0.1:6080/vnc.html"
echo "  Check   : bash /usr/local/bin/pyecloud-selfcheck"
echo "======================================================================"

# ---- Startup panel + idle lock --------------------------------------
pkill -f heaven-welcome.py 2>/dev/null || true
bash /usr/local/bin/pyecloud-selfcheck > "$LOG_DIR/selfcheck-initial.log" 2>&1 || true
if command -v python3 >/dev/null 2>&1 && [ -f /usr/local/bin/heaven-welcome.py ]; then
    python3 -c "import gi; gi.require_version('Gtk','3.0'); from gi.repository import Gtk" >/dev/null 2>&1 \
        && setsid nohup python3 /usr/local/bin/heaven-welcome.py \
            > "$LOG_DIR/welcome.log" 2>&1 &
fi
if [ "$LOCK_IDLE" != "0" ] && [ -f "$HOME/.pyecloud-lock.hash" ]; then
    pgrep -f pyecloud-idle-lock >/dev/null 2>&1 || \
        setsid nohup bash /usr/local/bin/pyecloud-idle-lock \
            > "$LOG_DIR/idle-lock.log" 2>&1 &
fi

# Crash recovery: restart core processes if one stops.
export PYECLOUD_SCREEN="$SCREEN"
pgrep -f pyecloud-watchdog >/dev/null 2>&1 || \
    setsid nohup bash /usr/local/bin/pyecloud-watchdog \
        > "$LOG_DIR/watchdog.log" 2>&1 &

# Optional session time limit (PYECLOUD_SESSION_LIMIT minutes, 0 = off).
pkill -f pyecloud-session-limit 2>/dev/null || true
case "${PYECLOUD_SESSION_LIMIT:-0}" in
    ''|*[!0-9]*) ;;
    *)
        if [ "${PYECLOUD_SESSION_LIMIT:-0}" -gt 0 ]; then
            setsid nohup env PYECLOUD_SESSION_LIMIT="$PYECLOUD_SESSION_LIMIT" \
                bash /usr/local/bin/pyecloud-session-limit \
                > "$LOG_DIR/session-limit.log" 2>&1 &
        fi
        ;;
esac
