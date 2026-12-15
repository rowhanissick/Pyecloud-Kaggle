#!/usr/bin/env python3
"""HeavenOS (PyeCloud) startup panel for the cloud desktops.

A liquid-glass panel shown when the cloud desktop session starts. It reads
the self-check lines written by selfcheck.sh (/tmp/pyecloud/selfcheck.txt):
    STATE|key|message
Failures keep the panel open instead of auto-dismissing.
"""

import math
import sys

try:
    import gi

    gi.require_version("Gtk", "3.0")
    from gi.repository import Gdk, GLib, Gtk
except Exception:  # no GTK bindings available
    sys.exit(2)

try:
    import cairo
except Exception:  # gradients unavailable, solid glass still works
    cairo = None

WIDTH = 596
CHECK_FILE = "/tmp/pyecloud/selfcheck.txt"

CSS = b"""
label.logo { color: #7dd3fc; font-size: 18px; font-weight: 700; }
label.brand { color: rgba(226, 232, 240, 0.88); font-size: 11px; font-weight: 600; }
label.kicker { color: rgba(148, 163, 184, 0.95); font-size: 11px; font-weight: 600; }
label.headline { color: #f8fafc; font-size: 23px; font-weight: 700; }
label.body { color: rgba(203, 213, 225, 0.9); font-size: 12.5px; }
label.signature { color: rgba(148, 163, 184, 0.9); font-size: 11px; font-weight: 500; }
label.check { color: rgba(203, 213, 225, 0.92); font-size: 11px; }
label.dot-ok { color: #34d399; font-size: 10px; }
label.dot-warn { color: #fbbf24; font-size: 10px; }
label.dot-fail { color: #f87171; font-size: 10px; }
label.chip {
    color: rgba(226, 232, 240, 0.95);
    font-size: 11px;
    font-weight: 600;
    background-color: rgba(255, 255, 255, 0.06);
    border: 1px solid rgba(255, 255, 255, 0.12);
    border-radius: 999px;
    padding: 6px 14px;
}
label.badge {
    color: #7dd3fc;
    font-size: 10px;
    font-weight: 700;
    background-color: rgba(14, 165, 233, 0.16);
    border: 1px solid rgba(56, 189, 248, 0.35);
    border-radius: 999px;
    padding: 4px 12px;
}
label.footer { color: rgba(148, 163, 184, 0.85); font-size: 10.5px; }
"""

DOT_CLASS = {"OK": "dot-ok", "WARN": "dot-warn", "FAIL": "dot-fail"}


def rounded_rect(cr, x, y, w, h, r):
    cr.new_sub_path()
    cr.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    cr.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    cr.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    cr.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    cr.close_path()


def read_checks():
    """Read the machine lines written by selfcheck.sh."""
    checks = []
    try:
        with open(CHECK_FILE, "r", encoding="utf-8") as handle:
            for raw in handle:
                parts = raw.rstrip("\n").split("|", 2)
                if len(parts) == 3:
                    checks.append(tuple(part.strip() for part in parts))
    except OSError:
        pass
    return checks


def chip(text):
    label = Gtk.Label(label=text, xalign=0)
    label.get_style_context().add_class("chip")
    return label


def check_row(status, message):
    row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    dot = Gtk.Label(label="\u25cf")
    dot.get_style_context().add_class(DOT_CLASS.get(status, "dot-fail"))
    text = Gtk.Label(label=message, xalign=0)
    text.set_line_wrap(True)
    text.set_max_width_chars(72)
    text.get_style_context().add_class("check")
    row.pack_start(dot, False, False, 0)
    row.pack_start(text, True, True, 0)
    return row


