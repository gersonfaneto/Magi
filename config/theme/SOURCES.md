# Theme sources

`config/theme/themes/*-{dark,light}.toml` is the canonical palette format.
`glyph` follows the desktop's black/white/red look; `ink` is Magi's own
e-ink-inspired theme: warm paper and ink neutrals drive the shell, while
low-saturation hues are reserved for terminal slots so syntax, diffs,
diagnostics and git stay readable without breaking the monochrome look.

- `glyph-dark` -- pure black with GLYPH's white foreground and `#D71921` accent.
- `ink-dark` -- warm near-black paper with an aged-paper foreground.
- `ink-light` -- warm off-white paper with a near-black ink foreground.

The schema is Omarchy's `colors.toml` shape (kept because the pipeline was
built around it): `mode`, `accent`, `background`, `foreground`, the named ANSI
roles (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`), their `bright_*`
variants, `muted` (bright black), `selection`/`selection_foreground`,
`bright_foreground` and the optional `ansi0`, `ansi7`, `cursor` and `urls`.
`accent` becomes the shell's primary colour; the rest feed the terminal.

## Pipeline

`config/theme/scripts/palette.py` runs at Nix build time and derives the
shell's Material-ish roles from each palette. `config/theme/scripts/theme.py`
copies the active bundle to `current.json` and renders every registered
template at runtime: foot, highlight, nvim, tmux, fzf and zsh. The i3 session
runs it at login (`magi theme apply`), and `magi theme` changes the active
scheme by hand.

## Generated outputs

`packages/theme-palettes.nix` runs the builder and writes:

- `<name>-<tone>.json` under the package root, linked into
  `$XDG_STATE_HOME/magi/theme/palettes/`
- `foot/<name>-<tone>.ini`, linked into `$XDG_CONFIG_HOME/foot/themes/` for
  `foot.ini`'s fallback include

The active application configs are rendered at runtime by `theme.py` from the
same bundles. Do not add app-specific palette files as sources; they are
outputs.
