#!/bin/bash
# ====================================================================
#  PyeCloud - install the HeavenOS desktop in a cloud notebook.
#  Works on Kaggle and Google Colab (run as root).
#
#  Fast mode: the core desktop installs now. Optional dock apps and the
#  browser downloads run in the background (install_apps.sh), so the
#  desktop can start sooner. Set PYECLOUD_WAIT_APPS=1 to wait for them.
#
#  Env:
#    PYECLOUD_LITE=1        only Chrome, Terminal and Files
#    PYECLOUD_APPS="a,b"    only these apps: chrome,code,discord,gimp,
#                           blender,krita,kdenlive,audacity,vlc,filezilla
#    PYECLOUD_WAIT_APPS=1   install the apps before setup returns
#    PYECLOUD_FORCE=1       run the core install again even if it is done
#    PYECLOUD_APT_UPDATE=1  force "apt-get update" even if lists exist
# ====================================================================
set -u

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run this as root (Kaggle and Colab notebooks run as root)."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ASSETS="$SCRIPT_DIR/../assets"
. "$SCRIPT_DIR/common.sh"

export DEBIAN_FRONTEND=noninteractive
mkdir -p "$OUT_DIR" "$LOG_DIR" "$PYE_DIR"
LOG="$OUT_DIR/setup.log"

# Log to the file and to the screen.
exec > >(tee -a "$LOG") 2>&1

echo "PyeCloud setup  $(date '+%Y-%m-%d %H:%M:%S')"

DL_DIR=/tmp/pyecloud-dl
mkdir -p "$DL_DIR"
CF_PID=""

# ---- 1. Core desktop packages + tunnel client -----------------------
if [ -f "$PYE_DIR/setup.done" ] && [ "${PYECLOUD_FORCE:-0}" != "1" ]; then
    echo "[1/4] Core desktop already installed - skipping apt."
else
    echo "[1/4] Installing desktop packages..."
    # Download cloudflared in the background while apt runs.
    if ! command -v cloudflared >/dev/null 2>&1; then
        curl -fsSL -o "$DL_DIR/cloudflared" \
            https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 &
        CF_PID=$!
    fi

    # Refresh the package lists only when they are missing or on request.
    if [ "${PYECLOUD_APT_UPDATE:-0}" = "1" ] || ! ls /var/lib/apt/lists/*Packages* >/dev/null 2>&1; then
        apt-get update -y
    fi
    install_pkgs() {
        apt-get install -y --no-install-recommends \
            xvfb x11vnc novnc websockify x11-utils x11-xserver-utils \
            xfce4-session xfwm4 xfce4-panel xfce4-settings xfdesktop4 xfce4-terminal \
            thunar plank dbus-x11 xterm \
            picom arc-theme papirus-icon-theme gnome-themes-extra \
            autocutsel xprintidle python3-gi gir1.2-gtk-3.0 zenity xfce4-notifyd \
            pulseaudio pulseaudio-utils \
            imagemagick fonts-dejavu-core ca-certificates curl wget
    }
    if ! install_pkgs; then
        echo "WARN: package install failed (old package lists). Updating lists and retrying..."
        apt-get update -y
        install_pkgs || true
    fi

    if [ -n "$CF_PID" ]; then
        wait "$CF_PID" 2>/dev/null || true
        if [ -s "$DL_DIR/cloudflared" ] && ! command -v cloudflared >/dev/null 2>&1; then
            install -m 0755 "$DL_DIR/cloudflared" /usr/local/bin/cloudflared
        fi
        rm -f "$DL_DIR/cloudflared"
    fi
    if command -v cloudflared >/dev/null 2>&1 \
        && command -v picom >/dev/null 2>&1 && command -v x11vnc >/dev/null 2>&1 \
        && command -v dbus-launch >/dev/null 2>&1; then
        date > "$PYE_DIR/setup.done"
    else
        rm -f "$PYE_DIR/setup.done"
        echo "WARN: setup is incomplete (packages or cloudflared missing). Run this setup again."
    fi
fi

echo "[2/4] Installing desktop tools, theme and wallpaper..."

# ---- Scripts: keep a full copy, link the tools into /usr/local/bin --
install -d "$PYE_DIR/scripts"
cp -f "$SCRIPT_DIR"/*.sh "$SCRIPT_DIR"/*.py \
    "$SCRIPT_DIR/pyecloud-screenshot" "$SCRIPT_DIR/pyecloud-record" \
    "$SCRIPT_DIR/pyecloud-theme" "$SCRIPT_DIR/pyecloud-apps" \
    "$PYE_DIR/scripts/"
chmod 0755 "$PYE_DIR/scripts"/*

install -m 0755 "$SCRIPT_DIR/selfcheck.sh" /usr/local/bin/pyecloud-selfcheck
install -m 0755 "$SCRIPT_DIR/stop_desktop.sh" /usr/local/bin/pyecloud-stop
install -m 0755 "$SCRIPT_DIR/heaven-glass.sh" /usr/local/bin/pyecloud-glass
install -m 0755 "$SCRIPT_DIR/pyecloud-screenshot" /usr/local/bin/pyecloud-screenshot
install -m 0755 "$SCRIPT_DIR/pyecloud-record" /usr/local/bin/pyecloud-record
install -m 0755 "$SCRIPT_DIR/pyecloud-lock.py" /usr/local/bin/pyecloud-lock
install -m 0755 "$SCRIPT_DIR/pyecloud-idle-lock.sh" /usr/local/bin/pyecloud-idle-lock
install -m 0755 "$SCRIPT_DIR/heaven-welcome.py" /usr/local/bin/heaven-welcome.py
install -m 0755 "$SCRIPT_DIR/pyecloud-theme" /usr/local/bin/pyecloud-theme
install -m 0755 "$SCRIPT_DIR/pyecloud-apps" /usr/local/bin/pyecloud-apps
install -m 0755 "$SCRIPT_DIR/pyecloud-watchdog.sh" /usr/local/bin/pyecloud-watchdog
install -m 0755 "$SCRIPT_DIR/pyecloud-session-limit.sh" /usr/local/bin/pyecloud-session-limit
mkdir -p "$WORK_DIR/wallpapers"

# ---- Root-level GPU name mask --------------------------------------
install -m 0755 "$SCRIPT_DIR/gpu-mask.sh" /usr/local/bin/pyecloud-gpu-mask
bash "$SCRIPT_DIR/gpu-mask.sh"

# ---- App policy: same rule as the HeavenOS image --------------------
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
exec code --no-sandbox --disable-gpu --user-data-dir="$HOME/.vscode-cloud" "$@"
EOF

cat > /usr/local/bin/pyecloud-discord << 'EOF'
#!/bin/bash
exec discord --no-sandbox --disable-gpu --disable-dev-shm-usage "$@"
EOF

chmod +x /usr/local/bin/pyecloud-chrome /usr/local/bin/pyecloud-code /usr/local/bin/pyecloud-discord

# ---- Assets: wallpaper and compositor -------------------------------
mkdir -p /usr/share/backgrounds
install -m 0644 "$ASSETS/lotus.png" /usr/share/backgrounds/pyecloud-lotus.png
rm -f /usr/share/backgrounds/xfce/*.png 2>/dev/null || true
install -m 0644 "$ASSETS/picom.conf" /etc/xdg/pyecloud-picom.conf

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
    <property name="EnableInputFeedbackSounds" type="bool" value="false"/>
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

# ---- GTK glass CSS + smoother (no GTK animation) --------------------
cat > "$HOME/.config/gtk-3.0/gtk.css" << 'EOF'
/* PyeCloud - glass, dark, HeavenOS-style */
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
    transition: background-color 120ms ease, border-color 120ms ease, color 100ms ease;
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

