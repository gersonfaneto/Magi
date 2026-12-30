#!/usr/bin/env python3
"""Build the shell's Nix-owned palette bundles from the canonical theme.

Nix runs this at build time and links the result under
$XDG_STATE_HOME/magi/theme/palettes/<tone>.json. Every palette carries the UI
tokens, the Material-ish roles the templates interpolate, and a terminal
section (foot/ANSI, selection, cursor). It also writes the static foot
fallbacks under foot/. theme.py copies the active bundle to current.json and
renders every consumer from it.

The containers and text tiers are blended from the background, foreground and
accent.
"""
import argparse
import json
import sys
from pathlib import Path

from themelib import is_light, read_colors_toml, theme_bundle

THEME = "minimal"
TONES = ("dark", "light")


def foot_ini(bundle):
    """A foot palette for the theme, used for the fallback include."""
    terminal = bundle["terminal"]
    ansi = terminal["ansi"]
    tone = bundle["tone"]

    def strip(value):
        return value.lstrip("#")

    lines = [
        "[main]",
        f"initial-color-theme={tone}",
        "",
        f"[colors-{tone}]",
        f"foreground={strip(terminal['foreground'])}",
        f"background={strip(terminal['background'])}",
        "",
    ]
    for index in range(8):
        lines.append(f"regular{index}={strip(ansi[index])}")
    lines.append("")
    for index in range(8):
        lines.append(f"bright{index}={strip(ansi[index + 8])}")
    lines += [
        "",
        f"selection-foreground={strip(terminal['selection_foreground'])}",
        f"selection-background={strip(terminal['selection_background'])}",
        f"urls={strip(terminal['urls'])}",
        f"cursor={strip(terminal['background'])} {strip(terminal['cursor'])}",
    ]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--themes", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()

    args.out.mkdir(parents=True, exist_ok=True)
    foot = args.out / "foot"
    foot.mkdir()

    written = []
    for tone in TONES:
        path = args.themes / f"{THEME}-{tone}.toml"
        if not path.is_file():
            raise SystemExit(f"missing palette: {path}")
        colors = read_colors_toml(path)
        if colors["mode"] != tone:
            raise SystemExit(f"{path}: mode is {colors['mode']}, expected {tone}")
        if (colors["mode"] == "light") != is_light(colors["background"]):
            raise SystemExit(
                f"{path}: mode {colors['mode']} does not match background {colors['background']}"
            )
        bundle = theme_bundle(colors, tone, tone)
        (args.out / f"{tone}.json").write_text(
            json.dumps(bundle, indent=2, sort_keys=True) + "\n"
        )
        (foot / f"{tone}.ini").write_text(foot_ini(bundle))
        written.append(tone)

    print(" ".join(written))


if __name__ == "__main__":
    sys.exit(main())
