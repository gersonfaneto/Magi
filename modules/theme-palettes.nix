# modules/theme-palettes.nix
#
# The Nix-owned palettes. theme.py reads the bundle it copies to
# $XDG_STATE_HOME/magi/theme/palettes/current.json, and every rendered template
# follows it. The Nix side builds the dark and light bundles from the canonical
# config/theme/themes/minimal-*.toml palette.
{
  self,
  lib,
  config,
  ...
}:
with lib;
with self.lib;
let
  # Fixture snapshots (tests) may not carry the theme corpus; nothing to assert
  # or link there.
  hasTheme = builtins.pathExists "${self.configDir}/theme/themes/minimal-dark.toml";
  tones = ["dark" "light"];
  palette = tone: "${self.configDir}/theme/themes/minimal-${tone}.toml";
  palettes = self.packages.theme-palettes;
in {
  config = {
    assertions = [
      {
        assertion =
          !hasTheme
          || all (tone: builtins.pathExists (palette tone)) tones;
        message = "config/theme/themes is missing a minimal dark/light palette";
      }
    ];

    home.stateLink =
      if hasTheme
      then
        listToAttrs (
          map (tone: nameValuePair "magi/theme/palettes/${tone}.json" "${palettes}/${tone}.json") tones
        )
      else {};
  };
}
