#!/bin/bash
# ====================================================================
#  PyeCloud-Kaggle - install the HeavenOS desktop inside a Kaggle
#  notebook: Lotus wallpaper, dark/glass theme, full dock, approved-apps
#  policy.
#
#  Kaggle gives no Docker and no public ports, so the desktop runs in a
#  virtual display (Xvfb) and is served with noVNC. Run this once per
#  session, then run start_desktop.sh.
#
#  Env:
#    PYECLOUD_LITE=1   install only Chrome, Terminal and Files
# ====================================================================
set -u

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run this as root (Kaggle notebooks already run as root)."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ASSETS="$SCRIPT_DIR/../assets"
export DEBIAN_FRONTEND=noninteractive
LITE="${PYECLOUD_LITE:-0}"

echo "[1/5] Downloading apps and installing desktop packages..."
DL_DIR=/tmp/pyecloud-dl
mkdir -p "$DL_DIR"
DL_PIDS=""

start_dl() {  # url, output file
    wget -q -O "$2" "$1" &
    DL_PIDS="$DL_PIDS $!"
}

# Start all downloads in the background, so they run while apt installs
# the desktop packages. One download after another was the slow part.
if ! command -v google-chrome >/dev/null 2>&1; then
    start_dl "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" \
        "$DL_DIR/chrome.deb"
fi
if [ "$LITE" != "1" ]; then
    if ! command -v code >/dev/null 2>&1; then
        start_dl "https://update.code.visualstudio.com/latest/linux-deb-x64/stable" \
            "$DL_DIR/code.deb"
    fi
    if ! command -v discord >/dev/null 2>&1; then
        start_dl "https://discord.com/api/download?platform=linux&format=deb" \
            "$DL_DIR/discord.deb"
    fi
fi
if ! command -v cloudflared >/dev/null 2>&1; then
    curl -fsSL -o "$DL_DIR/cloudflared" \
        https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 &
    DL_PIDS="$DL_PIDS $!"
fi

apt-get update -y
apt-get install -y --no-install-recommends \
    xvfb x11vnc novnc websockify \
    xfce4-session xfwm4 xfce4-panel xfce4-settings xfdesktop4 xfce4-terminal \
    thunar plank dbus-x11 xterm \
    picom arc-theme papirus-icon-theme gnome-themes-extra \
    imagemagick fonts-dejavu-core ca-certificates curl wget

echo "[2/5] Installing downloaded apps..."
for pid in $DL_PIDS; do
    wait "$pid" 2>/dev/null || true
done

# All .deb files go into one apt run. A broken download is left out.
DEBS=""
for f in "$DL_DIR/chrome.deb" "$DL_DIR/code.deb" "$DL_DIR/discord.deb"; do
    [ -f "$f" ] || continue
    if dpkg-deb --info "$f" >/dev/null 2>&1; then
        DEBS="$DEBS $f"
    else
        echo "      skipped: $(basename "$f") download failed"
    fi
done
if [ -n "$DEBS" ]; then
    if ! apt-get install -y --no-install-recommends $DEBS >/dev/null 2>&1; then
        # Batch failed: retry each .deb alone so one bad file does not block the rest.
        for f in $DEBS; do
            apt-get install -y --no-install-recommends "$f" >/dev/null 2>&1 \
                || echo "        skipped: $(basename "$f")"
        done
    fi
fi
if [ -s "$DL_DIR/cloudflared" ] && ! command -v cloudflared >/dev/null 2>&1; then
    install -m 0755 "$DL_DIR/cloudflared" /usr/local/bin/cloudflared
elif ! command -v cloudflared >/dev/null 2>&1; then
    echo "      skipped: cloudflared download failed"
fi
rm -rf "$DL_DIR"

echo "[3/5] Installing the dock apps..."
if [ "$LITE" != "1" ]; then
    # One apt run for all apps is much faster than one run per package.
    # Only packages that exist in the apt sources are added.
    DOCK_PKGS=""
    for pkg in gimp blender krita kdenlive audacity vlc filezilla; do
        if apt-cache show "$pkg" >/dev/null 2>&1; then
            DOCK_PKGS="$DOCK_PKGS $pkg"
        else
            echo "      skipped: $pkg (not in apt sources)"
        fi
    done
    if [ -n "$DOCK_PKGS" ]; then
        echo "      -$DOCK_PKGS"
        if ! apt-get install -y --no-install-recommends $DOCK_PKGS >/dev/null 2>&1; then
            # Batch failed: retry each package alone so one bad app does not block the rest.
            for pkg in $DOCK_PKGS; do
                apt-get install -y --no-install-recommends "$pkg" >/dev/null 2>&1 \
                    || echo "        skipped: $pkg"
            done
        fi
    fi
fi

echo "[4/5] Applying the theme, wallpaper, panel and dock..."

