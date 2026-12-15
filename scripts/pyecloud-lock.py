#!/usr/bin/env python3
"""PyeCloud lock screen.

Covers the desktop with a fullscreen panel. It unlocks when the VNC password
(taken from the first start of the desktop) is typed. Esc does not close it.
"""

import hashlib
import os
import sys

try:
    import gi

    gi.require_version("Gtk", "3.0")
    from gi.repository import Gdk, Gtk
except Exception:  # no GTK bindings available
    sys.exit(2)

HASH_FILE = os.path.expanduser("~/.pyecloud-lock.hash")

CSS = b"""
entry {
    font-size: 16px;
    padding: 10px 14px;
    border-radius: 10px;
    background-color: rgba(15, 22, 38, 0.95);
    color: #f8fafc;
    border: 1px solid rgba(255, 255, 255, 0.18);
}
"""


def password_ok(text):
    try:
        with open(HASH_FILE, "r", encoding="utf-8") as handle:
            wanted = handle.read().strip()
    except OSError:
        return True
    got = hashlib.sha256(text.encode("utf-8")).hexdigest()
    return got == wanted


class LockWindow(Gtk.Window):
    def __init__(self):
        super().__init__(type=Gtk.WindowType.TOPLEVEL)
        self.set_decorated(False)
        self.fullscreen()
        self.set_keep_above(True)
        self.set_app_paintable(True)

        screen = Gdk.Screen.get_default()
        visual = screen.get_rgba_visual() if screen is not None else None
        if visual is not None:
            self.set_visual(visual)

        provider = Gtk.CssProvider()
        provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(
            screen, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        box.set_valign(Gtk.Align.CENTER)
        box.set_halign(Gtk.Align.CENTER)

        title = Gtk.Label()
        title.set_markup(
            "<span size='xx-large' weight='bold' foreground='#f8fafc'>"
            "HeavenOS is locked</span>"
        )
        tip = Gtk.Label()
        tip.set_markup(
            "<span foreground='#94a3b8'>Type your VNC password to unlock</span>"
        )
        self.entry = Gtk.Entry()
        self.entry.set_visibility(False)
        self.entry.set_width_chars(24)
        self.entry.set_placeholder_text("Password")
        self.entry.connect("activate", self.on_unlock)
        self.msg = Gtk.Label()
        self.msg.set_markup("<span foreground='#f87171'> </span>")

        box.pack_start(title, False, False, 0)
        box.pack_start(tip, False, False, 0)
        box.pack_start(self.entry, False, False, 0)
        box.pack_start(self.msg, False, False, 0)
        self.add(box)

        self.connect("draw", self.on_draw)
        self.connect("key-press-event", self.on_key)

    def on_draw(self, _widget, cr):
        cr.set_source_rgba(0.04, 0.06, 0.11, 0.985)
        cr.paint()
        return False

    def on_key(self, _widget, event):
        # Esc and other close keys must not dismiss the lock screen.
        if event.keyval == Gdk.KEY_Escape:
            return True
        return False

    def on_unlock(self, *_args):
        if password_ok(self.entry.get_text()):
            Gtk.main_quit()
        else:
            self.msg.set_markup("<span foreground='#f87171'>Wrong password</span>")
            self.entry.set_text("")


def main():
    if not os.path.exists(HASH_FILE):
        print("No lock password set. Start the desktop first.")
        return 1
    win = LockWindow()
    win.show_all()
    win.entry.grab_focus()
    # Grab the keyboard so typing does not reach windows under the lock.
    try:
        seat = Gdk.Display.get_default().get_default_seat()
        seat.grab(
            win.get_window(),
            Gdk.SeatCapabilities.KEYBOARD,
            True,
            None,
            None,
            None,
            None,
            None,
        )
    except Exception:
        pass
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
