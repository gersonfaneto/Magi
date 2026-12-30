{
  self,
  lib,
  config,
  ...
}:
with lib;
with self.lib;
let
  cfg = config.modules.apps.browsers;
  desktopFile =
    {
      firefox = "firefox.desktop";
      chromium = "chromium.desktop";
      helium = "helium.desktop";
    }.${
      cfg.default
    } or null;
in {
  options.modules.apps.browsers = {
    default = mkOpt (with types; nullOr str) null;
  };

  config = mkIf (cfg.default != null) (mkMerge [
    {environment.sessionVariables.BROWSER = cfg.default;}
    (mkIf (desktopFile != null) {
      xdg.mime.defaultApplications = {
        "text/html" = desktopFile;
        "x-scheme-handler/http" = desktopFile;
        "x-scheme-handler/https" = desktopFile;
      };
    })
    (mkIf config.modules.desktop.enable {
      modules.desktop.keybindings.browser = {
        name = "Browser";
        command = cfg.default;
        binding = "<Super>w";
      };
    })
  ]);
}
