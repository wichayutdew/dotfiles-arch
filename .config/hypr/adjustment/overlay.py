from ctypes import CDLL
import json
import os
from pathlib import Path
import signal
import subprocess
import threading
import time

CDLL("libgtk4-layer-shell.so")

import cairo
import gi

gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
gi.require_version("Gtk4LayerShell", "1.0")
gi.require_foreign("cairo")

from gi.repository import Gdk, Gio, GLib, Gtk, Gtk4LayerShell as LayerShell

from controls import read_state


class AdjustmentOverlay(Gtk.Application):
    def __init__(self):
        super().__init__(
            application_id="io.github.wichayutdew.DesktopAdjustment",
            flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE,
        )
        self.states = {}
        self.latest = {}
        self.last_event = {}
        self.popup_timer = 0
        self.reload_timer = 0
        self.stopped = threading.Event()
        self.subscription = None

    def do_startup(self):
        Gtk.Application.do_startup(self)
        self.hold()
        self.window = Gtk.ApplicationWindow(application=self)
        self.window.add_css_class("adjustment")
        self.window.set_default_size(348, -1)
        LayerShell.init_for_window(self.window)
        LayerShell.set_namespace(self.window, "desktop-adjustment")
        LayerShell.set_layer(self.window, LayerShell.Layer.OVERLAY)
        LayerShell.set_anchor(self.window, LayerShell.Edge.TOP, True)
        LayerShell.set_anchor(self.window, LayerShell.Edge.RIGHT, True)
        LayerShell.set_margin(self.window, LayerShell.Edge.TOP, 8)
        LayerShell.set_margin(self.window, LayerShell.Edge.RIGHT, 8)
        LayerShell.set_exclusive_zone(self.window, 0)
        LayerShell.set_keyboard_mode(self.window, LayerShell.KeyboardMode.NONE)
        self.window.connect("map", self.ignore_input)

        content = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        self.icon = Gtk.Image()
        self.icon.set_pixel_size(24)
        self.track = Gtk.ProgressBar()
        self.track.set_hexpand(True)
        self.track.set_valign(Gtk.Align.CENTER)
        content.append(self.icon)
        content.append(self.track)
        self.window.set_child(content)

        self.style = Gtk.CssProvider()
        self.reload_style()
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), self.style, Gtk.STYLE_PROVIDER_PRIORITY_USER
        )
        palette = Path(__file__).resolve().parents[2] / "waybar" / "tokens"
        self.palette_monitor = Gio.File.new_for_path(str(palette)).monitor_directory(
            Gio.FileMonitorFlags.WATCH_MOVES, None
        )
        self.palette_monitor.connect("changed", self.palette_changed)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, self.stop_service)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, self.stop_service)
        threading.Thread(target=self.monitor_audio, daemon=True).start()
        threading.Thread(target=self.monitor_brightness, daemon=True).start()

    def ignore_input(self, window):
        window.get_surface().set_input_region(cairo.Region())

    def reload_style(self):
        self.reload_timer = 0
        self.style.load_from_path(str(Path(__file__).with_name("style.css")))
        return GLib.SOURCE_REMOVE

    def palette_changed(self, _monitor, file, other_file, _event):
        if not any(f and f.get_basename() == "colors.css" for f in (file, other_file)):
            return
        if self.reload_timer:
            GLib.source_remove(self.reload_timer)
        self.reload_timer = GLib.timeout_add(120, self.reload_style)

    def stop_service(self):
        self.stopped.set()
        if self.subscription and self.subscription.poll() is None:
            self.subscription.terminate()
        self.quit()
        return GLib.SOURCE_REMOVE

    def do_command_line(self, command_line):
        args = command_line.get_arguments()[1:]
        if args == ["watch"]:
            return 0
        if len(args) != 5 or args[0] != "show" or args[1] not in ("volume", "mic", "brightness"):
            return 64
        _, control, level, muted, timestamp = args
        try:
            self.update(control, (float(level), muted == "1"), float(timestamp), "explicit")
        except ValueError:
            return 64
        return 0

    def sample(self, control, source):
        state = read_state(control)
        if state is not None:
            GLib.idle_add(self.update, control, state, time.monotonic(), source)

    def monitor_audio(self):
        while not self.stopped.is_set():
            try:
                with subprocess.Popen(
                    ["pactl", "subscribe"],
                    env={**os.environ, "LC_ALL": "C"},
                    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
                ) as stream:
                    self.subscription = stream
                    if self.stopped.is_set():
                        stream.terminate()
                        break
                    self.sample("volume", "initial")
                    self.sample("mic", "initial")
                    for line in stream.stdout:
                        if self.stopped.is_set():
                            break
                        event = line.strip()
                        if " on sink " in event or " on server" in event:
                            self.sample("volume", "observed")
                        if " on source " in event or " on server" in event:
                            self.sample("mic", "observed")
            except OSError:
                pass
            finally:
                self.subscription = None
            self.stopped.wait(1)

    def monitor_brightness(self):
        self.sample("brightness", "initial")
        while not self.stopped.wait(0.2):
            self.sample("brightness", "observed")

    def update(self, control, state, timestamp, source):
        previous = self.states.get(control)
        latest = self.latest.get(control, 0)
        if timestamp < latest and state != previous:
            return GLib.SOURCE_REMOVE
        if source == "observed" and previous == state:
            return GLib.SOURCE_REMOVE
        self.latest[control] = max(latest, timestamp)
        self.states[control] = state
        if source == "initial" or (source == "observed" and previous is None):
            return GLib.SOURCE_REMOVE
        last = self.last_event.get(control)
        if source == "explicit" and last and last[0] == state and last[2] == "observed":
            if timestamp - last[1] < 0.3:
                return GLib.SOURCE_REMOVE
        self.last_event[control] = state, timestamp, source
        self.show_level(control, *state)
        return GLib.SOURCE_REMOVE

    def show_level(self, control, level, muted):
        icons = {
            "brightness": ("display-brightness-symbolic", "display-brightness-symbolic"),
            "volume": ("audio-volume-high-symbolic", "audio-volume-muted-symbolic"),
            "mic": ("audio-input-microphone-symbolic", "microphone-sensitivity-muted-symbolic"),
        }
        self.icon.set_from_icon_name(icons[control][muted])
        self.track.set_fraction(0 if muted else min(1.0, max(0.0, level)))
        if not self.window.get_visible():
            self.place_on_focused_monitor()
            self.window.set_visible(True)
        if self.popup_timer:
            GLib.source_remove(self.popup_timer)
        self.popup_timer = GLib.timeout_add(1350, self.hide_popup)

    def place_on_focused_monitor(self):
        try:
            monitors = json.loads(subprocess.check_output(
                ["hyprctl", "-j", "monitors"], stderr=subprocess.DEVNULL, timeout=0.25
            ))
            focused = next((item["name"] for item in monitors if item.get("focused")), None)
        except (OSError, ValueError, subprocess.SubprocessError):
            focused = None
        displays = Gdk.Display.get_default().get_monitors()
        for index in range(displays.get_n_items()):
            display = displays.get_item(index)
            if display.get_connector() == focused:
                LayerShell.set_monitor(self.window, display)
                return
        LayerShell.set_monitor(self.window, None)

    def hide_popup(self):
        self.window.set_visible(False)
        self.popup_timer = 0
        return GLib.SOURCE_REMOVE


def run_overlay(args):
    return AdjustmentOverlay().run(["desktop-adjustment", *args])
