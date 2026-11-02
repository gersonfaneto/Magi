# Theme sources

`config/theme/themes/ink-{dark,light}.toml` is the canonical palette format.
`ink` is Magi's own e-ink-inspired theme: warm paper and ink neutrals drive the
shell, while low-saturation hues are reserved for terminal slots so syntax,
diffs, diagnostics and git stay readable without breaking the monochrome look.

- `ink-dark` -- warm near-black paper with an aged-paper foreground.
- `ink-light` -- warm off-white paper with a near-black ink foreground.

The schema is Omarchy's `colors.toml` shape (kept because the pipeline was
built around it): `mode`, `accent`, `background`, `foreground`, the named ANSI
roles (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`), their `bright_*`
variants, `muted` (bright black), `selection`/`selection_foreground`,
`bright_foreground` and the optional `ansi0`, `ansi7`, `cursor` and `urls`.
`accent` becomes the shell's primary colour; the rest feed the terminal.

## Pipeline

`config/hypr/scripts/quickshell-palette.py` runs at Nix build time and derives
the shell's Material-ish roles from each palette. `config/hypr/scripts/theme.py`
copies the active bundle to `current.json` and renders every registered
template at runtime: Quickshell, Hyprland, Qt, foot, highlight, nvim, tmux, fzf
and zsh.

## Generated outputs

`packages/theme-palettes.nix` runs the builder and writes:

- `<name>-<tone>.json` under the package root, linked into
  `$XDG_STATE_HOME/quickshell/palettes/`
- `foot/<name>-<tone>.ini`, linked into `$XDG_CONFIG_HOME/foot/themes/` for
  `foot.ini`'s fallback include

The active application configs are rendered at runtime by `theme.py` from the
same bundles. Do not add app-specific palette files as sources; they are
outputs.

`assets/wallpapers/generate.py` renders the two dot-matrix wallpapers from the
same palettes. The theme check runs it with `--check`, so changing a palette
means regenerating the wallpapers too.
