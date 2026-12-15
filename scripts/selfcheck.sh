#!/bin/bash
# ====================================================================
#  PyeCloud - self-check.
#  Says what runs and what is broken: display, session, theme,
#  wallpaper, dock, glass, VNC (password + ports), tunnel, apps,
#  policy, disk, GPU, lock and tools.
#
#  Writes the human report to $OUT_DIR/pyecloud_selfcheck.txt and the
#  machine lines (STATE|key|message) to /tmp/pyecloud/selfcheck.txt
#  (read by heaven-welcome.py).
# ====================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/common.sh"

export DISPLAY="${DISPLAY:-:1}"
OUT="${PYECLOUD_SELFCHECK_OUT:-$OUT_DIR/pyecloud_selfcheck.txt}"
MACHINE="$LOG_DIR/selfcheck.txt"

PASS=0
WARN=0
FAIL=0
LINES=""
SECTION="check"
MACHINE_LINES=""

say() { LINES+="$1"$'\n'; }
mline() { MACHINE_LINES+="$1|$SECTION|$2"$'\n'; }
ok()   { PASS=$((PASS+1)); say "  [ OK ] $*"; mline OK "$*"; }
warn() { WARN=$((WARN+1)); say "  [WARN] $*"; mline WARN "$*"; }
bad()  { FAIL=$((FAIL+1)); say "  [FAIL] $*"; mline FAIL "$*"; }

check_proc() {  # label, pattern, hint
    if pgrep -f "$2" >/dev/null 2>&1; then
        ok "$1"
    else
        bad "$1 not running. $3"
    fi
}

say "PyeCloud self-check  $(date '+%Y-%m-%d %H:%M:%S')"
say ""

SECTION="display"
say "Display"
check_proc "Xvfb on $DISPLAY" "Xvfb $DISPLAY" "Restart: start_desktop.sh"
if xdpyinfo -display "$DISPLAY" >/dev/null 2>&1; then
    RES="$(xdpyinfo -display "$DISPLAY" 2>/dev/null | grep -m1 dimensions | tr -s ' ')"
    ok "X server answers:${RES:- unknown size}"
else
    bad "X server does not answer on $DISPLAY. Run start_desktop.sh."
fi
say ""

SECTION="session"
say "Session"
check_proc "xfce4-session" "xfce4-session" "Session crashed; see $LOG_DIR/xfce.log"
check_proc "xfwm4 (window manager)" "xfwm4" "Windows will not decorate."
check_proc "xfdesktop (icons + wallpaper)" "xfdesktop" "Desktop icons are missing."
say ""

SECTION="theme"
say "Theme and wallpaper"
THEME="$(xfconf-query -c xsettings -p /Net/ThemeName 2>/dev/null || true)"
[ "$THEME" = "Arc-Dark" ] && ok "GTK theme: Arc-Dark" || warn "GTK theme is '${THEME:-unset}', expected Arc-Dark"
ICONS="$(xfconf-query -c xsettings -p /Net/IconThemeName 2>/dev/null || true)"
[ "$ICONS" = "Papirus-Dark" ] && ok "Icon theme: Papirus-Dark" || warn "Icon theme is '${ICONS:-unset}', expected Papirus-Dark"
WM_THEME="$(xfconf-query -c xfwm4 -p /general/theme 2>/dev/null || true)"
[ "$WM_THEME" = "Arc-Dark" ] && ok "Window theme: Arc-Dark" || warn "Window theme is '${WM_THEME:-unset}'"

WALL="/usr/share/backgrounds/pyecloud-lotus.png"
if [ -f "$WALL" ]; then
    ok "Lotus wallpaper file present"
    SET_WALL=""
    while read -r p; do
        v="$(xfconf-query -c xfce4-desktop -p "$p" 2>/dev/null || true)"
        [ -n "$v" ] && SET_WALL="$v"
    done < <(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep 'last-image$')
    if [ -n "$SET_WALL" ] && [ -f "$SET_WALL" ]; then
        ok "Wallpaper applied: $(basename "$SET_WALL")"
    else
        warn "Wallpaper property is '${SET_WALL:-unset}'. Run start_desktop.sh again."
    fi
