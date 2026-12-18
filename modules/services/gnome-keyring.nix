# modules/services/gnome-keyring.nix --- org.freedesktop.secrets
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.services.gnome-keyring;
  sshEnabled = config.modules.services.ssh.enable;
in {
  options.modules.services.gnome-keyring = with types; {
    enable = mkBoolOpt false;
  };

  config = mkMerge [
    (mkIf cfg.enable {
      services.gnome.gnome-keyring.enable = true;
      services.gnome.gcr-ssh-agent.enable = sshEnabled;
    })

    # Unlock the login keyring with the password ly just asked for. Skipped
    # when the display manager owns its PAM file as text (see pam.nix's
    # assertion on text vs. the rule API).
    (mkIf
      (
        config.services.displayManager.ly.enable
        && (config.security.pam.services.ly.text or null) == null
      ) {
        security.pam.services.ly.enableGnomeKeyring = true;
      })

    # The gcr agent can be switched on by other modules, so this can't be
    # gated behind cfg.enable.
    (mkIf config.services.gnome.gcr-ssh-agent.enable {
      # gcr owns the socket; the profile's plain ssh-agent would fight it.
      programs.ssh.startAgent = mkForce false;
      environment.sessionVariables.SSH_AUTH_SOCK = "$XDG_RUNTIME_DIR/gcr/ssh";
    })
  ];
}
