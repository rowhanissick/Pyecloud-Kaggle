#!/bin/bash
# App policy: keep only approved launchers in the application menu.
# Unapproved .desktop files move to /usr/share/applications-disabled.
set -u

APPROVED=" google-chrome code discord blender gimp krita kdenlive vlc audacity filezilla thunar xfce4-terminal xfce4-settings-manager "

SRC="/usr/share/applications"
HIDDEN="/usr/share/applications-disabled"
mkdir -p "$HIDDEN"

for f in "$SRC"/*.desktop; do
    [ -f "$f" ] || continue
    # First word of Exec= is the program name.
    bin="$(sed -n 's/^Exec=//p' "$f" | head -n 1 | awk '{print $1}' | tr -d '"')"
    bin="$(basename "$bin" 2>/dev/null || true)"
    case "$APPROVED" in
        *" $bin "*) ;;
        *) mv -f "$f" "$HIDDEN/" 2>/dev/null || true ;;
    esac
done
