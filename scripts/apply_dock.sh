#!/bin/bash
# Desktop icons and Plank dock items for the installed approved apps.
# Runs during setup and again when the background app install finishes.
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/common.sh"

DESKTOP_DIR="$HOME/Desktop"
mkdir -p "$DESKTOP_DIR"

make_desktop() {  # name, exec, icon, comment
    cat > "$DESKTOP_DIR/$1.desktop" << EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=$1
Comment=$4
Exec=$2
Icon=$3
Terminal=false
StartupNotify=true
EOF
    chmod +x "$DESKTOP_DIR/$1.desktop"
}

have() { command -v "$1" >/dev/null 2>&1; }

# PyeCloud tools
if have xfce4-terminal; then
    make_desktop "System Check" \
        "xfce4-terminal --title='System Check' --hold --command='bash /usr/local/bin/pyecloud-selfcheck'" \
        "utilities-terminal" "Run the PyeCloud desktop self-check"
fi
have import && make_desktop "Screenshot" "pyecloud-screenshot" "camera-photo" \
    "Save a screenshot to $OUT_DIR/screenshots"
have ffmpeg && make_desktop "Record Screen" "pyecloud-record" "media-record" \
    "Start or stop screen recording"
have pyecloud-stop && make_desktop "Stop Desktop" "pyecloud-stop" "process-stop" \
    "Close the tunnel and stop the desktop"
have pyecloud-apps && make_desktop "Apps" "pyecloud-apps" "system-software-install" \
    "Install approved apps"
have pyecloud-theme && make_desktop "Wallpaper" "pyecloud-theme" "preferences-desktop-wallpaper" \
    "Change wallpaper or theme"

# Approved apps (shown only when installed)
have google-chrome && make_desktop "Google Chrome" "pyecloud-chrome" "google-chrome" "Web browser"
make_desktop "Terminal" "xfce4-terminal" "utilities-terminal" "Open Terminal"
make_desktop "Files" "thunar $WORK_DIR" "system-file-manager" "Browse $WORK_DIR"
have code && make_desktop "VS Code" "pyecloud-code" "vscode" "Code editor"
have gimp && make_desktop "GIMP" "gimp" "gimp" "Photo editor"
have blender && make_desktop "Blender" "blender" "blender" "3D creation suite"
have krita && make_desktop "Krita" "krita" "krita" "Digital painting"
have kdenlive && make_desktop "Kdenlive" "kdenlive" "kdenlive" "Video editor"
have audacity && make_desktop "Audacity" "audacity" "audacity" "Audio editor"
have vlc && make_desktop "VLC" "vlc" "vlc" "Media player"
have filezilla && make_desktop "FileZilla" "filezilla" "filezilla" "FTP client"
have discord && make_desktop "Discord" "pyecloud-discord" "discord" "Voice and chat"

# ---- Plank dock: approved apps only ---------------------------------
PLANK_DIR="$HOME/.config/plank/dock1/launchers"
mkdir -p "$PLANK_DIR"
rm -f "$PLANK_DIR"/*.dockitem

add_dock() {  # desktop file base name
    [ -f "$DESKTOP_DIR/$1.desktop" ] || return 0
    cat > "$PLANK_DIR/$1.dockitem" << EOF
[PlankDockItemPreferences]
Launcher=file://$DESKTOP_DIR/$1.desktop
EOF
}

for app in "Google Chrome" "Files" "Terminal" "VS Code" "GIMP" "Blender" \
           "Krita" "Kdenlive" "Audacity" "VLC" "FileZilla" "Discord"; do
    add_dock "$app"
done

# Restart Plank when a desktop is already running, so new icons show up.
if pgrep -x plank >/dev/null 2>&1; then
    pkill -x plank 2>/dev/null || true
    sleep 1
    DISPLAY="${DISPLAY:-:1}" setsid nohup plank > "$LOG_DIR/plank.log" 2>&1 &
fi
