# modules/networking.nix
#
# systemd-networkd as the networking backend. Off by default: Magi hosts
# normally run NetworkManager (modules/profiles/hardware/wifi.nix), and the two
# don't share nice. Enable it only on hosts that go without it.
{
  self,
  lib,
  config,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.networking;
in {
  options.modules.networking = {
    # Use systemd-networkd instead of NetworkManager.
    enable = mkBoolOpt false;
  };

  config = mkIf cfg.enable {
    networking = {
      useDHCP = false;
      useNetworkd = true;
    };

    systemd.network = {
      # Automatically manage all wired/wireless interfaces.
      networks = {
        "30-wired" = {
          enable = true;
          name = "en*";
          networkConfig.DHCP = "yes";
          networkConfig.IPv6PrivacyExtensions = "kernel";
          linkConfig.RequiredForOnline = "no"; # don't hang at boot (if dc'ed)
          dhcpV4Config.RouteMetric = 1024;
        };
        "30-wireless" = {
          enable = true;
          name = "wl*";
          networkConfig.DHCP = "yes";
          networkConfig.IPv6PrivacyExtensions = "kernel";
          linkConfig.RequiredForOnline = "no"; # don't hang at boot (if dc'ed)
          dhcpV4Config.RouteMetric = 2048; # prefer wired
        };
      };

      # systemd-networkd-wait-online waits forever for *all* interfaces to be
      # online before passing, which is unlikely to ever happen.
      wait-online.enable = false;
    };
  };
}