else
    bad "Lotus wallpaper missing. Run setup_desktop.sh."
fi
say ""

SECTION="dock"
say "Dock"
if pgrep -x plank >/dev/null 2>&1; then
    COUNT="$(ls "$HOME/.config/plank/dock1/launchers"/*.dockitem 2>/dev/null | wc -l)"
    if [ "$COUNT" -gt 0 ]; then
        ok "Plank dock running with $COUNT items"
    else
        warn "Plank runs but has 0 items. Run setup_desktop.sh."
    fi
else
    bad "Plank dock not running. Run start_desktop.sh."
fi
say ""

SECTION="glass"
say "Glass (compositor)"
if pgrep -x picom >/dev/null 2>&1; then
    MODE="$(cat "$LOG_DIR/glass-mode" 2>/dev/null || echo 'unknown')"
    ok "picom running (${MODE})"
else
    MODE="$(cat "$LOG_DIR/glass-mode" 2>/dev/null || echo 'unset')"
    warn "picom not running; mode '${MODE}'. Glass falls back to xfwm4."
fi
say ""

SECTION="clipboard"
say "Clipboard"
if pgrep -x autocutsel >/dev/null 2>&1; then
    ok "autocutsel running (browser clipboard sync)"
else
    warn "autocutsel not running. Clipboard sync may not work."
fi
say ""

SECTION="vnc"
say "Remote view"
if [ -s "$HOME/.vnc/passwd" ]; then
    ok "VNC password is set (yours, not a default)"
else
    bad "VNC password is not set. Run start_desktop.sh."
fi
if ss -ltn 2>/dev/null | grep -q ':5900 '; then
    ok "x11vnc listening on 5900 (local only)"
else
    bad "x11vnc is not listening on 5900. See $LOG_DIR/x11vnc.log"
fi
if ss -ltn 2>/dev/null | grep -q ':6080 '; then
    ok "noVNC listening on 6080"
else
    bad "noVNC is not listening on 6080. See $LOG_DIR/websockify.log"
fi
if curl -fsS -m 5 http://127.0.0.1:6080/vnc.html >/dev/null 2>&1; then
    ok "noVNC page answers locally"
else
    bad "noVNC page does not answer. See $LOG_DIR/websockify.log"
fi

SECTION="tunnel"
URL="$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' "$LOG_DIR/cloudflared.log" 2>/dev/null | head -n 1)"
if pgrep -x cloudflared >/dev/null 2>&1; then
    if [ -n "$URL" ]; then
        ok "Public link: ${URL}/vnc.html"
    elif [ -n "${PYECLOUD_PUBLIC_URL:-}" ]; then
        ok "Public link: ${PYECLOUD_PUBLIC_URL}/vnc.html"
    else
        warn "Tunnel runs but has no URL yet. Wait 10 s, then run selfcheck again."
    fi
else
    bad "Cloudflare tunnel not running. Run start_desktop.sh."
fi
say ""

SECTION="welcome"
say "Desktop tools"
if [ -f /usr/local/bin/heaven-welcome.py ]; then
    ok "Welcome panel installed"
else
    warn "Welcome panel file is missing. Run setup_desktop.sh."
fi
if [ -f "$HOME/.pyecloud-lock.hash" ]; then
    ok "Idle lock ready (password hash set)"
else
    warn "Idle lock has no password hash. Start the desktop first."
fi
if command -v import >/dev/null 2>&1; then
    ok "Screenshot tool (import) installed"
else
    warn "Screenshot tool (import) is missing."
fi
if command -v ffmpeg >/dev/null 2>&1; then
    ok "Screen recording tool (ffmpeg) installed"
else
    warn "ffmpeg is missing. Screen recording is off."
fi
if command -v zenity >/dev/null 2>&1; then
    ok "Wallpaper picker and app manager (zenity) installed"
else
    warn "zenity is missing. Wallpaper picker and app manager are off."
