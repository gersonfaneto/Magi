# test/nixos/modules/wm.nix --- tests for modules/wm/default.nix
#
# modules.wm.desktop is the only switch a WM has. Get the plumbing wrong and a
# host boots to a tty, or runs a WM that magi.desktop (and so `magi wm`) doesn't
# know about.
{
  evalConfig,
  presets,
  lib,
  ...
}:
with lib; let
  inherit (presets) bare;

  # Read off the option's own enum, so a WM joins these tests the moment it
  # joins the option -- there's no list here to forget.
  desktops =
    presets.nixos.options.modules.wm.desktop.type.nestedTypes.elemType.functor.payload.values;

  desktop = d: evalConfig [{modules.wm.desktop = d;}];

  # Assumes a desktop's nixpkgs module exposes an enable flag; i3 lives under
  # services.xserver.windowManager instead of programs.
  wmEnabled = c: w:
    if w == "i3"
    then c.services.xserver.windowManager.i3.enable
    else c.programs.${w}.enable or false;

  running = c: {
    inherit (c.magi) desktop;
    wms = filter (wmEnabled c) desktops;
  };

  # Asserted by count against the bare case, never by message.
  failing = c: length (filter (a: !a.assertion) c.assertions);
in {
  testDesktopPicksExactlyOneWM = {
    expr = map running ([bare] ++ map desktop desktops);
    expected =
      [
        {
          desktop = null;
          wms = [];
        }
      ]
      ++ map
      (d: {
        desktop = d;
        wms = [d];
      })
      desktops;
  };

  # A splash with nothing to hand off to is a host config mistake, not a
  # feature.
  testWMModulesNeedADesktop = let
    plymouth = extra: evalConfig ([{modules.wm.plymouth.enable = true;}] ++ extra);
  in {
    expr = {
      orphaned = failing (plymouth []) > failing bare;
      seated = failing (plymouth [{modules.wm.desktop = head desktops;}]) == failing bare;
    };
    expected = {
      orphaned = true;
      seated = true;
    };
  };
}