# GTK animations off: software rendering stays smooth.
cat > "$HOME/.config/gtk-3.0/settings.ini" << 'EOF'
[Settings]
gtk-enable-animations=0
EOF
cp "$HOME/.config/gtk-3.0/settings.ini" "$HOME/.config/gtk-4.0/settings.ini" 2>/dev/null || true

# ---- Plank dock settings --------------------------------------------
DOCK_THEME="Default"
[ -d /usr/share/plank/themes/Matte ] && DOCK_THEME="Matte"
[ -d /usr/share/plank/themes/Transparency ] && DOCK_THEME="Transparency"

mkdir -p "$HOME/.config/plank/dock1"
cat > "$HOME/.config/plank/dock1/settings" << EOF
[PlankDockPreferences]
Theme=$DOCK_THEME
IconSize=48
ZoomFactor=1.2
HideMode=0
Alignment=3
UnhideDelay=50
HideDelay=100
EOF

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

echo "[3/4] Applying the app policy and desktop icons..."
bash "$PYE_DIR/scripts/apply_policy.sh"
bash "$PYE_DIR/scripts/apply_dock.sh"

echo "[4/4] Optional apps..."
if [ -f "$PYE_DIR/apps.done" ]; then
    echo "  Apps already installed."
elif [ "${PYECLOUD_WAIT_APPS:-0}" = "1" ]; then
    echo "  Installing apps now (this takes the longest)..."
    bash "$PYE_DIR/scripts/install_apps.sh"
else
    setsid nohup bash "$PYE_DIR/scripts/install_apps.sh" </dev/null >/dev/null 2>&1 &
    echo "  Apps install in the background. The desktop can start now."
    echo "  Log: $OUT_DIR/apps_install.log"
fi

echo ""
echo "Done."
echo "Dock apps now: $(ls "$HOME/.config/plank/dock1/launchers" 2>/dev/null | wc -l)"
echo "Next: start the desktop (it asks you to set a VNC password)."