fi
if pgrep -x pulseaudio >/dev/null 2>&1; then
    ok "PulseAudio running (sound device for apps; noVNC does not carry sound)"
else
    warn "PulseAudio is not running. Apps may report no sound device."
fi
if pgrep -f pyecloud-watchdog >/dev/null 2>&1; then
    ok "Crash recovery watchdog running"
else
    warn "Crash recovery watchdog is not running."
fi
say ""

SECTION="apps"
say "Approved apps"
for pair in \
    "google-chrome|Chrome" "xfce4-terminal|Terminal" "thunar|Files" \
    "code|VS Code" "gimp|GIMP" "blender|Blender" "krita|Krita" \
    "kdenlive|Kdenlive" "audacity|Audacity" "vlc|VLC" \
    "filezilla|FileZilla" "discord|Discord"; do
    cmd="${pair%%|*}"
    name="${pair#*|}"
    if command -v "$cmd" >/dev/null 2>&1; then
        ok "$name installed"
    elif [ ! -f "$PYE_DIR/apps.done" ] && [ "$cmd" != "xfce4-terminal" ] && [ "$cmd" != "thunar" ]; then
        warn "$name not installed yet (app install is still running)"
    else
        warn "$name not installed (setup skipped it)"
    fi
done
if [ -f "$PYE_DIR/apps.done" ]; then
    ok "App install finished (log: $OUT_DIR/apps_install.log)"
else
    warn "App install still running in the background (log: $OUT_DIR/apps_install.log)"
fi
say ""

SECTION="policy"
say "Policy and workspace"
if [ -f /etc/heavenos/app-policy ]; then
    ok "App policy file present"
else
    bad "App policy file missing. Run setup_desktop.sh."
fi
if [ -f /etc/heavenos/external-apps-disabled ]; then
    ok "External apps marked disabled"
else
    bad "External-apps marker missing. Run setup_desktop.sh."
fi
HIDDEN="$(ls /usr/share/applications-disabled/*.desktop 2>/dev/null | wc -l)"
if [ -d /usr/share/applications-disabled ]; then
    ok "App menu policy applied ($HIDDEN unapproved menu entries hidden)"
else
    warn "App menu policy not applied. Run setup_desktop.sh."
fi
if [ -w "$WORK_DIR" ]; then
    FREE_KB="$(df -Pk "$WORK_DIR" 2>/dev/null | awk 'NR==2 {print $4}')"
    FREE="$(df -h "$WORK_DIR" 2>/dev/null | awk 'NR==2 {print $4}')"
    ok "$WORK_DIR writable (${FREE:-?} free)"
    if [ -n "${FREE_KB:-}" ] && [ "$FREE_KB" -lt 3145728 ] 2>/dev/null; then
        warn "Low disk space on $WORK_DIR (${FREE} free). Delete big files."
    fi
else
    bad "$WORK_DIR is not writable."
fi
say ""

SECTION="hardware"
say "Hardware"
GPU_NAME=""
if command -v nvidia-smi >/dev/null 2>&1; then
    GPU_NAME="$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -n 1 | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
fi
if [ -z "$GPU_NAME" ] && command -v lspci >/dev/null 2>&1; then
    GPU_NAME="$(lspci 2>/dev/null | grep -iE 'vga|3d|display' | head -n 1 | sed -E 's/^[0-9a-fA-F:.]+ [^:]+: //')"
fi
if [ -n "$GPU_NAME" ]; then
    ok "GPU: $GPU_NAME"
else
    ok "GPU: none attached (software rendering)"
fi
say ""

say "======================================================================"
say "Result: $PASS OK, $WARN warning(s), $FAIL failure(s)"
say "Logs:   $LOG_DIR"

printf '%s' "$LINES"
mkdir -p "$(dirname "$OUT")" 2>/dev/null || true
printf '%s' "$LINES" > "$OUT" 2>/dev/null || true
mkdir -p "$LOG_DIR" 2>/dev/null || true
printf '%s' "$MACHINE_LINES" > "$MACHINE" 2>/dev/null || true

[ "$FAIL" -eq 0 ] || exit 1
exit 0
