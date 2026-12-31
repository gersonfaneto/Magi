# Theme sources

`config/theme/themes/minimal-{dark,light}.toml` are the canonical palette.
`minimal` is a monochrome theme derived from the Ghostty minimal colorscheme:
black/white backgrounds with a grayscale 16-color terminal palette. The
Neovim port lives in `config/nvim/colors/minimal.vim` and
`config/nvim/lua/minimal/theme/`.

The schema is Omarchy's `colors.toml` shape: `mode`, `accent`, `background`,
`foreground`, the named ANSI roles (`red`, `green`, `yellow`, `blue`,
`magenta`, `cyan`), their `bright_*` variants, `muted` (bright black),
`selection`/`selection_foreground`, `bright_foreground` and the optional
`ansi0`, `ansi7`, `cursor` and `urls`. `accent` becomes the shell's primary
colour; the rest feed the terminal.

## Pipeline

`config/theme/scripts/palette.py` runs at Nix build time and derives the
shell's Material-ish roles for each tone. `config/theme/scripts/theme.py`
copies the active bundle (`dark.json` or `light.json`) to `current.json` and
renders every registered template at runtime: foot, highlight, tmux, fzf and
zsh. The GNOME session runs it at login (`magi theme apply`), and
`magi theme bg light|dark` toggles the tone by hand.

GNOME Control Center's style toggle changes
`org.gnome.desktop.interface color-scheme` (`prefer-dark` for dark;
`default` or `prefer-light` for light). `theme.py` mirrors the active tone to
that key on every apply, so `setbg` and `magi theme bg` move Control Center
too. In the other direction, the `magi-theme-watch` user service runs
`config/theme/scripts/gnome_watch.py`, which observes `color-scheme` and calls
`theme.py`'s sync path to switch the whole palette. A shared lock keeps the
watcher from reacting to `theme.py`'s own writes or to `apptheme.py`'s GTK4
reload flip. `magi theme apps on|off` only controls the generated GTK palette;
the light/dark scheme remains tied to the Magi tone.

## Generated outputs

`packages/theme-palettes.nix` runs the builder and writes:

- `dark.json` and `light.json` under the package root, linked into
  `$XDG_STATE_HOME/magi/theme/palettes/`
- `foot/dark.ini` and `foot/light.ini`, linked into
  `$XDG_CONFIG_HOME/foot/themes/` for `foot.ini`'s fallback include

The active application configs are rendered at runtime by `theme.py` from the
same bundles. Do not add app-specific palette files as sources; they are
outputs.
