# test/nixos/modules/desktop.nix --- tests for modules/desktop.nix
{
  evalConfig,
  presets,
  lib,
  ...
}:
with lib; let
  on = evalConfig [{modules.desktop.enable = true;}];
  settings = map (db: db.settings or {}) on.programs.dconf.profiles.user.databases;

  has = group: key: value:
    any (db: (db.${group}.${key} or null) == value) settings;
  hasKey = group: key:
    any (db: (db.${group} or {}).${key} or null != null) settings;
in {
  testGnomeIsTheOnlyDesktopSession = {
    expr = {
      gnome = on.services.desktopManager.gnome.enable;
      gdm = on.services.displayManager.gdm.enable;
      ly = on.services.displayManager.ly.enable;
    };
    expected = {
      gnome = true;
      gdm = true;
      ly = false;
    };
  };

  testDesktopPublishesGnomeToMagi = {
    expr = {
      seated = on.magi.desktop;
      headless = presets.bare.magi.desktop;
    };
    expected = {
      seated = "gnome";
      headless = null;
    };
  };

  testGnomeReplacesTheDefaultLauncherKeys = {
    expr = {
      overlay = has "org/gnome/mutter" "overlay-key" "";
      centred = has "org/gnome/mutter" "center-new-windows" true;
      external = has "org/gnome/desktop/search-providers" "disable-external" true;
      providers = hasKey "org/gnome/shell" "disabled-open-search-providers";
    };
    expected = {
      overlay = true;
      centred = true;
      external = true;
      providers = true;
    };
  };

  testGnomeInputSourcesUseTheThinkpadLayout = {
    expr = hasKey "org/gnome/desktop/input-sources" "sources";
    expected = true;
  };

  testIbusDoesNotGrabSuperSpace = {
    expr =
      any (
        db: let
          triggers = (db."org/freedesktop/ibus/general/hotkey" or {}).triggers or null;
        in
          triggers != null && toString triggers == "@as []"
      )
      settings;
    expected = true;
  };
}
