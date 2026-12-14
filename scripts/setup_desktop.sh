#!/bin/bash
# ====================================================================
#  PyeCloud-Kaggle - install the HeavenOS desktop inside a Kaggle
#  notebook.
#
#  Kaggle gives no Docker and no public ports, so the desktop runs in
#  a virtual display (Xvfb) and is served with noVNC. Run this script
#  once per session, then run start_desktop.sh.
# ====================================================================
set -u

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run this as root (Kaggle notebooks already run as root)."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
export DEBIAN_FRONTEND=noninteractive

echo "[1/4] Installing desktop packages..."
apt-get update -y
apt-get install -y --no-install-recommends \
    xvfb x11vnc novnc websockify \
    xfce4-session xfwm4 xfce4-panel xfce4-settings xfdesktop4 xfce4-terminal \
    thunar plank dbus-x11 xterm \
    imagemagick fonts-dejavu-core ca-certificates curl wget

echo "[2/4] Installing Google Chrome..."
if ! command -v google-chrome >/dev/null 2>&1; then
    wget -q -O /tmp/chrome.deb \
        https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb \
        && apt-get install -y /tmp/chrome.deb \
        && rm -f /tmp/chrome.deb
fi

echo "[3/4] Installing Cloudflare tunnel client..."
if ! command -v cloudflared >/dev/null 2>&1; then
    curl -fsSL -o /usr/local/bin/cloudflared \
        https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 \
        && chmod +x /usr/local/bin/cloudflared
fi

echo "[4/4] Applying the approved-apps policy and desktop layout..."

# ---- App policy: same rule as the HeavenOS image. -------------------
mkdir -p /etc/heavenos
cat > /etc/heavenos/app-policy << 'EOF'
# HeavenOS app policy (PyeCloud).
# Only these applications are approved. External apps and package
# installation are disabled for the desktop.
google-chrome
xfce4-terminal
thunar
EOF
touch /etc/heavenos/external-apps-disabled

# ---- Wallpaper ------------------------------------------------------
mkdir -p /usr/share/backgrounds
install -m 0644 "$SCRIPT_DIR/../assets/lotus.png" \
    /usr/share/backgrounds/pyecloud-lotus.png

# ---- XFCE desktop XML (wallpaper per monitor) -----------------------
XFCONF_DIR="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
mkdir -p "$XFCONF_DIR"
cat > "$XFCONF_DIR/xfce4-desktop.xml" << 'EOF'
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

# ---- Desktop icons (approved apps only) -----------------------------
DESKTOP_DIR="$HOME/Desktop"
mkdir -p "$DESKTOP_DIR"

cat > "$DESKTOP_DIR/Chrome.desktop" << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=Google Chrome
Comment=Built-in web browser
Exec=google-chrome --no-sandbox --test-type --disable-gpu-sandbox --disable-dev-shm-usage
Icon=google-chrome
Terminal=false
Categories=Network;WebBrowser;
EOF

cat > "$DESKTOP_DIR/Terminal.desktop" << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=Terminal
Comment=Open Terminal
Exec=xfce4-terminal
Icon=utilities-terminal
Terminal=false
Categories=System;TerminalEmulator;
EOF

cat > "$DESKTOP_DIR/Files.desktop" << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=Files
Comment=Browse the Kaggle workspace
Exec=thunar /kaggle/working
Icon=system-file-manager
Terminal=false
Categories=System;FileManager;
EOF

chmod +x "$DESKTOP_DIR"/*.desktop

# ---- Plank dock: approved apps only, no installer item --------------
PLANK_DIR="$HOME/.config/plank/dock1/launchers"
mkdir -p "$PLANK_DIR"

write_dock_item() {
    cat > "$PLANK_DIR/$1.dockitem" << EOF
[PlankDockItemPreferences]
Launcher=file://$DESKTOP_DIR/$1.desktop
EOF
}
write_dock_item Chrome
write_dock_item Terminal
write_dock_item Files

# ---- Disable the desktop "install / run any file" paths -------------
# No .exe / .deb / .AppImage runner is installed, and the file manager
# does not execute files on double click.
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

echo ""
echo "Setup done. Next: bash $SCRIPT_DIR/start_desktop.sh"
