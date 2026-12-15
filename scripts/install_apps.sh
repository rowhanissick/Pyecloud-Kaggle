#!/bin/bash
# Background installer for the optional dock apps and browser debs.
# Setup starts this in the background so the desktop opens sooner.
# Set PYECLOUD_WAIT_APPS=1 to run it in the foreground.
#
# Env:
#   PYECLOUD_LITE=1        only Chrome, Terminal and Files
#   PYECLOUD_APPS="name,.." install only these (chrome,code,discord,gimp,blender,
#                           krita,kdenlive,audacity,vlc,filezilla)
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/common.sh"

mkdir -p "$PYE_DIR" "$LOG_DIR"
LOG="$OUT_DIR/apps_install.log"
exec >> "$LOG" 2>&1

echo "PyeCloud apps install  $(date '+%Y-%m-%d %H:%M:%S')"
export DEBIAN_FRONTEND=noninteractive

LITE="${PYECLOUD_LITE:-0}"
APPS="${PYECLOUD_APPS:-all}"

want() {  # app name
    if [ "$LITE" = "1" ]; then
        case "$1" in chrome|terminal|files) return 0 ;; *) return 1 ;; esac
    fi
    [ "$APPS" = "all" ] && return 0
    case ",$APPS," in *",$1,"*) return 0 ;; *) return 1 ;; esac
}

DL_DIR=/tmp/pyecloud-dl
mkdir -p "$DL_DIR"
DL_PIDS=""
start_dl() {  # url, output file
    wget -q -O "$2" "$1" &
    DL_PIDS="$DL_PIDS $!"
}

# ---- Downloads start first, apt runs at the same time ---------------
if want chrome && ! command -v google-chrome >/dev/null 2>&1; then
    start_dl "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" \
        "$DL_DIR/chrome.deb"
fi
if want code && ! command -v code >/dev/null 2>&1; then
    start_dl "https://update.code.visualstudio.com/latest/linux-deb-x64/stable" \
        "$DL_DIR/code.deb"
fi
if want discord && ! command -v discord >/dev/null 2>&1; then
    start_dl "https://discord.com/api/download?platform=linux&format=deb" \
        "$DL_DIR/discord.deb"
fi

# ---- Apt dock apps: one apt run, with per-package fallback ----------
DOCK_PKGS=""
for app in gimp blender krita kdenlive audacity vlc filezilla; do
    want "$app" || continue
    if apt-cache show "$app" >/dev/null 2>&1; then
        DOCK_PKGS="$DOCK_PKGS $app"
    else
        echo "skipped: $app (not in apt sources)"
    fi
done
if [ -n "$DOCK_PKGS" ]; then
    echo "Installing apt apps:$DOCK_PKGS"
    if ! apt-get install -y --no-install-recommends $DOCK_PKGS >/dev/null 2>&1; then
        for pkg in $DOCK_PKGS; do
            apt-get install -y --no-install-recommends "$pkg" >/dev/null 2>&1 \
                || echo "skipped: $pkg"
        done
    fi
fi

for pid in $DL_PIDS; do
    wait "$pid" 2>/dev/null || true
done

# ---- Browser debs: one apt run, with per-file fallback --------------
DEBS=""
for f in "$DL_DIR/chrome.deb" "$DL_DIR/code.deb" "$DL_DIR/discord.deb"; do
    [ -f "$f" ] || continue
    if dpkg-deb --info "$f" >/dev/null 2>&1; then
        DEBS="$DEBS $f"
    else
        echo "skipped: $(basename "$f") download failed"
    fi
done
if [ -n "$DEBS" ]; then
    if ! apt-get install -y --no-install-recommends $DEBS >/dev/null 2>&1; then
        for f in $DEBS; do
            apt-get install -y --no-install-recommends "$f" >/dev/null 2>&1 \
                || echo "skipped: $(basename "$f")"
        done
    fi
fi
rm -rf "$DL_DIR"

# ---- Refresh desktop icons, dock items and the app-menu policy ------
bash "$SCRIPT_DIR/apply_dock.sh"
bash "$SCRIPT_DIR/apply_policy.sh"

date > "$PYE_DIR/apps.done"
echo "Apps install done  $(date '+%Y-%m-%d %H:%M:%S')"
