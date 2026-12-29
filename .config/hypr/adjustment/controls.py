#!/usr/bin/env python3

import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

SINK = "@DEFAULT_AUDIO_SINK@"
SOURCE = "@DEFAULT_AUDIO_SOURCE@"
AUDIO_TARGETS = {"volume": SINK, "mic": SOURCE}
AUDIO_ACTIONS = {
    "volume-up": ("set-volume", "-l", "1", SINK, "5%+"),
    "volume-down": ("set-volume", SINK, "5%-"),
    "volume-mute": ("set-mute", SINK, "toggle"),
    "mic-mute": ("set-mute", SOURCE, "toggle"),
}


def backlight_device():
    root = Path(os.environ.get("HYPR_BACKLIGHT_DIR", "/sys/class/backlight"))
    devices = sorted(device for device in root.iterdir() if (device / "brightness").is_file())
    if not devices:
        raise ValueError("no backlight device found")
    config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    try:
        settings = json.loads((config / "swaync" / "config.json").read_text())
        preferred = settings.get("widget-config", {}).get("backlight", {}).get("device")
    except (OSError, ValueError):
        preferred = None
    return next((device for device in devices if device.name == preferred), devices[0])


def read_backlight(device):
    level = int((device / "brightness").read_text())
    maximum = int((device / "max_brightness").read_text())
    if maximum <= 0:
        raise ValueError("invalid maximum brightness")
    return min(1.0, max(0.0, level / maximum))


def read_state(control):
    try:
        if control == "brightness":
            return read_backlight(backlight_device()), False
        output = subprocess.check_output(
            ["wpctl", "get-volume", AUDIO_TARGETS[control]],
            env={**os.environ, "LC_ALL": "C"},
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=2,
        )
        match = re.fullmatch(r"Volume: ([0-9]+(?:\.[0-9]+)?)( \[MUTED\])?", output.strip())
        if match:
            return float(match[1]), bool(match[2])
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    return None


def change_control(action):
    if action in AUDIO_ACTIONS:
        subprocess.run(["wpctl", *AUDIO_ACTIONS[action]], check=True, timeout=2)
        return action.split("-")[0]

    device = backlight_device()
    target = "5%+" if action == "brightness-up" else "5%-"
    subprocess.run(
        ["brightnessctl", "-c", "backlight", "-d", device.name, "-e4", "-n2", "set", target],
        check=True,
        stdout=subprocess.DEVNULL,
        timeout=2,
    )
    return "brightness"


def main(args):
    from_action = len(args) == 1 and args[0] in {*AUDIO_ACTIONS, "brightness-up", "brightness-down"}
    if from_action:
        try:
            control = change_control(args[0])
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"desktop adjustment: {error}", file=sys.stderr)
            return 1
        state = read_state(control)
        if state is None:
            return 0
        level, muted = state
        args = ["show", control, str(level), str(int(muted)), str(time.monotonic())]
    elif args != ["watch"]:
        print("Usage: controls.py watch|volume-up|volume-down|volume-mute|mic-mute|"
              "brightness-up|brightness-down", file=sys.stderr)
        return 64

    sys.dont_write_bytecode = True
    from overlay import run_overlay
    return run_overlay(args)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
