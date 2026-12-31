#!/usr/bin/env python3
"""Apply and render the minimal desktop palette.

One palette bundle drives every consumer: the manifest here renders foot,
highlight, tmux, fzf and the zsh shell from current.json. The minimal theme has
dark and light bundles Nix builds from config/theme/themes. Neovim ships its
own minimal colorscheme and only needs its state file and live background
update.

    theme.py apply
    theme.py bg light|dark
    theme.py render
    theme.py apps on|off

GNOME Control Center's style toggle writes org.gnome.desktop.interface
color-scheme. apply and bg mirror the active tone into that key, and the
magi-theme-watch service calls sync_from_gnome() to turn Control Center
changes back into a palette toggle.
"""
import argparse
import fcntl
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from contextlib import contextmanager
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local" / "state")
SCRIPT_DIR = Path(__file__).resolve().parent
CONFIG_ROOT = Path(os.environ.get("MAGI_CONFIG_DIR") or SCRIPT_DIR.parents[1])

PALETTES = STATE / "magi" / "theme" / "palettes"
CURRENT = PALETTES / "current.json"
FLAGS = STATE / "magi" / "theme" / "flags.json"
MANIFEST = STATE / "magi" / "theme" / "templates.json"
APPLIED = STATE / "magi" / "theme" / "palette-applied"
LOCK = STATE / "magi" / "theme" / "theme.lock"

APPTHEME = SCRIPT_DIR / "apptheme.py"
IFACE = "org.gnome.desktop.interface"
SCHEMES = {"dark": "prefer-dark", "light": "default"}
SCHEME_TONES = {"prefer-dark": "dark", "default": "light", "prefer-light": "light"}
FOOT_THEME = CONFIG / "foot" / "theme.ini"
NVIM_STATE = STATE / "minimal" / "minimal.json"
INFO = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local" / "share") / "magi" / "info.json"

DEFAULT_FLAGS = {
    "bg": "dark",
    "appTheme": False,
}

COLOR_TOKEN = re.compile(
    r"\{\{\s*(colors|terminal)\.([a-z0-9_]+)(?:\.(?:default|dark|light))?"
    r"\.(hex_stripped|hex|rgb|ansi38|ansi48)\s*\}\}"
)
BUNDLE_TOKEN = re.compile(r"\{\{\s*bundle\.([a-z0-9_]+)\s*\}\}")


class ThemeError(RuntimeError):
    pass


def read_json(path, default):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return default


def write_json(path, data, atomic=True):
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(data, indent=2) + "\n"
    if not atomic:
        # Consumers watch these by inode; replacing the file would drop the
        # watch, so write through the existing one.
        path.write_text(text)
        return
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(text)
    tmp.replace(path)


@contextmanager
def theme_lock():
    LOCK.parent.mkdir(parents=True, exist_ok=True)
    with LOCK.open("a") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        yield


def scheme_for(tone):
    if tone not in SCHEMES:
        raise ThemeError(f"unknown background: {tone} (use light or dark)")
    return SCHEMES[tone]


def tone_for_scheme(scheme):
    return SCHEME_TONES.get(scheme)


def gsettings_get(schema, key):
    if shutil.which("gsettings") is None:
        return ""
    result = subprocess.run(
        ["gsettings", "get", schema, key],
        capture_output=True,
        text=True,
        check=False,
    )
    return result.stdout.strip().strip("'")


def gsettings_set(schema, key, value):
    if shutil.which("gsettings") is None:
        return
    subprocess.run(
        ["gsettings", "set", schema, key, value],
        capture_output=True,
        check=False,
    )


def set_color_scheme(tone, force=False):
    if shutil.which("gsettings") is None:
        return
    scheme = scheme_for(tone)
    current = gsettings_get(IFACE, "color-scheme")
    if current == scheme:
        if not force:
            return
        # GTK4 only re-reads its user CSS when the colour scheme changes.
        other = SCHEMES["light"] if tone == "dark" else SCHEMES["dark"]
        gsettings_set(IFACE, "color-scheme", other)
        time.sleep(0.25)
    gsettings_set(IFACE, "color-scheme", scheme)


