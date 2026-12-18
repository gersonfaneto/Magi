# profiles/hardware/fingerprint.nix --- fprintd and PAM wiring for the reader
#
# Fingerprints are offered as an extra auth step on the services below.
# PAM serialises modules, so pam_fprintd only goes on prompts where a typed
# password must still work afterwards; password-only services keep it off.
{
  self,
  lib,
  config,
  ...
}:
with lib;
with self.lib; let
  # A fingerprint here only delays the password prompt: remote logins cannot
  # reach the reader, login covers getty and the lock's password transaction,
  # and the rest are account management or lockers this flake does not use.
  passwordOnly = [
    "chfn"
    "chpasswd"
    "chsh"
    "groupadd"
    "groupdel"
    "groupmems"
    "groupmod"
    "i3lock"
    "i3lock-color"
    "login"
    "other"
    "passwd"
    "runuser"
    "runuser-l"
    "sshd"
    "swaylock"
    "systemd-run0"
    "systemd-user"
    "useradd"
    "userdel"
    "usermod"
    "vlock"
    "xlock"
    "xscreensaver"
  ];
in
  mkIf (elem "fingerprint" config.modules.profiles.hardware) (mkMerge [
    {
      services.fprintd.enable = true;

      security.pam.services =
        {
          # Explicit finger at these prompts, but a short window: ignoring the
          # sensor should not stall the password by pam_fprintd's 30s default.
          sudo.rules.auth.fprintd.settings.timeout = 10;
          su.rules.auth.fprintd.settings.timeout = 10;
          polkit-1.rules.auth.fprintd.settings.timeout = 10;
        }
        // genAttrs passwordOnly (_name: {
          fprintAuth = false;
        });
    }
  ])
