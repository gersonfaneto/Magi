# test/nixos/modules/browsers.nix --- tests for browser selection
{
  evalConfig,
  lib,
  ...
}:
with lib;
let
  on = evalConfig [
    {
      modules.desktop.enable = true;
      modules.apps.browsers.helium.enable = true;
      modules.apps.browsers.default = "helium";
    }
  ];
  settings = map (db: db.settings or {}) on.programs.dconf.profiles.user.databases;

  has = group: key: value:
    any (db: (db.${group}.${key} or null) == value) settings;
in {
  testHeliumIsInstallableAsABrowser = {
    expr = any (p: hasInfix "helium" (p.name or "")) on.user.packages;
    expected = true;
  };

  testHeliumBecomesTheDefaultBrowser = {
    expr = {
      browser = on.environment.sessionVariables.BROWSER;
      html = on.xdg.mime.defaultApplications."text/html" or null;
      https = on.xdg.mime.defaultApplications."x-scheme-handler/https" or null;
    };
    expected = {
      browser = "helium";
      html = "helium.desktop";
      https = "helium.desktop";
    };
  };

  testDefaultBrowserBindsSuperW = {
    expr = {
      binding = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/browser" "binding" "<Super>w";
      command = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/browser" "command" "helium";
      name = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/browser" "name" "Browser";
    };
    expected = {
      binding = true;
      command = true;
      name = true;
    };
  };
}
