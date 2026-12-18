# test/nixos/modules/wm/i3.nix --- tests for modules/wm/i3/default.nix
#
# The module is the NixOS half of the GLYPH rice: the X11 session, the packages
# the vendored scripts shell out to, and the dotfiles links. The i3 config is
# vendored, so the last test reads it off the snapshot to keep the Arch-isms
# from creeping back in.
{
  evalConfig,
  lib,
  dir,
  ...
}:
with lib; let
  on = evalConfig [{modules.wm.desktop = "i3";}];

  has = name:
    any
    (p: elem name [(p.pname or "") (p.name or "")])
    on.environment.systemPackages;

  read = p: readFile "${dir}/${p}";
in {
  ## The session.

  testI3IsTheSession = {
    expr = {
      xserver = on.services.xserver.enable;
      i3 = on.services.xserver.windowManager.i3.enable;
      ly = on.services.displayManager.ly.enable;
      session = on.services.displayManager.defaultSession;
      greetd = on.services.greetd.enable;
      power = on.services.power-profiles-daemon.enable;
    };
    expected = {
      xserver = true;
      i3 = true;
      ly = true;
      session = "i3";
      greetd = false;
      power = true;
    };
  };

  # i3lock asks PAM to unlock; without a service it locks and never opens.
  testLockHasPam = {
    expr = on.security.pam.services ? i3lock;
    expected = true;
  };

  ## Packages the vendored scripts call.

  testPackagesCoverTheRice = {
    expr = {
      picom = has "picom";
      rofi = has "rofi";
      conky = has "conky";
      stalonetray = has "stalonetray";
      lock = has "i3lock-color";
      clipboard = has "clipmenu";
      python = has "glyph-python";
    };
    expected = {
      picom = true;
      rofi = true;
      conky = true;
      stalonetray = true;
      lock = true;
      clipboard = true;
      python = true;
    };
  };

  ## Dotfiles: whole trees live, single files where a runtime writer exists.

  testDotfilesAreLinked = {
    expr = {
      i3 = on.home.configLink."i3" == "${on.magi.configDir}/i3";
      glyph = on.home.configLink."glyph" == "${on.magi.configDir}/glyph";
      conky = on.home.configLink."conky" == "${on.magi.configDir}/conky";
      gtk = on.home.configLink ? "gtk-3.0/settings.ini";
      xprofile = on.home.link ? ".xprofile";
      fonts = on.home.dataLink ? "fonts/glyph";
      cursor = on.home.dataLink ? "icons/glyph-dot";
    };
    expected = {
      i3 = true;
      glyph = true;
      conky = true;
      gtk = true;
      xprofile = true;
      fonts = true;
      cursor = true;
    };
  };

  # The polkit agent lives in libexec; the i3 config calls this shim by name.
  testPolkitShim = {
    expr = on.home.file ? ".local/bin/polkit-gnome-authentication-agent-1";
    expected = true;
  };

  # GLYPH's own names ride the theme module, which the session exports.
  testThemeFollowsGlyph = {
    expr = {
      cursor = on.environment.sessionVariables.XCURSOR_THEME;
      size = on.environment.sessionVariables.XCURSOR_SIZE;
      mono = on.modules.wm.theme.fonts.mono;
      sans = on.modules.wm.theme.fonts.sans;
    };
    expected = {
      cursor = "glyph-dot";
      size = "24";
      mono = "Space Mono";
      sans = "Space Grotesk";
    };
  };

  ## The vendored config.

  testVendoredConfigIsAdapted = let
    c = read "config/i3/config";
  in {
    expr = {
      panels = hasInfix "glyph-python ~/.config/glyph/panels.py" c;
      polkit = hasInfix "exec $HOME/.local/bin/polkit-gnome-authentication-agent-1" c;
      clipmenud = hasInfix "pgrep -x clipmenud" c;
      arch = hasInfix "/usr/" c;
    };
    expected = {
      panels = true;
      polkit = true;
      clipmenud = true;
      arch = false;
    };
  };
}