def read_flags():
    flags = read_json(FLAGS, {})
    if not isinstance(flags, dict):
        flags = {}
    for key, value in DEFAULT_FLAGS.items():
        flags.setdefault(key, value)
    return flags


def write_flags(update):
    flags = read_flags()
    flags.update(update)
    write_json(FLAGS, flags, atomic=False)
    return flags


def ensure_bundle(flags):
    tone = flags["bg"]
    if tone not in ("light", "dark"):
        raise ThemeError(f"unknown background: {tone} (use light or dark)")
    path = PALETTES / f"{tone}.json"
    if not path.is_file():
        raise ThemeError(f"missing Nix palette: {path}")
    return path


def load_bundle(path):
    bundle = read_json(path, None)
    if not isinstance(bundle, dict):
        raise ThemeError(f"cannot read palette bundle: {path}")
    return bundle


def write_current(bundle):
    write_json(CURRENT, bundle, atomic=False)


def token_value(bundle, namespace, key):
    if namespace == "colors":
        value = bundle.get(key)
    else:
        terminal = bundle.get("terminal") or {}
        match = re.fullmatch(r"ansi(\d+)", key)
        if match:
            index = int(match.group(1))
            ansi = terminal.get("ansi") or []
            value = ansi[index] if index < len(ansi) else None
        else:
            value = terminal.get(key)
    if not isinstance(value, str):
        raise ThemeError(f"unknown {namespace} token: {key}")
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", value):
        raise ThemeError(f"invalid colour for {namespace}.{key}: {value}")
    return value


def format_colour(value, fmt):
    if fmt == "hex":
        return value
    if fmt == "hex_stripped":
        return value[1:]
    r, g, b = (int(value[i : i + 2], 16) for i in (1, 3, 5))
    if fmt == "rgb":
        return f"rgb({r}, {g}, {b})"
    if fmt == "ansi48":
        return f"48;2;{r};{g};{b}"
    return f"38;2;{r};{g};{b}"


def render(text, bundle):
    def colour(match):
        namespace, key, fmt = match.groups()
        return format_colour(token_value(bundle, namespace, key), fmt)

    def meta(match):
        key = match.group(1)
        value = bundle.get(key)
        if value is None:
            raise ThemeError(f"unknown bundle token: {key}")
        return str(value)

    text = COLOR_TOKEN.sub(colour, text)
    text = BUNDLE_TOKEN.sub(meta, text)
    if "{{" in text:
        line = next((n for n in text.splitlines() if "{{" in n), "")
        raise ThemeError(f"unresolved template token: {line.strip()}")
    return text


def validate_manifest(entries):
    if not isinstance(entries, list):
        raise ThemeError(f"{MANIFEST}: expected a list")
    seen = {}
    for entry in entries:
        name = entry.get("name") or "?"
        target = entry.get("output_path")
        if not target:
            raise ThemeError(f"manifest entry {name} has no output_path")
        path = Path(target)
        if not path.is_absolute():
            raise ThemeError(f"manifest entry {name} has a relative output_path: {path}")
        if path == CONFIG_ROOT or CONFIG_ROOT in path.parents:
            raise ThemeError(f"manifest entry {name} writes into the checkout: {path}")
        if path in seen:
            raise ThemeError(
                f"manifest entries {seen[path]} and {name} both write {path}"
            )
        seen[path] = name
    return entries


def manifest_entries():
    return validate_manifest(read_json(MANIFEST, []))


def run_hook(command):
    if not command:
        return
    # A hook's output is not the renderer's.
    subprocess.run(command, shell=True, check=False, stdout=subprocess.DEVNULL)


def rewrite(path, text):
    try:
        if path.read_text() == text:
            return False
    except OSError:
        pass
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(text)
    tmp.replace(path)
    return True


def render_manifest(bundle):
    changed = []
    for entry in manifest_entries():
        source = Path(entry.get("input_path", ""))
        target = Path(entry.get("output_path", ""))
        if not source.is_file():
            raise ThemeError(f"missing template: {source}")
        text = render(source.read_text(), bundle)
        if rewrite(target, text):
            changed.append(str(target))
        # Run the hook even when the text is byte-identical: it is what makes a
        # freshly started consumer pick up a palette rendered on a previous boot.
        run_hook(entry.get("post_hook"))
    return changed


