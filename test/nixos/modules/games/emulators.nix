# test/nixos/modules/games/emulators.nix --- tests for modules/games/emulators.nix
#
# ES-DE launches whatever .so the XML names and RetroArch ships whatever `cores`
# built, and nothing between them checks that they agree: the first sign of a
# mismatch is a game that won't start. The suite pins the two to each other, and
# the expectation comes from pkgs.libretro, not a list here.
{
  evalConfig,
  lib,
  pkgs,
  ...
}:
with lib; let
  systems = {
    nes = {};
    psx = {};
    ps2 = {};
    gc = {};
    nds = {};
    dreamcast.path = "/nas/roms/dc";
    n3ds.path = "/nas/roms/3ds";
  };
  on = evalConfig [
    {
      modules.games.emulators = {
        enable = true;
        romsDir = "/nas/roms";
        inherit systems;
      };
    }
  ];
  esde = on.modules.games.emulators;
  xml = on.home.file."${esde.dataDir}/custom_systems/es_systems.xml".text;

  cores = map (s: s.core) (filter (s: s.command == null) (attrValues esde.systems));
  soOf = c: "${replaceStrings ["-"] ["_"] pkgs.libretro.${c}.core}_libretro.so";
in {
  testEveryCoreIsBuiltAndNamed = {
    expr = {
      notBuilt = subtractLists esde.retroarch.cores cores;
      notNamed = filter (c: !(hasInfix "%CORE_RETROARCH%/${soOf c} %ROM%" xml)) cores;
    };
    expected = {
      notBuilt = [];
      notNamed = [];
    };
  };

  # nixpkgs' eden predates the NCZ decompressor, so a compressed Switch dump
  # only opens on the nightly.
  testSwitchUsesEdenNightly = {
    expr = let
      c = evalConfig [
        {
          modules.games.emulators = {
            enable = true;
            romsDir = "/nas/roms";
            systems.switch = {};
          };
        }
      ];
    in
      any (p: (p.pname or "") == "eden-nightly") c.user.packages;
    expected = true;
  };

  # A typo in a command's %EMULATOR_X% is otherwise a launch-time error.
  # Asserted by count against the good case, never by message.
  testUnknownEmulatorFailsAnAssertion = {
    expr = let
      c = evalConfig [
        {
          modules.games.emulators = {
            enable = true;
            romsDir = "/nas/roms";
            systems.ps2.command = "%EMULATOR_PCSX3% %ROM%";
          };
        }
      ];
      failing = c: length (filter (a: !a.assertion) c.assertions);
    in
      failing c > failing on;
    expected = true;
  };
}
