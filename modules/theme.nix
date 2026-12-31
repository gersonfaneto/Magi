## modules/theme.nix
#
# Fonts, cursor and icon names, and the palette-template manifest. The
# renderer (config/theme/scripts/theme.py) reads the manifest and writes every
# registered template when the palette changes; consumers register theirs
# through modules.theme.files.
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
  cfg = config.modules.theme;
  gsettingsSchemaDir = pkgs.glib.getSchemaPath pkgs.gsettings-desktop-schemas;
in {
  options.modules.theme = with types; {
    fonts = {
      mono = mkOpt' str "JetBrainsMono Nerd Font" "Font for terminals and editors";
      sans = mkOpt' str "Fira Sans" "Font for everything else";
      terminal = {
        name = mkOpt' (nullOr str) null "Font for terminals. Defaults to `mono`.";
        size = mkOpt' int 13 "Terminal font size, in points";
      };
      packages =
        mkOpt' (listOf package)
        (with pkgs; [
          # For GUIs
          fira
          ubuntu-classic

          # For editors/terminals
          dejavu_fonts
          fira-code
          fira-code-symbols
          symbola
          nerd-fonts.jetbrains-mono

          # For design software
          montserrat
          open-sans
        ]) "Complete font set. Setting it REPLACES the defaults. Must include `mono` and `sans`.";
      extraPackages =
        mkOpt' (listOf package) []
        "Fonts installed on top of `packages`. Use this to add to the defaults.";
    };

    cursor = {
      name = mkOpt' str "WhiteSur-cursors" "Cursor theme, by name";
      package =
        mkOpt' package pkgs.whitesur-cursors
        "The package shipping `name`. Must be a package, or a home link for the icons.";
      size = mkOpt' int 32 "Cursor size, in pixels";
    };

    icons = {
      name = mkOpt' str "Papirus-Dark" "Icon theme, by name";
      packages =
        mkOpt' (listOf package)
        (with pkgs; [
          papirus-icon-theme
        ]) "Packages searched for `name`";
    };

    files =
      mkOpt'
      (attrsOf (submodule {
        options = {
          input_path = mkOpt' str "" "The template to render";
          output_path = mkOpt' str "" "Where to write the rendered template";
          pre_hook = mkOpt' lines "" "Shell run before the template is written";
          post_hook = mkOpt' lines "" "Shell run after the template is written";
        };
      }))
      {} "Files the theme renderer writes when the palette changes";
  };

  config = mkMerge [
    {
      magi.info.theme = {
        icons = cfg.icons.name;
        fonts = {
          inherit (cfg.fonts) mono sans;
          terminal = {
            name =
              if cfg.fonts.terminal.name == null
              then cfg.fonts.mono
              else cfg.fonts.terminal.name;
            size = cfg.fonts.terminal.size;
          };
        };
        cursor = {inherit (cfg.cursor) name size;};
      };

      fonts = {
        fontDir.enable = true;
        enableGhostscriptFonts = true;
        packages = cfg.fonts.packages ++ cfg.fonts.extraPackages;
      };

      # glib is what supplies gsettings/gdbus, which apptheme.py uses to
      # retheme GTK apps and post its backup notice. dconf alone doesn't put
      # them on PATH.
      environment.systemPackages = [pkgs.glib pkgs.python3 cfg.cursor.package] ++ cfg.icons.packages;
    }

    ## So GTK apps respect the session theme
    {
      # GTK apps read these out of gsettings, so the defaults have to live in
      # dconf to be found. theme.py re-applies them at login because stale
      # values in the user database otherwise win forever.
      programs.dconf = {
        enable = true;
        profiles.user.databases = [
          {
            settings = {
              "org/gnome/desktop/interface" = {
                icon-theme = cfg.icons.name;
                cursor-theme = cfg.cursor.name;
                cursor-size = gvariant.mkInt32 cfg.cursor.size;
                font-name = "${cfg.fonts.sans} 11";
                document-font-name = "${cfg.fonts.sans} 12";
                monospace-font-name = "${cfg.fonts.mono} 11";
              };
              "org/gnome/desktop/wm/preferences" = {
                titlebar-font = "${cfg.fonts.sans} Bold 11";
              };
            };
          }
        ];
      };

      environment.sessionVariables = {
        # nixpkgs ships schemas outside XDG_DATA_DIRS, so gsettings needs pointing.
        GSETTINGS_SCHEMA_DIR = gsettingsSchemaDir;
        XCURSOR_THEME = cfg.cursor.name;
        XCURSOR_SIZE = toString cfg.cursor.size;
      };
    }

    ## Render every registered template as the GNOME session comes up.
    (mkIf config.modules.desktop.enable {
      systemd.user.services.magi-theme-apply = {
        description = "Apply the Magi desktop theme";
        wantedBy = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        after = ["graphical-session.target"];
        environment = {
          XDG_BIN_HOME = config.home.binDir;
          XDG_CACHE_HOME = config.home.cacheDir;
          XDG_CONFIG_HOME = config.home.configDir;
          XDG_DATA_HOME = config.home.dataDir;
          XDG_STATE_HOME = config.home.stateDir;
          GSETTINGS_SCHEMA_DIR = gsettingsSchemaDir;
        };
        path = [
          pkgs.coreutils
          pkgs.glib
          pkgs.python3
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${config.magi.bin} theme apply";
        };
      };

      # Control Center's style toggle only changes color-scheme; watch it and
      # sync the same tone into the Magi palette. theme.py's lock keeps its
      # own updates and GTK4 reload flips from bouncing through this service.
      systemd.user.services.magi-theme-watch = {
        description = "Sync GNOME style changes with the Magi theme";
        wantedBy = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        after = ["graphical-session.target" "magi-theme-apply.service"];
        environment = {
          XDG_BIN_HOME = config.home.binDir;
          XDG_CACHE_HOME = config.home.cacheDir;
          XDG_CONFIG_HOME = config.home.configDir;
          XDG_DATA_HOME = config.home.dataDir;
          XDG_STATE_HOME = config.home.stateDir;
          GSETTINGS_SCHEMA_DIR = gsettingsSchemaDir;
        };
        path = [
          pkgs.glib
          pkgs.python3
        ];
        serviceConfig = {
          # Go through magi so the watcher inherits the login PATH: syncing
          # runs the same hooks, foot reload and nvim push as `magi theme bg`.
          ExecStart = "${config.magi.bin} exec ${pkgs.python3}/bin/python3 ${config.magi.configDir}/theme/scripts/gnome_watch.py";
          Restart = "always";
          RestartSec = 2;
        };
      };
    })

    ## The manifest theme.py reads. It is a state link so the renderer can
    ## watch for a rebuild without writing into the checkout.
    (mkIf (cfg.files != {}) {
      home.stateLink."magi/theme/templates.json" = "${pkgs.writeText "magi-templates.json" (
        builtins.toJSON (mapAttrsToList (name: f: {
            inherit name;
            inherit (f) input_path output_path pre_hook post_hook;
          })
          cfg.files)
      )}";
    })
  ];
}