# ---- App policy: same rule as the HeavenOS image. -------------------
mkdir -p /etc/heavenos
cat > /etc/heavenos/app-policy << 'EOF'
# HeavenOS app policy (PyeCloud).
# Only these applications are approved. External apps and package
# installation are disabled for the desktop.
google-chrome
code
discord
blender
gimp
krita
kdenlive
vlc
audacity
filezilla
thunar
xfce4-terminal
EOF
touch /etc/heavenos/external-apps-disabled

# ---- Root-safe app wrappers -----------------------------------------
cat > /usr/local/bin/pyecloud-chrome << 'EOF'
#!/bin/bash
exec google-chrome --no-sandbox --test-type --disable-gpu-sandbox \
    --disable-dev-shm-usage --password-store=basic "$@"
EOF

cat > /usr/local/bin/pyecloud-code << 'EOF'
#!/bin/bash
exec code --no-sandbox --disable-gpu --user-data-dir="$HOME/.vscode-kaggle" "$@"
EOF

cat > /usr/local/bin/pyecloud-discord << 'EOF'
#!/bin/bash
exec discord --no-sandbox --disable-gpu --disable-dev-shm-usage "$@"
EOF

chmod +x /usr/local/bin/pyecloud-chrome /usr/local/bin/pyecloud-code /usr/local/bin/pyecloud-discord

# ---- Wallpaper ------------------------------------------------------
mkdir -p /usr/share/backgrounds
install -m 0644 "$ASSETS/lotus.png" /usr/share/backgrounds/pyecloud-lotus.png
rm -f /usr/share/backgrounds/xfce/*.png 2>/dev/null || true

# ---- XFCE configuration ---------------------------------------------
XF_DIR="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
mkdir -p "$XF_DIR"
mkdir -p "$HOME/.config/gtk-3.0"
mkdir -p "$HOME/.config/gtk-4.0"

cat > "$XF_DIR/xfce4-desktop.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-desktop" version="1.0">
  <property name="backdrop" type="empty">
    <property name="screen0" type="empty">
      <property name="monitor0" type="empty">
        <property name="workspace0" type="empty">
          <property name="color-style" type="int" value="0"/>
          <property name="image-style" type="int" value="5"/>
          <property name="last-image" type="string" value="/usr/share/backgrounds/pyecloud-lotus.png"/>
        </property>
      </property>
      <property name="monitor1" type="empty">
        <property name="workspace0" type="empty">
          <property name="color-style" type="int" value="0"/>
          <property name="image-style" type="int" value="5"/>
          <property name="last-image" type="string" value="/usr/share/backgrounds/pyecloud-lotus.png"/>
        </property>
      </property>
      <property name="monitorVNC-0" type="empty">
        <property name="workspace0" type="empty">
          <property name="color-style" type="int" value="0"/>
          <property name="image-style" type="int" value="5"/>
          <property name="last-image" type="string" value="/usr/share/backgrounds/pyecloud-lotus.png"/>
        </property>
      </property>
    </property>
  </property>
</channel>
EOF

cat > "$XF_DIR/xsettings.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Arc-Dark"/>
    <property name="IconThemeName" type="string" value="Papirus-Dark"/>
    <property name="CursorThemeName" type="string" value="Adwaita"/>
    <property name="EnableEventSounds" type="bool" value="false"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="Noto Sans 10"/>
    <property name="MonospaceFontName" type="string" value="DejaVu Sans Mono 10"/>
    <property name="CursorThemeName" type="string" value="Adwaita"/>
    <property name="DecorationLayout" type="string" value="close,minimize,maximize:"/>
  </property>
</channel>
EOF

cat > "$XF_DIR/xfwm4.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Arc-Dark"/>
    <property name="button_layout" type="string" value="CMH|"/>
    <property name="title_alignment" type="string" value="center"/>
    <property name="title_font" type="string" value="Noto Sans Bold 10"/>
    <property name="use_compositing" type="bool" value="false"/>
    <property name="show_frame_shadow" type="bool" value="false"/>
    <property name="box_move" type="bool" value="false"/>
    <property name="box_resize" type="bool" value="false"/>
  </property>
</channel>
EOF

# ---- Slim glass top bar (menu + clock), like the HeavenOS desk ------
cat > "$XF_DIR/xfce4-panel.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=6;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="size" type="uint" value="34"/>
      <property name="background-style" type="uint" value="1"/>
      <property name="background-rgba" type="array">
        <value type="double" value="0.055"/>
        <value type="double" value="0.075"/>
        <value type="double" value="0.125"/>
        <value type="double" value="0.72"/>
      </property>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="3"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="applicationsmenu">
      <property name="button-title" type="string" value="PyeCloud"/>
      <property name="button-icon" type="string" value="/usr/share/backgrounds/pyecloud-lotus.png"/>
      <property name="show-button-title" type="bool" value="true"/>
      <property name="custom-menu" type="bool" value="false"/>
    </property>
    <property name="plugin-2" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-3" type="string" value="clock">
      <property name="mode" type="uint" value="2"/>
      <property name="digital-layout" type="uint" value="2"/>
      <property name="digital-time-font" type="string" value="Noto Sans Bold 12"/>
      <property name="digital-date-font" type="string" value="Noto Sans 10"/>
    </property>
  </property>
</channel>
EOF

# ---- GTK glass CSS (same idea as HeavenOS) -------------------------
cat > "$HOME/.config/gtk-3.0/gtk.css" << 'EOF'
/* PyeCloud-Kaggle - glass, dark, HeavenOS-style */
@define-color glass_bg rgba(13, 18, 30, 0.78);
@define-color glass_line rgba(255, 255, 255, 0.12);

