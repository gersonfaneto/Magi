# modules/apps/vicinae.nix -- Vicinae launcher on GNOME
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.apps.vicinae;
  package = self.inputs.vicinae.packages.default;
  settingsFormat = pkgs.formats.json {};

  configured = pkgs.symlinkJoin {
    name = "${package.name}-configured";
    paths = [package];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/vicinae \
        --set VICINAE_OVERRIDES "${settingsFormat.generate "vicinae-settings.json" cfg.settings}"
    '';
  };
in {
  options.modules.apps.vicinae = with types; {
    enable = mkBoolOpt false;
    settings = mkOpt' settingsFormat.type {
      close_on_focus_loss = true;
      pop_to_root_on_close = true;
      search_files_in_root = true;
    } "Declarative Vicinae settings.";
  };

  config = mkIf cfg.enable (mkMerge [
    {
      environment.systemPackages = [
        configured
        self.packages.vicinae-gnome-extension
      ];

      # Vicinae's bundled input server needs a capability for clipboard and
      # snippet pasting. The package already points at this wrapper path.
      security.wrappers.vicinae-input-server = {
        source = "${package}/libexec/vicinae/vicinae-input-server";
        capabilities = "cap_dac_override+ep";
        owner = "root";
        group = "root";
      };

      systemd.user.services.vicinae = {
        description = "Vicinae launcher server";
        documentation = ["https://docs.vicinae.com"];
        wantedBy = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        after = ["graphical-session.target"];
        # Inherit the user manager's login-session PATH. The default unit path
        # only exposes coreutils/systemd, so QProcess cannot find desktop apps.
        enableDefaultPath = false;
        serviceConfig = {
          Type = "simple";
          ExecStart = "${configured}/bin/vicinae server --replace";
          Restart = "always";
          RestartSec = 5;
          KillMode = "process";
        };
      };

      modules.desktop.keybindings.vicinae = {
        name = "Vicinae";
        command = "${configured}/bin/vicinae toggle";
        binding = "<Super>space";
      };

      # The companion extension provides window and clipboard APIs and makes
      # the launcher float above GNOME Shell like a layer-shell app.
      programs.dconf.profiles.user.databases = [
        {
          settings = with lib.gvariant; {
            "org/gnome/shell".enabled-extensions = mkArray [
              "vicinae@dagimg-dot"
              "caffeine@patapon.info"
            ];

            "org/gnome/shell/extensions/caffeine" = {
              show-indicator = "always";
              show-toggle = true;
              enable-mpris = true;
            };

            # Super+Space normally cycles input sources in GNOME.
            "org/gnome/desktop/wm/keybindings" = {
              switch-input-source = mkEmptyArray type.string;
              switch-input-source-backward = mkEmptyArray type.string;
            };
          };
        }
      ];
    }
  ]);
}
