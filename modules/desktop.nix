# modules/desktop.nix -- the GNOME desktop
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib;
let
  cfg = config.modules.desktop;

  keybindingPath = name: "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/${name}/";
  keybindingSettings =
    concatMapAttrs (name: binding: {
      "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/${name}" = {
        inherit (binding) name command binding;
      };
    })
    cfg.keybindings;

  stringArray = values:
    if values == []
    then gvariant.mkEmptyArray gvariant.type.string
    else gvariant.mkArray values;

  xkb = config.services.xserver.xkb;
  inputSource =
    if xkb.variant == ""
    then xkb.layout
    else "${xkb.layout}+${xkb.variant}";
  xkbOptions = filter (option: option != "") (splitString " " xkb.options);

  workspaceBindings = listToAttrs (
    concatMap (
      n: let
        index = toString n;
      in [
        (nameValuePair "switch-to-workspace-${index}" (gvariant.mkArray ["<Super>${index}"]))
        (nameValuePair "move-to-workspace-${index}" (gvariant.mkArray ["<Shift><Super>${index}"]))
      ]
    ) (range 1 4)
  );

  applicationBindings = listToAttrs (
    map (
      n: let
        index = toString n;
      in
        nameValuePair "switch-to-application-${index}" (stringArray [])
    ) (range 1 4)
  );
in {
  options.modules.desktop = {
    enable = mkBoolOpt false;
    extensions =
      mkOpt'
      (types.attrsOf types.package)
      {}
      "GNOME shell extensions to install and enable, keyed by UUID";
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

      modules.desktop.extensions."caffeine@patapon.info" = pkgs.gnomeExtensions.caffeine;

      # sound effects and notifications used by magi scripts and hooks
      magi.info.audio.player = "${pkgs.sox}/bin/play";
      environment.systemPackages = with pkgs;
        [
          libnotify
          noto-fonts-color-emoji
          sox
          wl-clipboard
          transmission_4
          transmission_4-gtk
        ]
        ++ attrValues cfg.extensions;

      programs.dconf.enable = true;
    }

    {
      programs.dconf.profiles.user.databases = [
        {
          settings =
            (with lib.gvariant; {
              "org/gnome/mutter" = {
                center-new-windows = true;
                dynamic-workspaces = false;
                edge-tiling = false;
                # Keep bare Super from opening GNOME Overview; Vicinae owns
                # Super+Space.
                overlay-key = "";
              };

              "org/gnome/desktop/interface" = {
                accent-color = "slate";
                color-scheme = "prefer-dark";
                enable-hot-corners = false;
                gtk-key-theme = "Emacs";
              };

              # Do not keep a second search surface behind the GNOME overview.
              "org/gnome/desktop/search-providers" = {
                disable-external = true;
              };
              "org/gnome/shell" = {
                enabled-extensions = stringArray (attrNames cfg.extensions);
                disabled-extensions = stringArray [];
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

              "org/gnome/shell/app-switcher" = {
                current-workspace-only = true;
              };

              # Super+1..4 switch static workspaces, so they must not launch
              # the corresponding favorite apps instead.
              "org/gnome/shell/keybindings" = applicationBindings;

              "org/gnome/shell/extensions/caffeine" = {
                show-indicator = "always";
                show-toggle = true;
                enable-mpris = true;
              };

              # Keyboard layout normally comes from system configuration, but
              # GNOME needs it as an input source to use it on Wayland.
              "org/gnome/desktop/input-sources" = {
                sources = mkArray [
                  (mkTuple ["xkb" inputSource])
                ];
                xkb-options = stringArray xkbOptions;
              };

              # Super+Space normally cycles input sources in GNOME, and
              # Alt+Escape cycles windows. Leave both to tmux/Vicinae. Static
              # workspaces use Super+1..4 and Shift+Super+1..4, and Super+Q
              # closes the focused window.
              "org/gnome/desktop/wm/keybindings" =
                {
                  close = mkArray ["<Super>q"];
                  cycle-windows = mkEmptyArray type.string;
                  cycle-windows-backward = mkEmptyArray type.string;
                  switch-input-source = mkEmptyArray type.string;
                  switch-input-source-backward = mkEmptyArray type.string;
                }
                // workspaceBindings;

              # IBus also claims Super+space and Super+period by default;
              # leave those shortcuts to Vicinae.
              "desktop/ibus/general/hotkey" = {
                triggers = mkEmptyArray type.string;
              };
              "desktop/ibus/panel/emoji" = {
                hotkey = mkEmptyArray type.string;
              };

              "org/gnome/settings-daemon/plugins/media-keys" = {
                custom-keybindings = stringArray (map keybindingPath (attrNames cfg.keybindings));
              };
            })
            // keybindingSettings;
        }
      ];
    }
  ]);
}
