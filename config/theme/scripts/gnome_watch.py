#!/usr/bin/env python3
"""Bridge GNOME's style toggle to the Magi palette.

GNOME Control Center flips org.gnome.desktop.interface color-scheme. The
magi-theme-watch user service keeps this script running; it watches that key
and asks theme.py to resync the palette. Each event runs a fresh sync process
so theme.py's live checkout code is picked up, and theme.py's lock makes its
own color-scheme writes and GTK4 reload flips idempotent.
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
IFACE = "org.gnome.desktop.interface"


def sync_once():
    import theme

    theme.sync_from_gnome()
    return 0


def watch():
    try:
        monitor = subprocess.Popen(
            ["gsettings", "monitor", IFACE, "color-scheme"],
            stdout=subprocess.PIPE,
            text=True,
        )
    except OSError as exc:
        print(f"gnome_watch: {exc}", file=sys.stderr)
        return 1
    try:
        subprocess.run(
            [sys.executable, str(Path(__file__).resolve()), "--sync"],
            check=False,
        )
        for _line in monitor.stdout:
            subprocess.run(
                [sys.executable, str(Path(__file__).resolve()), "--sync"],
                check=False,
            )
    finally:
        monitor.terminate()
        try:
            monitor.wait(timeout=2)
        except subprocess.TimeoutExpired:
            monitor.kill()
    return monitor.returncode or 0


def main():
    if sys.argv[1:] == ["--sync"]:
        return sync_once()
    return watch()


if __name__ == "__main__":
    sys.exit(main())
