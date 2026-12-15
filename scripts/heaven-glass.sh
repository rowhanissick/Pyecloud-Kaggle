#!/bin/bash
# ====================================================================
#  PyeCloud - liquid-glass session polish.
#  Cloud notebooks have no GPU, so picom runs on xrender with a cheap
#  blur kernel (3x3box) to keep software rendering smooth. On failure it
#  falls back to a blur-less compositor and says so.
# ====================================================================
set -u

export DISPLAY="${DISPLAY:-:1}"
LOG_DIR="/tmp/pyecloud"
MODE_FILE="$LOG_DIR/glass-mode"
mkdir -p "$LOG_DIR"

if [ -z "${XDG_RUNTIME_DIR:-}" ] || [ ! -d "${XDG_RUNTIME_DIR:-}" ]; then
    export XDG_RUNTIME_DIR="/tmp/runtime-$(id -u)"
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 700 "$XDG_RUNTIME_DIR"
fi

for _ in $(seq 1 40); do
    xset q >/dev/null 2>&1 && break
    sleep 0.5
done

if ! command -v picom >/dev/null 2>&1; then
    printf 'xfwm4|picom not installed\n' > "$MODE_FILE"
    echo "[PyeCloud] Glass: xfwm4 (picom not installed)."
    exit 0
fi

if pgrep -x picom >/dev/null 2>&1; then
    echo "[PyeCloud] Glass: picom already running."
    exit 0
fi

CONFIG="/etc/xdg/pyecloud-picom.conf"
[ -f "$CONFIG" ] || CONFIG=""

PICOM_HELP="$(picom --help 2>&1 || true)"
supports() { printf '%s' "$PICOM_HELP" | grep -q -- "$1"; }

args_common=(--backend xrender --no-vsync)
if supports --blur-method; then
    args_blur=(--blur-method kernel)
    supports --blur-kern && args_blur+=(--blur-kern 3x3box)
else
    args_blur=()
fi

try_picom() {
    if [ -n "$CONFIG" ]; then
        picom --config "$CONFIG" "$@" -b > "$LOG_DIR/picom.log" 2>&1 || return 1
    else
        picom "$@" -b > "$LOG_DIR/picom.log" 2>&1 || return 1
    fi
    sleep 1
    pgrep -x picom >/dev/null 2>&1
}

STATE="blur"
DETAIL="xrender + kernel blur"
if ! try_picom "${args_common[@]}" "${args_blur[@]}"; then
    STATE="no-blur"
    DETAIL="xrender, blur disabled"
    args_noblur=(--backend xrender --no-vsync)
    supports --blur-method && args_noblur+=(--blur-method none)
    if ! try_picom "${args_noblur[@]}"; then
        STATE="xfwm4"
        DETAIL="picom failed, xfwm4 compositing"
        xfconf-query -c xfwm4 -p /general/use_compositing -s true 2>/dev/null || true
    fi
fi

if pgrep -x picom >/dev/null 2>&1; then
    xfconf-query -c xfwm4 -p /general/use_compositing -s false 2>/dev/null || true
    xfconf-query -c xfwm4 -p /general/show_frame_shadow -s false 2>/dev/null || true
fi

printf '%s|%s\n' "$STATE" "$DETAIL" > "$MODE_FILE"
echo "[PyeCloud] Glass: $STATE - $DETAIL."