class WelcomeWindow(Gtk.Window):
    def __init__(self):
        super().__init__(type=Gtk.WindowType.TOPLEVEL)
        self.set_decorated(False)
        self.set_resizable(False)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)
        self.set_keep_above(True)
        self.set_type_hint(Gdk.WindowTypeHint.NOTIFICATION)
        self.set_app_paintable(True)
        self.set_default_size(WIDTH, -1)

        self.checks = read_checks()
        self.has_failures = any(status == "FAIL" for status, _k, _m in self.checks)

        screen = Gdk.Screen.get_default()
        visual = screen.get_rgba_visual() if screen is not None else None
        if visual is not None and screen.is_composited():
            self.set_visual(visual)

        provider = Gtk.CssProvider()
        provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(
            screen, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        self.add(self._build_content())

        display = Gdk.Display.get_default()
        monitor = None
        if display is not None:
            monitor = display.get_primary_monitor() or display.get_monitor(0)
        if monitor is not None:
            area = monitor.get_workarea()
            self.base_x = area.x + max(0, (area.width - WIDTH) // 2)
            self.base_y = area.y + 64
        else:
            self.base_x, self.base_y = 120, 64

        self.progress = 0.0
        self.phase = "in"
        self.timer_id = None

        self.connect("draw", self.on_draw)
        self.connect("button-press-event", self.on_press)
        self.connect("key-press-event", self.on_key)

    def _build_content(self):
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        outer.set_margin_start(30)
        outer.set_margin_end(30)
        outer.set_margin_top(26)
        outer.set_margin_bottom(20)

        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        logo = Gtk.Label(label="\u2601")
        logo.get_style_context().add_class("logo")
        brand = Gtk.Label(label="HEAVEN OS  \u00b7  PYECLOUD", xalign=0)
        brand.get_style_context().add_class("brand")
        badge = Gtk.Label(label="LIVE SESSION")
        badge.get_style_context().add_class("badge")
        top.pack_start(logo, False, False, 0)
        top.pack_start(brand, False, False, 0)
        top.pack_end(badge, False, False, 0)
        outer.pack_start(top, False, False, 20)

        kicker = Gtk.Label(label="YOU ARE CURRENTLY USING", xalign=0)
        kicker.get_style_context().add_class("kicker")
        outer.pack_start(kicker, False, False, 4)

        headline = Gtk.Label(label="HeavenOS in PyeCloud Cloud", xalign=0)
        headline.get_style_context().add_class("headline")
        outer.pack_start(headline, False, False, 4)

        body = Gtk.Label(xalign=0)
        body.set_line_wrap(True)
        body.set_max_width_chars(66)
        body.get_style_context().add_class("body")
        body.set_text(
            "This is the HeavenOS desktop running in a cloud notebook. "
            "Your files stay in the workspace folder."
        )
        outer.pack_start(body, False, False, 14)

        signature = Gtk.Label(label="from PyeCloud team", xalign=0)
        signature.get_style_context().add_class("signature")
        outer.pack_start(signature, False, False, 12)

        chips = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        chips.pack_start(chip("Approved apps only"), False, False, 0)
        chips.pack_start(chip("VNC password is yours"), False, False, 0)
        outer.pack_start(chips, False, False, 14)

        if self.checks:
            rows = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
            for status, _key, message in self.checks:
                rows.pack_start(check_row(status, message), False, False, 0)
            outer.pack_start(rows, False, False, 4)

        footer = Gtk.Label(xalign=0)
        footer.get_style_context().add_class("footer")
        if self.has_failures:
            footer.set_text("Some checks FAILED \u2014 see the red line above. Click to dismiss.")
        elif self.checks:
            footer.set_text("All checks passed \u00b7 Click anywhere to dismiss")
        else:
            footer.set_text("Click anywhere to dismiss")
        outer.pack_end(footer, False, False, 0)
        return outer

    def on_draw(self, widget, cr):
        width = widget.get_allocated_width()
        height = widget.get_allocated_height()

        rounded_rect(cr, 0.5, 0.5, width - 1, height - 1, 20)
        if cairo is not None:
            glass = cairo.LinearGradient(0, 0, width, height)
            glass.add_color_stop_rgba(0.0, 0.086, 0.110, 0.180, 0.90)
            glass.add_color_stop_rgba(0.55, 0.055, 0.075, 0.130, 0.93)
            glass.add_color_stop_rgba(1.0, 0.100, 0.070, 0.160, 0.90)
            cr.set_source(glass)
        else:
            cr.set_source_rgba(0.070, 0.090, 0.150, 0.94)
        cr.fill_preserve()

        cr.set_line_width(1.2)
        cr.set_source_rgba(1, 1, 1, 0.16)
        cr.stroke()
        return False

    def on_press(self, *_args):
        self.start_close()
        return True

    def on_key(self, _widget, event):
        if event.keyval == Gdk.KEY_Escape:
            self.start_close()
            return True
        return False

    def start_close(self):
        if self.phase == "out":
            return
        self.phase = "out"
        self.progress = 0.0
        if self.timer_id is None:
            self.timer_id = GLib.timeout_add(16, self.tick)

    def tick(self):
        if self.phase == "in":
            self.progress = min(1.0, self.progress + 0.07)
            eased = 1.0 - (1.0 - self.progress) ** 3
            self.set_opacity(eased)
            if self.progress >= 1.0:
                self.phase = "hold"
                GLib.timeout_add(900000 if self.has_failures else 8000, self.start_close)
                self.timer_id = None
                return False
        elif self.phase == "out":
            self.progress = min(1.0, self.progress + 0.09)
            self.set_opacity(1.0 - self.progress)
            if self.progress >= 1.0:
                self.timer_id = None
                Gtk.main_quit()
                return False
        return True

    def run(self):
        self.show_all()
        self.move(self.base_x, self.base_y)
        self.set_opacity(0.0)
        self.timer_id = GLib.timeout_add(16, self.tick)


def main():
    win = WelcomeWindow()
    win.run()
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
