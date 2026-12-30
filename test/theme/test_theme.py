"""Build-time checks for the palette generator and template renderer.

Run with the repository root as the only argument. It builds the Nix-owned
dark and light bundles, renders every registered template against each one,
and fails on an unknown token, a leftover placeholder or a missing tone.
"""

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(sys.argv[1]).resolve()
scripts = root / "config" / "theme" / "scripts"
sys.path.insert(0, str(scripts))

import theme as pipeline  # noqa: E402

templates = sorted(root.glob("config/**/*.template.*"))
tones = ("dark", "light")
themes = root / "config" / "theme" / "themes"

errors = []


def fail(message):
    errors.append(message)


if not templates:
    fail("no templates found")

for tone in tones:
    path = themes / f"minimal-{tone}.toml"
    if not path.is_file():
        fail(f"missing palette: config/theme/themes/{path.name}")

for path in templates:
    if not path.is_file():
        fail(f"missing template: {path}")

expected_terminal = {
    "dark": {
        "background": "#0d0d0d",
        "foreground": "#ffffff",
        "cursor": "#ffffff",
        "selection_background": "#ffffff",
        "selection_foreground": "#000000",
        "ansi": [
            "#404040",
            "#a4a4a4",
            "#b6b6b6",
            "#cecece",
            "#8d8d8d",
            "#9b9b9b",
            "#b0b0b0",
            "#ececec",
            "#5c5c5c",
            "#a4a4a4",
            "#b6b6b6",
            "#cecece",
            "#8d8d8d",
            "#9b9b9b",
            "#b0b0b0",
            "#ffffff",
        ],
    },
    "light": {
        "background": "#ffffff",
        "foreground": "#000000",
        "cursor": "#000000",
        "selection_background": "#1a1a1a",
        "selection_foreground": "#ffffff",
        "ansi": [
            "#c0c0c0",
            "#2a2a2a",
            "#3a3a3a",
            "#4a4a4a",
            "#1a1a1a",
            "#2e2e2e",
            "#3e3e3e",
            "#000000",
            "#c0c0c0",
            "#2a2a2a",
            "#3a3a3a",
            "#4a4a4a",
            "#1a1a1a",
            "#2e2e2e",
            "#3e3e3e",
            "#000000",
        ],
    },
}

