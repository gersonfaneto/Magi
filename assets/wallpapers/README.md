# Theme wallpapers

`ink/dark.png` and `ink/light.png` are the ink theme's dot-matrix wallpapers,
rendered from `config/theme/themes/ink-{dark,light}.toml` by `generate.py` in
this directory. The greeter cannot read the user's wallpaper, so it keeps its
own copy under `config/quickshell/greeter/assets/`, rendered by the same
script. Run it after changing either palette; the theme check runs it with
`--check` so stale images fail loudly.

The motif is a Bayer-dithered enso, kept very faint: a thin ring with a brush
gap, a hint of wash inside, a sparse accent arc outside and light grain over
the whole canvas.

`theme.py` applies the wallpaper matching the active tone when the theme
changes (a manually picked wallpaper is left alone), `modules/magi.nix` links
this tree to `$XDG_DATA_HOME/magi/wallpapers`, and the Quickshell wallpaper
strip lists the files from there.
