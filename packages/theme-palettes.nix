# packages/theme-palettes.nix -- build the palette bundles and foot fallbacks
#
# config/theme/themes/minimal-{dark,light}.toml are the canonical sources. The
# builder derives the shell roles from each palette and writes both the JSON
# bundles and the static foot files used for the pre-login fallback.
{
  runCommand,
  python3,
  ...
}: let
  themes = ../config/theme;
  builder = ../config/theme/scripts/palette.py;
in
  runCommand "theme-palettes" {
    nativeBuildInputs = [python3];
    PYTHONPATH = "${../config/theme/scripts}";
  } ''
    python3 ${builder} \
      --themes ${themes}/themes \
      --out $out
  ''