with tempfile.TemporaryDirectory() as tmp:
    out = Path(tmp)
    subprocess.run(
        [
            sys.executable,
            str(scripts / "palette.py"),
            "--themes",
            str(themes),
            "--out",
            str(out),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )

    bundles = sorted(out.glob("*.json"))
    expected_names = sorted(f"{tone}.json" for tone in tones)
    if [path.name for path in bundles] != expected_names:
        fail(f"generated {[p.name for p in bundles]}, expected {expected_names}")

    for tone in tones:
        bundle_path = out / f"{tone}.json"
        if not bundle_path.is_file():
            continue
        bundle = json.loads(bundle_path.read_text())
        for role in ("background", "surface", "primary", "cream", "tone"):
            if role not in bundle:
                fail(f"{bundle_path.name}: missing {role}")
        if bundle.get("tone") != tone:
            fail(f"{bundle_path.name}: wrong tone {bundle.get('tone')!r}")
        terminal = bundle.get("terminal") or {}
        ansi = terminal.get("ansi") or []
        if len(ansi) != 16:
            fail(f"{bundle_path.name}: terminal needs 16 ANSI colours")
        for key, value in expected_terminal[tone].items():
            if terminal.get(key) != value:
                fail(
                    f"{bundle_path.name}: terminal.{key} is {terminal.get(key)!r}, "
                    f"expected {value!r}"
                )
        foot = out / "foot" / f"{tone}.ini"
        if not foot.is_file():
            fail(f"{foot.name}: missing generated foot palette")
        elif len(re.findall(r"^(?:regular|bright)\d=", foot.read_text(), re.M)) != 16:
            fail(f"{foot.name}: expected 16 generated ANSI slots")
        for template in templates:
            if not template.is_file():
                continue
            try:
                text = pipeline.render(template.read_text(), bundle)
            except Exception as exc:  # noqa: BLE001 - report every template
                fail(f"{template.name} with {bundle_path.name}: {exc}")
                continue
            if "{{" in text:
                fail(f"{template.name} with {bundle_path.name}: leftover token")

    # Two targets writing the same file (or into the live checkout) would make
    # the renderer's result depend on Nix attribute ordering.
    probe_template = templates[0] if templates else root / "config/theme/qtct.template.conf"
    original_manifest = pipeline.MANIFEST
    try:
        duplicate = out / "duplicate-manifest.json"
        duplicate.write_text(
            json.dumps(
                [
                    {
                        "name": "one",
                        "input_path": str(probe_template),
                        "output_path": str(out / "same"),
                    },
                    {
                        "name": "two",
                        "input_path": str(probe_template),
                        "output_path": str(out / "same"),
                    },
                ]
            )
        )
        pipeline.MANIFEST = duplicate
        try:
            pipeline.manifest_entries()
        except pipeline.ThemeError:
            pass
        else:
            fail("duplicate output paths did not raise")

        inside = out / "inside-manifest.json"
        inside.write_text(
            json.dumps(
                [
                    {
                        "name": "inside",
                        "input_path": str(probe_template),
                        "output_path": str(root / "config" / "generated"),
                    }
                ]
            )
        )
        pipeline.MANIFEST = inside
        try:
            pipeline.manifest_entries()
        except pipeline.ThemeError:
            pass
        else:
            fail("output inside the checkout did not raise")
    finally:
        pipeline.MANIFEST = original_manifest

    original_flags = pipeline.FLAGS
    try:
        pipeline.FLAGS = out / "flags.json"
        if pipeline.read_flags() != {"bg": "dark", "appTheme": False}:
            fail("read_flags did not fall back to the default bg/appTheme flags")
    finally:
        pipeline.FLAGS = original_flags

    # Unknown roles must fail loudly rather than reach a config file.
    if bundles:
        try:
            pipeline.render("{{colors.not_a_role.hex}}", json.loads(bundles[0].read_text()))
        except pipeline.ThemeError:
            pass
        else:
            fail("unknown role did not raise")

    # apply_appearance must overwrite stale user GSettings for cursor, icons
    # and fonts, not just rely on the dconf system defaults.
    info = out / "info.json"
    info.write_text(
        json.dumps(
            {
                "theme": {
                    "icons": "Papirus-Dark",
                    "cursor": {"name": "WhiteSur-cursors", "size": 32},
                    "fonts": {"sans": "Fira Sans", "mono": "Monaspace Krypton"},
                }
            }
        )
    )
    seen = []
    original_info = pipeline.INFO
    original_which = pipeline.shutil.which
    original_run = pipeline.subprocess.run

    def fake_which(name):
        return "/usr/bin/gsettings" if name == "gsettings" else None

    def fake_run(cmd, *args, **kwargs):
        seen.append(tuple(cmd))
        return subprocess.CompletedProcess(cmd, 0)

    try:
        pipeline.INFO = info
        pipeline.shutil.which = fake_which
        pipeline.subprocess.run = fake_run
        pipeline.apply_appearance()
    finally:
        pipeline.INFO = original_info
        pipeline.shutil.which = original_which
        pipeline.subprocess.run = original_run

    expected_gsettings = {
        ("gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", "WhiteSur-cursors"),
        ("gsettings", "set", "org.gnome.desktop.interface", "cursor-size", "32"),
        ("gsettings", "set", "org.gnome.desktop.interface", "icon-theme", "Papirus-Dark"),
        ("gsettings", "set", "org.gnome.desktop.interface", "font-name", "Fira Sans 11"),
        ("gsettings", "set", "org.gnome.desktop.interface", "document-font-name", "Fira Sans 12"),
        (
            "gsettings",
            "set",
            "org.gnome.desktop.interface",
            "monospace-font-name",
            "Monaspace Krypton 11",
        ),
        (
            "gsettings",
            "set",
            "org.gnome.desktop.wm.preferences",
            "titlebar-font",
            "Fira Sans Bold 11",
        ),
    }
    missing = sorted(expected_gsettings - set(seen))
    if missing:
        fail(f"apply_appearance missed gsettings calls: {missing}")

    # Only the TUI handles SIGUSR2; the service and one-shot subcommands must
    # not be signalled, or they would take the default action and die.
    for args, expected in (
        (["/usr/bin/opencode2"], True),
        (["/usr/bin/opencode2", "--standalone"], True),
        (["/usr/bin/.opencode2-wrapped"], True),
        (["/usr/bin/opencode2", "serve", "--service"], False),
        (["/usr/bin/opencode2", "run", "hello"], False),
        (["/usr/bin/zsh"], False),
        ([], False),
    ):
        if pipeline.is_opencode_tui(args) != expected:
            fail(f"opencode TUI detection wrong for {args!r}")

if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)

print(f"theme: {len(tones)} bundles, {len(templates)} templates ok")
