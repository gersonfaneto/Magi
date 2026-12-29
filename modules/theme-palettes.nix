# modules/theme-palettes.nix
#
# The Nix-owned palettes. theme.py reads the bundle it copies to
# $XDG_STATE_HOME/magi/theme/palettes/current.json, and every rendered template
# follows it. The Nix side builds one bundle per scheme/tone from the canonical
# config/theme/themes/*.toml corpus, so the scheme registry is the only list to
# edit.
{
  self,
  lib,
  config,
  ...
}:
with lib;
with self.lib; let
  # Fixture snapshots (tests) may not carry the theme corpus; nothing to assert
  # or link there.
  hasTheme = builtins.pathExists "${self.configDir}/theme/schemes.json";
  registry =
    if hasTheme
    then builtins.fromJSON (builtins.readFile "${self.configDir}/theme/schemes.json")
    else {schemes = {};};
  schemes = builtins.attrNames registry.schemes;

  tones = name:
    builtins.filter
    (tone: builtins.pathExists "${self.configDir}/theme/themes/${name}-${tone}.toml")
    ["dark" "light"];

  keys = concatMap (name: map (tone: "${name}-${tone}") (tones name)) schemes;

  palettes = self.packages.theme-palettes;
in {
  config = {
    assertions = [
      {
        assertion = all (name: tones name != []) schemes;
        message = "config/theme/schemes.json lists a scheme with no colors.toml";
      }
    ];

    home.stateLink = listToAttrs (
      map (key: nameValuePair "magi/theme/palettes/${key}.json" "${palettes}/${key}.json") keys
    );
  };
}
