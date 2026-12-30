# modules/apps/browsers/helium.nix --- Helium browser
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
  cfg = config.modules.apps.browsers.helium;
in {
  options.modules.apps.browsers.helium = with types; {
    enable = mkBoolOpt false;
    package = mkOpt' types.package self.inputs.helium-browser.packages.default "Helium package to install.";
  };

  config = mkIf cfg.enable {
    user.packages = [cfg.package];
  };
}