def app_theme(bundle, enabled):
    marker = APPLIED
    previous = marker.read_text().strip() if marker.is_file() else ""
    if enabled:
        wanted = f"on {bundle.get('key', '')}"
        if previous == wanted:
            return False
        subprocess.run(
            [sys.executable, str(APPTHEME), "--apps", "on"], check=False
        )
    else:
        if not previous.startswith("on"):
            return False
        subprocess.run(
            [sys.executable, str(APPTHEME), "--apps", "off"], check=False
        )
        wanted = "off"
    marker.parent.mkdir(parents=True, exist_ok=True)
    marker.write_text(wanted + "\n")
    return True


def nvim_expr(bg):
    return (
        'execute("let g:script_background=1 | '
        "if &bg !=# '%s' | set bg=%s | endif | "
        "silent! colorscheme minimal | "
        'unlet g:script_background")' % (bg, bg)
    )


def push_nvim(bundle):
    bg = "light" if bundle.get("tone") == "light" else "dark"
    state = read_json(NVIM_STATE, {})
    if not isinstance(state, dict):
        state = {}
    state["name"] = "minimal"
    state["variant"] = bg
    state.setdefault("colorize", False)
    write_json(NVIM_STATE, state)

    if shutil.which("nvim") is None or shutil.which("nvim-socks") is None:
        return
    try:
        sockets = subprocess.run(
            ["timeout", "1", "nvim-socks"],
            capture_output=True,
            text=True,
            timeout=2,
        ).stdout.split()
    except (OSError, subprocess.SubprocessError):
        return
    for sock in sockets:
        try:
            subprocess.run(
                [
                    "timeout",
                    "2",
                    "nvim",
                    "--clean",
                    "--headless",
                    "--server",
                    sock,
                    "--remote-expr",
                    nvim_expr(bg),
                ],
                timeout=3,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except (OSError, subprocess.SubprocessError):
            continue


def reload_foot():
    if not FOOT_THEME.is_file():
        return
    if shutil.which("magi") is not None:
        subprocess.run(
            ["magi", "@foot", "reload-colors", str(FOOT_THEME)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=10,
            check=False,
        )
        return
    foot_ini = CONFIG / "foot" / "foot.ini"
    if os.access(foot_ini, os.W_OK):
        foot_ini.touch()


def user_pids():
    """PIDs owned by this user; /proc/<pid> is a directory per live process."""
    uid = os.getuid()
    for entry in Path("/proc").iterdir():
        if not entry.name.isdigit():
            continue
        try:
            if entry.stat().st_uid != uid:
                continue
        except OSError:
            continue
        yield int(entry.name)


def process_args(pid):
    """The NUL-separated argv of PID, or None when it is gone."""
    try:
        raw = (Path("/proc") / str(pid) / "cmdline").read_bytes()
    except OSError:
        return None
    args = [part.decode(errors="replace") for part in raw.split(b"\0") if part]
    return args or None


def is_opencode_tui(args):
    """Whether ARGS belong to a TUI client rather than the service or a CLI run.

    Only the TUI registers the SIGUSR2 palette refresh; a subcommand like
    `serve --service` or `run` would take the default action and die.
    """
    if not args or Path(args[0]).name not in {
        "opencode2",
        ".opencode2-wrapped",
        ".opencode2-wrap",
    }:
        return False
    return all(arg.startswith("-") for arg in args[1:])


def refresh_shells():
    """Make open zsh prompts re-source the palette without waiting for Enter.

    SIGWINCH is ignored by non-interactive zsh, so broadcasting it to every
    shell of ours is safe; an interactive one has TRAPWINCH in .zshrc.
    """
    for pid in user_pids():
        try:
            comm = (Path("/proc") / str(pid) / "comm").read_text().strip()
        except OSError:
            continue
        if comm != "zsh":
            continue
        try:
            os.kill(pid, signal.SIGWINCH)
        except OSError:
            continue


def refresh_opencode():
    """Ask running OpenCode TUIs to re-query the terminal palette."""
    for pid in user_pids():
        if not is_opencode_tui(process_args(pid)):
            continue
        try:
            os.kill(pid, signal.SIGUSR2)
        except OSError:
            continue


def apply_appearance():
    """Point GNOME and GTK apps at the configured theme, cursor and fonts.

    The NixOS dconf profile only supplies defaults, so a value already in the
    user database (from some old theme) would win forever. Writing it here on
    every apply keeps these settings in step with the system config.
    """
    try:
        theme = json.loads(INFO.read_text()).get("theme") or {}
    except (OSError, ValueError):
        return
    cursor = theme.get("cursor") or {}
    fonts = theme.get("fonts") or {}
    sans = fonts.get("sans")
    mono = fonts.get("mono")
    values = [
        ("org.gnome.desktop.interface", "cursor-theme", cursor.get("name")),
        ("org.gnome.desktop.interface", "cursor-size", cursor.get("size")),
        ("org.gnome.desktop.interface", "icon-theme", theme.get("icons")),
        ("org.gnome.desktop.interface", "font-name", f"{sans} 11" if sans else None),
        ("org.gnome.desktop.interface", "document-font-name", f"{sans} 12" if sans else None),
        ("org.gnome.desktop.interface", "monospace-font-name", f"{mono} 11" if mono else None),
        (
            "org.gnome.desktop.wm.preferences",
            "titlebar-font",
            f"{sans} Bold 11" if sans else None,
        ),
    ]
    if shutil.which("gsettings"):
        for schema, key, value in values:
            if value is None or value == "":
                continue
            subprocess.run(
                ["gsettings", "set", schema, key, str(value)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )


def _apply(update=None):
    if update:
        write_flags(update)
    flags = read_flags()
    path = ensure_bundle(flags)
    bundle = load_bundle(path)
    write_current(bundle)
    changed = render_manifest(bundle)
    app_theme(bundle, bool(flags.get("appTheme")))
    apply_appearance()
    set_color_scheme(flags["bg"])
    push_nvim(bundle)
    reload_foot()
    refresh_shells()
    refresh_opencode()
    return changed, bundle, flags


def apply(update=None):
    with theme_lock():
        return _apply(update)


def sync_from_gnome():
    if shutil.which("gsettings") is None:
        return False
    with theme_lock():
        tone = tone_for_scheme(gsettings_get(IFACE, "color-scheme"))
        if tone is None or read_flags().get("bg") == tone:
            return False
        _apply({"bg": tone})
        return True


def cmd_apply(_args):
    changed, bundle, _ = apply()
    for path in changed:
        print(f"rendered {path}")
    print(f"applied {bundle.get('key')}")
    return 0


def cmd_render(_args):
    flags = read_flags()
    if CURRENT.is_file():
        bundle = load_bundle(CURRENT)
    else:
        bundle = load_bundle(ensure_bundle(flags))
    write_current(bundle)
    for path in render_manifest(bundle):
        print(f"rendered {path}")
    return 0


def cmd_bg(args):
    tone = args.tone or "dark"
    if tone not in ("light", "dark"):
        raise ThemeError(f"unknown background: {tone} (use light or dark)")
    changed, bundle, _ = apply({"bg": tone})
    for path in changed:
        print(f"rendered {path}")
    print(f"applied {bundle.get('key')}")
    return 0


def cmd_apps(args):
    enabled = args.mode == "on"
    with theme_lock():
        flags = read_flags()
        write_flags({"appTheme": enabled})
        bundle = (
            load_bundle(CURRENT)
            if CURRENT.is_file()
            else load_bundle(ensure_bundle(flags))
        )
        changed = app_theme(bundle, enabled)
        tone = bundle.get("tone") or flags["bg"]
        set_color_scheme(tone, force=not enabled and changed)
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(prog="theme.py")
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("apply")
    p.set_defaults(func=cmd_apply)

    p = sub.add_parser("render")
    p.set_defaults(func=cmd_render)

    p = sub.add_parser("bg")
    p.add_argument("tone", nargs="?")
    p.set_defaults(func=cmd_bg)

    p = sub.add_parser("apps")
    p.add_argument("mode", choices=("on", "off"))
    p.set_defaults(func=cmd_apps)

    args = parser.parse_args(argv)
    try:
        return args.func(args)
    except ThemeError as exc:
        print(f"theme: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
