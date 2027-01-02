# modules/apps/vicinae.nix -- Vicinae launcher on GNOME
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
      environment.systemPackages = [configured];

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

      modules.desktop.keybindings.vicinae-emoji = {
        name = "Vicinae [Emoji]";
        command = "${configured}/bin/vicinae deeplink vicinae://launch/core/search-emojis";
        binding = "<Super>period";
      };

      modules.desktop.keybindings.vicinae-clipboard = {
        name = "Vicinae [Clipboard]";
        command = "${configured}/bin/vicinae deeplink vicinae://launch/clipboard/history";
        binding = "<Super>c";
      };

      modules.desktop.keybindings.vicinae-power = {
        name = "Vicinae [Power]";
        command = "${configured}/bin/vicinae deeplink vicinae://launch/power";
        binding = "<Super>escape";
      };

      # Mutter reserves Super+Escape for restoring shortcuts after an
      # application grabs the keyboard. Release it to the power menu.
      programs.dconf.profiles.user.databases = [
        {
          settings = {
            "org/gnome/mutter/wayland/keybindings" = {
              restore-shortcuts = gvariant.mkEmptyArray gvariant.type.string;
            };
          };
        }
      ];

      # The companion extension provides window and clipboard APIs and makes
      # the launcher float above GNOME Shell like a layer-shell app.
      modules.desktop.extensions."vicinae@dagimg-dot" = self.packages.vicinae-gnome-extension;
    }
  ]);
}
