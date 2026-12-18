# test/nixos/modules/fingerprint.nix --- tests for modules/profiles/hardware/fingerprint.nix
#
# The reader rides on the PAM services that should offer it: sudo, su and
# polkit-1 get a short scan window, while password-only services must answer
# immediately instead of parking a password behind pam_fprintd.
{
  evalConfig,
  lib,
  ...
}:
with lib; let
  on = evalConfig [{modules.profiles.hardware = ["fingerprint"];}];
in {
  testFprintdIsEnabled = {
    expr = on.services.fprintd.enable;
    expected = true;
  };

  # getty, remote logins, lockers and account management must answer
  # immediately instead of sitting through pam_fprintd's timeout.
  testPasswordServicesSkipFingerprint = {
    expr = {
      login = on.security.pam.services.login.fprintAuth;
      sshd = on.security.pam.services.sshd.fprintAuth;
      passwd = on.security.pam.services.passwd.fprintAuth;
      i3lock = on.security.pam.services.i3lock.fprintAuth;
    };
    expected = {
      login = false;
      sshd = false;
      passwd = false;
      i3lock = false;
    };
  };

  # Explicit fingerprint prompts keep the reader, but on a shorter leash than
  # the 30s default.
  testSudoAndPolkitKeepAShortScan = {
    expr = {
      sudo = on.security.pam.services.sudo.rules.auth.fprintd.settings.timeout;
      polkit = on.security.pam.services.polkit-1.rules.auth.fprintd.settings.timeout;
      su = on.security.pam.services.su.rules.auth.fprintd.settings.timeout;
    };
    expected = {
      sudo = 10;
      polkit = 10;
      su = 10;
    };
  };
}
