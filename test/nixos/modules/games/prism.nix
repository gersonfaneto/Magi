# test/nixos/modules/games/prism.nix --- tests for modules/games/prism.nix
#
# Prism only sees themes and icons linked into its data dir and the font only
# if it is in the system font set, so all three are pinned here.
{
  evalConfig,
  lib,
  ...
}:
with lib;
let
  on = evalConfig [{modules.games.prism.enable = true;}];
  themes = [
    "Ore UI - Dark Amethyst"
    "Ore UI - Dark Diamond"
    "Ore UI - Dark Emerald"
    "Ore UI - Light Amethyst"
    "Ore UI - Light Diamond"
    "Ore UI - Light Emerald"
  ];
in {
  testPrismIsInstalled = {
    expr = any (p: (p.pname or "") == "prismlauncher") on.user.packages;
    expected = true;
  };

  testOreUiThemesAreLinked = let
    paths = map (n: "PrismLauncher/themes/${n}") themes;
  in {
    expr = {
      linked = filter (p: on.home.dataLink ? ${p}) paths;
      # Every link points at the package's matching theme directory.
      targets = map (p: hasSuffix "/share/PrismLauncher/themes/${baseNameOf p}" on.home.dataLink.${p}) paths;
    };
    expected = {
      linked = paths;
      targets = map (_: true) paths;
    };
  };

  testOreUiIconThemeIsLinked = {
    expr = {
      linked = on.home.dataLink ? "PrismLauncher/iconthemes/Ore UI";
      target = hasSuffix "/share/PrismLauncher/iconthemes/Ore UI" (
        on.home.dataLink."PrismLauncher/iconthemes/Ore UI" or ""
      );
    };
    expected = {
      linked = true;
      target = true;
    };
  };

  testOreUiInstanceIconsAreLinked = let
    icons = filter (n: hasPrefix "PrismLauncher/icons/" n) (attrNames on.home.dataLink);
  in {
    expr = {
      count = length icons;
      tnt = hasSuffix "/share/PrismLauncher/icons/TNT_OreUI.png" (
        on.home.dataLink."PrismLauncher/icons/TNT_OreUI.png" or ""
      );
    };
    expected = {
      count = 17;
      tnt = true;
    };
  };

  testMonocraftFontIsInstalled = {
    expr = any (p: (p.pname or "") == "ore-ui-theme-pack") on.fonts.packages;
    expected = true;
  };

  testNothingHappensWhenDisabled = let
    off = evalConfig [];
  in {
    expr = {
      prism = any (p: (p.pname or "") == "prismlauncher") off.user.packages;
      font = any (p: (p.pname or "") == "ore-ui-theme-pack") off.fonts.packages;
      links = filter (n: hasInfix "PrismLauncher" n) (attrNames off.home.dataLink);
    };
    expected = {
      prism = false;
      font = false;
      links = [];
    };
  };
}
