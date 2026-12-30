# modules/apps/term/kitty.nix --- kitty terminal
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib;
let
  cfg = config.modules.apps.term.kitty;
in {
  options.modules.apps.term.kitty = {
    enable = mkBoolOpt false;
  };

  config = mkIf cfg.enable {
    user.packages = [pkgs.kitty];
    # config/kitty/glyph-colors.conf picks Space Mono over kitty's default.
    fonts.packages = [pkgs.nerd-fonts.space-mono];
    home.configLink."kitty" = "${config.magi.configDir}/kitty";
  };
}
