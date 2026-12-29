# modules/games/prism.nix --- Prism Launcher and its Ore UI themes
#
# Prism looks for themes, icon themes and instance icons under
# $XDG_DATA_HOME/PrismLauncher. The Ore UI pack's themes reference the bundled
# Monocraft font by family name, so the package also supplies it to fontconfig.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.games.prism;

  themes = [
    "Ore UI - Dark Amethyst"
    "Ore UI - Dark Diamond"
    "Ore UI - Dark Emerald"
    "Ore UI - Light Amethyst"
    "Ore UI - Light Diamond"
    "Ore UI - Light Emerald"
  ];

  instanceIcons = [
    "Blast_Furnace_OreUI.png"
    "Crafting_Table_OreUI.png"
    "Deepslate_OreUI.png"
    "Diamond_OreUI.png"
    "Dirt_OreUI.png"
    "Furnace_OreUI.png"
    "Glass_OreUI.png"
    "Gold_OreUI.png"
    "Grass_OreUI.png"
    "Hay_OreUI.png"
    "Jukebox_OreUI.png"
    "Obsidian_OreUI.png"
    "Shroomlight_OreUI.png"
    "Smithing_Table_OreUI.png"
    "Smoker_OreUI.png"
    "Stone_OreUI.png"
    "TNT_OreUI.png"
  ];

  oreUi = pkgs.stdenvNoCC.mkDerivation {
    pname = "ore-ui-theme-pack";
    version = "0-unstable-2026-12-19";

    src = pkgs.fetchFromGitHub {
      owner = "ninsent";
      repo = "Ore-UI-theme-pack";
      rev = "f38ccd8a03bc11111ce0f3dd1068e41d8bcd94d5";
      hash = "sha256-bIZUCKLDZW334s93OwvwewGiSrmPFADEoalhuDXlf1M=";
    };

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/share/PrismLauncher/themes"
      for theme in ${concatMapStringsSep " " (theme: "'${theme}'") themes}; do
        cp -r "$theme" "$out/share/PrismLauncher/themes/"
      done

      mkdir -p "$out/share/PrismLauncher/iconthemes"
      cp -r "Ore UI - Icon Pack" "$out/share/PrismLauncher/iconthemes/Ore UI"

      install -d "$out/share/PrismLauncher/icons"
      install -m644 "Ore UI - Instance Icons"/*.png "$out/share/PrismLauncher/icons/"

      install -d "$out/share/fonts/truetype/monocraft"
      install -m644 "Ore UI - Font (Monocraft)/Monocraft.ttf" "$out/share/fonts/truetype/monocraft/"
      install -m644 "Ore UI - Font (Monocraft)"/weights/*.ttf "$out/share/fonts/truetype/monocraft/"

      install -Dm644 LICENSE "$out/share/doc/ore-ui-theme-pack/LICENSE"
      install -Dm644 "Ore UI - Font (Monocraft)/LICENSE" "$out/share/doc/ore-ui-theme-pack/LICENSE-Monocraft"

      runHook postInstall
    '';

    meta = {
      description = "Ore UI themes, icons and Monocraft font for Prism Launcher";
      homepage = "https://github.com/ninsent/Ore-UI-theme-pack";
      license = with licenses; [mit ofl];
      platforms = platforms.all;
    };
  };
in {
  options.modules.games.prism = with types; {
    enable = mkBoolOpt false;
  };

  config = mkIf cfg.enable {
    user.packages = [pkgs.prismlauncher];
    fonts.packages = [oreUi];

    # Link each theme and icon, not the whole directories: Prism's data dir
    # stays writable for user-installed themes and icons.
    home.dataLink = listToAttrs (
      map (name: nameValuePair "PrismLauncher/themes/${name}" "${oreUi}/share/PrismLauncher/themes/${name}") themes
      ++ [
        (nameValuePair "PrismLauncher/iconthemes/Ore UI" "${oreUi}/share/PrismLauncher/iconthemes/Ore UI")
      ]
      ++ map (name: nameValuePair "PrismLauncher/icons/${name}" "${oreUi}/share/PrismLauncher/icons/${name}") instanceIcons
    );
  };
}
