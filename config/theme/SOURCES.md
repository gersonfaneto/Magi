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

## Generated outputs

`packages/theme-palettes.nix` runs the builder and writes:

- `dark.json` and `light.json` under the package root, linked into
  `$XDG_STATE_HOME/magi/theme/palettes/`
- `foot/dark.ini` and `foot/light.ini`, linked into
  `$XDG_CONFIG_HOME/foot/themes/` for `foot.ini`'s fallback include

The active application configs are rendered at runtime by `theme.py` from the
same bundles. Do not add app-specific palette files as sources; they are
outputs.