window, dialog { background-color: #0b1220; color: #e5e7eb; }

headerbar, .titlebar {
    background-color: @glass_bg;
    color: #f8fafc;
    border-bottom: 1px solid @glass_line;
    border-radius: 14px 14px 0 0;
    box-shadow: 0 1px 3px rgba(0,0,0,0.35);
}

menu, .menu, popover, popover.background, tooltip, .context-menu {
    background-color: rgba(15, 22, 38, 0.92);
    border: 1px solid @glass_line;
    border-radius: 12px;
}

button, entry, menuitem, row {
    transition: background-color 150ms ease, border-color 150ms ease, color 120ms ease;
}

button.suggested-action {
    background-image: linear-gradient(135deg, #0284c7, #2563eb);
    color: #ffffff;
    border-radius: 8px;
    border: none;
}

.xfce4-panel {
    background-color: rgba(13, 18, 30, 0.72);
    border-bottom: 1px solid @glass_line;
}

scrollbar slider { background-color: rgba(255,255,255,0.22); border-radius: 8px; }
EOF
cp "$HOME/.config/gtk-3.0/gtk.css" "$HOME/.config/gtk-4.0/gtk.css" 2>/dev/null || true

# ---- Desktop icons ---------------------------------------------------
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

have google-chrome && make_desktop "Google Chrome" "pyecloud-chrome" "google-chrome" "Web browser"
make_desktop "Terminal" "xfce4-terminal" "utilities-terminal" "Open Terminal"
make_desktop "Files" "thunar /kaggle/working" "system-file-manager" "Browse the Kaggle workspace"
have code && make_desktop "VS Code" "pyecloud-code" "vscode" "Code editor"
have gimp && make_desktop "GIMP" "gimp" "gimp" "Photo editor"
have blender && make_desktop "Blender" "blender" "blender" "3D creation suite"
have krita && make_desktop "Krita" "krita" "krita" "Digital painting"
have kdenlive && make_desktop "Kdenlive" "kdenlive" "kdenlive" "Video editor"
have audacity && make_desktop "Audacity" "audacity" "audacity" "Audio editor"
have vlc && make_desktop "VLC" "vlc" "vlc" "Media player"
have filezilla && make_desktop "FileZilla" "filezilla" "filezilla" "FTP client"
have discord && make_desktop "Discord" "pyecloud-discord" "discord" "Voice and chat"

# ---- Plank dock: full HeavenOS set, approved apps only ---------------
PLANK_DIR="$HOME/.config/plank/dock1/launchers"
mkdir -p "$PLANK_DIR"
rm -f "$PLANK_DIR"/*.dockitem

DOCK_THEME="Default"
[ -d /usr/share/plank/themes/Matte ] && DOCK_THEME="Matte"
[ -d /usr/share/plank/themes/Transparency ] && DOCK_THEME="Transparency"

cat > "$HOME/.config/plank/dock1/settings" << EOF
[PlankDockPreferences]
Theme=$DOCK_THEME
IconSize=48
ZoomFactor=1.35
HideMode=0
Alignment=3
UnhideDelay=50
HideDelay=100
EOF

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

# ---- File manager: no "run any file" action -------------------------
mkdir -p "$HOME/.config/Thunar"
cat > "$HOME/.config/Thunar/uca.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<actions>
  <action>
    <icon>utilities-terminal</icon>
    <name>Open Terminal Here</name>
    <unique-id>1700000000000001-1</unique-id>
    <command>xfce4-terminal --working-directory=%f</command>
    <description>Open a terminal in this folder</description>
    <patterns>*</patterns>
    <directories/>
  </action>
</actions>
EOF

# ---- Install the glass helper and the self-check --------------------
install -m 0644 "$ASSETS/picom.conf" /etc/xdg/pyecloud-picom.conf
install -m 0755 "$SCRIPT_DIR/heaven-glass.sh" /usr/local/bin/pyecloud-glass
install -m 0755 "$SCRIPT_DIR/selfcheck.sh" /usr/local/bin/pyecloud-selfcheck

echo "[5/5] Done."
echo ""
echo "Dock apps: $(ls "$PLANK_DIR" | wc -l)"
echo "Next: bash $SCRIPT_DIR/start_desktop.sh"
