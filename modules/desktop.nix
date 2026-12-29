# modules/desktop.nix -- the GNOME desktop
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.desktop;

  keybindingPath = name: "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/${name}/";
  keybindingSettings =
    concatMapAttrs (name: binding: {
      "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/${name}" = {
        inherit (binding) name command binding;
      };
    })
    cfg.keybindings;
in {
  options.modules.desktop = {
    enable = mkBoolOpt false;
    keybindings =
      mkOpt'
      (types.attrsOf (types.submodule {
        options = {
          name = mkOpt' types.str "" "Name shown in GNOME keyboard settings";
          command = mkOpt' types.str "" "Command run by the shortcut";
          binding = mkOpt' types.str "" "GNOME accelerator, e.g. <Super>Return";
        };
      }))
      {}
      "Custom GNOME keyboard shortcuts, keyed by dconf id";
  };

  config = mkIf cfg.enable (mkMerge [
    {
      services.displayManager.gdm.enable = true;
      services.desktopManager.gnome.enable = true;

      magi.desktop = "gnome";

      # sound effects and notifications used by magi scripts and hooks
      magi.info.audio.player = "${pkgs.sox}/bin/play";
      environment.systemPackages = with pkgs; [
        libnotify
        noto-fonts-color-emoji
        sox
        wl-clipboard
        gnomeExtensions.caffeine
      ];

      programs.dconf.enable = true;
    }

    {
      programs.dconf.profiles.user.databases = [
        {
          settings =
            (with lib.gvariant; {
              "org/gnome/mutter" = {
                center-new-windows = true;
                # Keep bare Super from opening GNOME Overview; Vicinae owns
                # Super+Space.
                overlay-key = "";
              };

              # Do not keep a second search surface behind the GNOME overview.
              "org/gnome/desktop/search-providers" = {
                disable-external = true;
              };
              "org/gnome/shell" = {
                disabled-open-search-providers = mkArray [
                  "org.gnome.Settings.desktop"
                  "org.gnome.Nautilus.desktop"
                  "org.gnome.Calculator.desktop"
                  "org.gnome.Characters.desktop"
                  "org.gnome.Software.desktop"
                  "org.gnome.Contacts.desktop"
                  "org.gnome.Maps.desktop"
                  "org.gnome.Weather.desktop"
                ];
              };

              # Keyboard layout normally comes from system configuration, but
              # GNOME needs it as an input source to use it on Wayland.
              "org/gnome/desktop/input-sources" = {
                sources = mkArray [
                  (mkTuple ["xkb" "br+thinkpad"])
                ];
              };

              # IBus also claims Super+space by default; leave it to Vicinae.
              "org/freedesktop/ibus/general/hotkey" = {
                triggers = mkEmptyArray type.string;
              };

              "org/gnome/settings-daemon/plugins/media-keys" = {
                custom-keybindings = let
                  paths = map keybindingPath (attrNames cfg.keybindings);
                in
                  if paths == []
                  then mkEmptyArray type.string
                  else mkArray paths;
              };
            })
            // keybindingSettings;
        }
      ];
    }
  ]);
}
