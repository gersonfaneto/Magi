# test/nixos/modules/term.nix --- tests for terminal defaults
{
  evalConfig,
  lib,
  ...
}:
with lib; let
  on = evalConfig [
    {
      modules.desktop.enable = true;
      modules.apps.term.default = "kitty";
    }
  ];
  settings = map (db: db.settings or {}) on.programs.dconf.profiles.user.databases;

  has = group: key: value:
    any (db: (db.${group}.${key} or null) == value) settings;
in {
  testTerminalDefaultPublishesEnv = {
    expr = on.environment.sessionVariables.TERMINAL;
    expected = "kitty";
  };

  testDefaultTerminalBindsSuperReturn = {
    expr = {
      binding = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/terminal" "binding" "<Super>Return";
      command = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/terminal" "command" "kitty";
      name = has "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/terminal" "name" "Terminal";
    };
    expected = {
      binding = true;
      command = true;
      name = true;
    };
  };
}
