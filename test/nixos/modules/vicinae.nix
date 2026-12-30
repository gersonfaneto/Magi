# test/nixos/modules/vicinae.nix --- tests for modules/apps/vicinae.nix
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
      modules.apps.vicinae.enable = true;
    }
  ];
  settings = map (db: db.settings or {}) on.programs.dconf.profiles.user.databases;

  has = group: key: value:
    any (db: (db.${group}.${key} or null) == value) settings;
  hasKey = group: key:
    any (db: (db.${group} or {}).${key} or null != null) settings;
  arrayHas = group: key: needle:
    any (
      db: let
        value = (db.${group} or {}).${key} or null;
      in
        value != null && hasInfix "'${needle}'" (toString value)
    )
    settings;
in {
  testVicinaeInstallsPackageAndGnomeExtension = {
    expr = {
      launcher = any (p: hasInfix "vicinae" (p.name or "")) on.environment.systemPackages;
      extension = any (p: (p.pname or "") == "vicinae-gnome-extension") on.environment.systemPackages;
    };
    expected = {
      launcher = true;
      extension = true;
    };
  };

  testVicinaeBindsSuperSpace = {
    expr = {
      enabled = arrayHas "org/gnome/shell" "enabled-extensions" "vicinae@dagimg-dot";
      shortcut = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/vicinae" "binding" "<Super>space";
      keys = hasKey "org/gnome/settings-daemon/plugins/media-keys" "custom-keybindings";
      inputSources = hasKey "org/gnome/desktop/wm/keybindings" "switch-input-source" && hasKey "org/gnome/desktop/wm/keybindings" "switch-input-source-backward";
    };
    expected = {
      enabled = true;
      shortcut = true;
      keys = true;
      inputSources = true;
    };
  };

  testVicinaeStartsWithTheGnomeSession = {
    expr = {
      service = on.systemd.user.services ? vicinae;
      target = on.systemd.user.services.vicinae.wantedBy or [];
      inheritPath = !(on.systemd.user.services.vicinae.enableDefaultPath or true);
      wrapper = on.security.wrappers ? vicinae-input-server;
    };
    expected = {
      service = true;
      target = ["graphical-session.target"];
      inheritPath = true;
      wrapper = true;
    };
  };
}
