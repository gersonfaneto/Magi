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
  stringHas = group: key: needle:
    any (db: hasInfix needle ((db.${group} or {}).${key} or "")) settings;
  arrayContains = group: key: needle:
    any (
      db: let
        value = (db.${group} or {}).${key} or null;
      in
        value != null && hasInfix needle (toString value)
    )
    settings;
  arrayEmpty = group: key:
    any (
      db: let
        value = (db.${group} or {}).${key} or null;
      in
        value != null && toString value == "@as []"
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

  testVicinaeDeeplinkShortcuts = {
    expr = {
      emojiBinding = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/vicinae-emoji" "binding" "<Super>period";
      emojiCommand = stringHas "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/vicinae-emoji" "command" "vicinae://launch/core/search-emojis";
      clipboardBinding = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/vicinae-clipboard" "binding" "<Super>c";
      clipboardCommand = stringHas "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/vicinae-clipboard" "command" "vicinae://launch/clipboard/history";
      powerBinding = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/vicinae-power" "binding" "<Super>escape";
      powerCommand = stringHas "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/vicinae-power" "command" "vicinae://launch/power";
      listed = arrayContains "org/gnome/settings-daemon/plugins/media-keys" "custom-keybindings" "vicinae-power";
      noRestoreShortcuts = arrayEmpty "org/gnome/mutter/wayland/keybindings" "restore-shortcuts";
    };
    expected = {
      emojiBinding = true;
      emojiCommand = true;
      clipboardBinding = true;
      clipboardCommand = true;
      powerBinding = true;
      powerCommand = true;
      listed = true;
      noRestoreShortcuts = true;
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
