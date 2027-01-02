# test/nixos/modules/desktop.nix --- tests for modules/desktop.nix
{
  evalConfig,
  presets,
  lib,
  ...
}:
with lib;
let
  on = evalConfig [
    {
      modules.desktop.enable = true;
      services.xserver.xkb = {
        layout = "br";
        variant = "thinkpad";
        options = "terminate:ctrl_alt_bksp";
      };
    }
  ];
  settings = map (db: db.settings or {}) on.programs.dconf.profiles.user.databases;

  has = group: key: value:
    any (db: (db.${group}.${key} or null) == value) settings;
  hasArray = group: key: value:
    any (
      db: let
        actual = (db.${group} or {}).${key} or null;
      in
        actual != null && toString actual == toString value
    )
    settings;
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
  arrayEmpty = group: key:
    any (
      db: let
        value = (db.${group} or {}).${key} or null;
      in
        value != null && toString value == "@as []"
    )
    settings;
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

  testGnomeInputSourcesFollowXkb = {
    expr = {
      sources = hasArray "org/gnome/desktop/input-sources" "sources" (
        gvariant.mkArray [(gvariant.mkTuple ["xkb" "br+thinkpad"])]
      );
      options = hasArray "org/gnome/desktop/input-sources" "xkb-options" (
        gvariant.mkArray ["terminate:ctrl_alt_bksp"]
      );
    };
    expected = {
      sources = true;
      options = true;
    };
  };

  testGtkEmacsKeyTheme = {
    expr = has "org/gnome/desktop/interface" "gtk-key-theme" "Emacs";
    expected = true;
  };

  testGnomeInterfaceDefaults = {
    expr = {
      accent = has "org/gnome/desktop/interface" "accent-color" "slate";
      scheme = has "org/gnome/desktop/interface" "color-scheme" "prefer-dark";
      hotCorners = has "org/gnome/desktop/interface" "enable-hot-corners" false;
    };
    expected = {
      accent = true;
      scheme = true;
      hotCorners = true;
    };
  };

  testGnomeStaticWorkspacesAndKeybindings = {
    expr = {
      close = hasArray "org/gnome/desktop/wm/keybindings" "close" (gvariant.mkArray ["<Super>q"]);
      switch1 = hasArray "org/gnome/desktop/wm/keybindings" "switch-to-workspace-1" (
        gvariant.mkArray ["<Super>1"]
      );
      switch4 = hasArray "org/gnome/desktop/wm/keybindings" "switch-to-workspace-4" (
        gvariant.mkArray ["<Super>4"]
      );
      move4 = hasArray "org/gnome/desktop/wm/keybindings" "move-to-workspace-4" (
        gvariant.mkArray ["<Shift><Super>4"]
      );
      dynamic = has "org/gnome/mutter" "dynamic-workspaces" false;
      tiling = has "org/gnome/mutter" "edge-tiling" false;
      appSwitcher = has "org/gnome/shell/app-switcher" "current-workspace-only" true;
      appShortcut1 = arrayEmpty "org/gnome/shell/keybindings" "switch-to-application-1";
      appShortcut4 = arrayEmpty "org/gnome/shell/keybindings" "switch-to-application-4";
    };
    expected = {
      close = true;
      switch1 = true;
      switch4 = true;
      move4 = true;
      dynamic = true;
      tiling = true;
      appSwitcher = true;
      appShortcut1 = true;
      appShortcut4 = true;
    };
  };

  testIbusDoesNotGrabVicinaeShortcuts = {
    expr = {
      triggers = arrayEmpty "desktop/ibus/general/hotkey" "triggers";
      emoji = arrayEmpty "desktop/ibus/panel/emoji" "hotkey";
    };
    expected = {
      triggers = true;
      emoji = true;
    };
  };

  testGnomeDoesNotGrabAltEscape = {
    expr = {
      forward = arrayEmpty "org/gnome/desktop/wm/keybindings" "cycle-windows";
      backward = arrayEmpty "org/gnome/desktop/wm/keybindings" "cycle-windows-backward";
    };
    expected = {
      forward = true;
      backward = true;
    };
  };

  testCaffeineExtensionIsInstalledAndEnabled = {
    expr = {
      installed = any (p: hasInfix "caffeine" (p.name or "")) on.environment.systemPackages;
      enabled = arrayHas "org/gnome/shell" "enabled-extensions" "caffeine@patapon.info";
      noDisabled = arrayEmpty "org/gnome/shell" "disabled-extensions";
      indicator = has "org/gnome/shell/extensions/caffeine" "show-indicator" "always";
      toggle = has "org/gnome/shell/extensions/caffeine" "show-toggle" true;
      mpris = has "org/gnome/shell/extensions/caffeine" "enable-mpris" true;
    };
    expected = {
      installed = true;
      enabled = true;
      noDisabled = true;
      indicator = true;
      toggle = true;
      mpris = true;
    };
  };
}
