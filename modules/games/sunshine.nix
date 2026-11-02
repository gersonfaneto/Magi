# modules/games/sunshine.nix --- Moonlight's host half
#
# Steam Remote Play can be slow and stuttery at larger resolutions due to
# Wayland forcing encoding on the CPU. Sunshine reads the primary output
# straight off KMS, encodes on the GPU, and lets each Moonlight client ask for
# its own resolution, framerate and bitrate.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.games.sunshine;
  nvidia = any (hasPrefix "gpu/nvidia") config.modules.profiles.hardware;
in {
  options.modules.games.sunshine = with types; {
    enable = mkBoolOpt false;
    output =
      mkOpt' (nullOr str) null
      "The connector to stream (Sunshine's output_name). null lets it guess.";
  };

  config = mkIf cfg.enable {
    # nixpkgs' sunshine module still speaks pre-RFC42 services.avahi.publish.*,
    # so avahi warns on every eval. Same workaround as the printer profile.
    services.avahi = {
      publish = {
        enable = mkForce null;
        userServices = mkForce null;
      };
      settings.publish = {
        disable-publishing = false;
        disable-user-service-publishing = false;
        publish-addresses = true;
      };
    };

    services.sunshine = {
      enable = true;
      package = mkIf nvidia (pkgs.sunshine.override {cudaSupport = true;});
      openFirewall = true;
      autoStart = false; # I'll manage it myself
      capSysAdmin = true;

      settings = {
        sunshine_name = config.networking.hostName;
        capture = "kms";
        output_name = mkIf (cfg.output != null) cfg.output;
        # The handhelds stream over wifi at 20-40 Mbps; AQ spends those bits
        # where the eye looks. Costs the encoder next to nothing.
        nvenc_spatial_aq = mkIf nvidia "enabled";
      };

      applications.apps =
        [
          {name = "Desktop";}
        ]
        ++ optional config.modules.apps.steam.enable (
          let
            steam = "${config.programs.steam.package}/bin/steam";
          in {
            name = "Steam";
            # Detached, because a second `steam` only pokes the running one and
            # returns; as the app's `cmd` that would end the session on the spot.
            detached = ["${steam} steam://open/bigpicture"];
            prep-cmd = [{undo = "${steam} steam://close/bigpicture";}];
          }
        );
    };
  };
}
