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

    # GNOME's style toggle and the Magi tone share one mapping.
    if pipeline.scheme_for("dark") != "prefer-dark":
        fail("dark tone did not map to prefer-dark")
    if pipeline.scheme_for("light") != "default":
        fail("light tone did not map to default")
    for scheme, tone in (
        ("prefer-dark", "dark"),
        ("default", "light"),
        ("prefer-light", "light"),
    ):
        if pipeline.tone_for_scheme(scheme) != tone:
            fail(f"scheme {scheme!r} did not map to {tone!r}")
    if pipeline.tone_for_scheme("bogus") is not None:
        fail("unknown GNOME scheme did not map to None")
    try:
        pipeline.scheme_for("bogus")
    except pipeline.ThemeError:
        pass
    else:
        fail("unknown tone did not raise")

    # Control Center changes apply the palette only when they disagree with
    # flags, and sync is a no-op for theme.py's own scheme writes.
    original_lock = pipeline.LOCK
    original_which = pipeline.shutil.which
    original_get = pipeline.gsettings_get
    original_read_flags = pipeline.read_flags
    original_apply = pipeline._apply

    applied = []
    state = {"flags": {"bg": "dark"}, "scheme": "prefer-dark"}

    def fake_which(name):
        return "/usr/bin/gsettings" if name == "gsettings" else None

    def fake_get(schema, key):
        return state["scheme"]

    def fake_read_flags():
        return dict(state["flags"])

    def fake_apply(update=None):
        applied.append(update)
        if update:
            state["flags"].update(update)
        return [], {"key": "minimal-dark"}, dict(state["flags"])

    try:
        pipeline.LOCK = out / "theme.lock"
        pipeline.shutil.which = fake_which
        pipeline.gsettings_get = fake_get
        pipeline.read_flags = fake_read_flags
        pipeline._apply = fake_apply

        if pipeline.sync_from_gnome():
            fail("matching GNOME scheme still re-applied the palette")
        if applied:
            fail("matching GNOME scheme called _apply")

        state["scheme"] = "default"
        if not pipeline.sync_from_gnome():
            fail("light GNOME scheme did not sync")
        if applied != [{"bg": "light"}]:
            fail(f"light GNOME scheme applied {applied!r}")

        applied.clear()
        state["scheme"] = "prefer-light"
        state["flags"] = {"bg": "dark"}
        if not pipeline.sync_from_gnome():
            fail("prefer-light GNOME scheme did not sync")
        if applied != [{"bg": "light"}]:
            fail(f"prefer-light GNOME scheme applied {applied!r}")

        applied.clear()
        state["scheme"] = "bogus"
        if pipeline.sync_from_gnome() or applied:
            fail("unknown GNOME scheme should be ignored")
    finally:
        pipeline.LOCK = original_lock
        pipeline.shutil.which = original_which
        pipeline.gsettings_get = original_get
        pipeline.read_flags = original_read_flags
        pipeline._apply = original_apply

    # theme.py writes the canonical GNOME scheme and keeps the reload flip.
    original_which = pipeline.shutil.which
    original_get = pipeline.gsettings_get
    original_set = pipeline.gsettings_set
    original_sleep = pipeline.time.sleep
    writes = []
    current = {"value": "prefer-dark"}

    def scheme_which(name):
        return "/usr/bin/gsettings" if name == "gsettings" else None

    def scheme_get(schema, key):
        return current["value"]

    def scheme_set(schema, key, value):
        writes.append(value)
        current["value"] = value

    try:
        pipeline.shutil.which = scheme_which
        pipeline.gsettings_get = scheme_get
        pipeline.gsettings_set = scheme_set
        pipeline.time.sleep = lambda _seconds: None

        pipeline.set_color_scheme("light")
        if writes != ["default"]:
            fail(f"light color-scheme wrote {writes!r}")

        writes.clear()
        pipeline.set_color_scheme("light")
        if writes:
            fail("unchanged color-scheme was rewritten")

        pipeline.set_color_scheme("light", force=True)
        if writes != ["prefer-dark", "default"]:
            fail(f"forced light color-scheme wrote {writes!r}")
    finally:
        pipeline.shutil.which = original_which
        pipeline.gsettings_get = original_get
        pipeline.gsettings_set = original_set
        pipeline.time.sleep = original_sleep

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
