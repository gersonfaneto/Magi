# Theme wallpapers

`ink/dark.png` and `ink/light.png` are the ink theme's dot-matrix wallpapers,
rendered from `config/theme/themes/ink-{dark,light}.toml` by `generate.py` in
this directory. Run it after changing either palette; `--check` verifies the
committed PNGs are up to date without writing anything.

The motif is a Bayer-dithered enso, kept very faint: a thin ring with a brush
gap, a hint of wash inside, a sparse accent arc outside and light grain over
the whole canvas.

`modules/magi.nix` links this tree to `$XDG_DATA_HOME/magi/wallpapers` so the
wallpapers stay live with the checkout and can be picked from GNOME settings.
