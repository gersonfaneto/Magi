# {hostname} -- {short description of this host's purpose}
#
# The installer scaffolds this for you (hosts/README.md); this template is for
# writing one by hand.
{
  self,
  lib,
  ...
}:
with lib;
with builtins; {
  system = "x86_64-linux";

  # Import any nixos-hardware modules here, e.g.
  imports = [
    # self.modules.nixos-hardware.lenovo-thinkpad-t495
  ];

  modules = {
    profiles = {
      role = "workstation"; # or "server"
      # user = "NAME";      # modules/profiles/user/NAME.nix, once there is one
      # platform = "linode"; # modules/profiles/platform/
      # networks = [ "br" ]; # modules/profiles/networks/
      hardware = [
        # modules/profiles/hardware/; the slashes are matched by prefix
        "cpu/amd" # cpu/amd, cpu/intel/{kaby-lake,sandy-bridge}
        # "gpu/nvidia" # gpu/nvidia/{kepler,pascal,turing}
        # "pc/laptop"
        "audio" # audio/realtime for DAW work
        # "bluetooth"
        "ssd"
        # "wifi" # NetworkManager owns association
        # "hidpi"
        # "printer" # printer/share serves it to the LAN, printer/wireless finds one
        # "scanner"
        # "wacom"
        # "ergodox"
        # "razer"
        # "vr"
        # "fingerprint"
      ];
    };

    wm = {
      desktop = "hyprland"; # or null for a headless machine
      quickshell.enable = true;
      hyprland = {
        monitors = [
          # At least one monitor (with primary = true) is required
          {
            output = "eDP-1"; # a connector, or "Make Model Serial"
            primary = true; # home workspace opens here
          }
        ];
      };
      plymouth.enable = true;
      # theme = {
      #   fonts.mono = "Iosevka Minimal";
      #   cursor = { name = "..."; package = pkgs....; size = 32; };
      # };
    };

    apps = {
      term.default = "foot";
      term.foot.enable = true;
      menu.enable = true;
      browsers.default = "chromium";
      browsers.chromium.enable = true;
      # browsers.firefox.enable = true;
      # flatpak = { enable = false; ensure = []; };
      # steam.enable = false;
    };

    editors = {
      default = "nvim";
      vim.enable = true;
    };

    shell = {
      git.enable = true;
      tmux.enable = true;
      zsh.enable = true;
      scripts.enable = true;
      # direnv.enable = false;
      # gnupg.enable = false;
      # ranger.enable = false;
    };

    services = {
      ssh.enable = true;
      # gnome-keyring.enable = false;
    };

    system.utils.enable = true;

    # dev = { cc.enable = false; go.enable = false; ... };
    # virt = { docker.enable = false; qemu.enable = false; };
    # ai = { enable = false; opencode.enable = false; };
  };

  ## Local config
  config = {pkgs, ...}: {
    user.name = "CHANGEME"; # needed if not set by a user profile
  };

  hardware = {...}: {
    # Fresh hosts are disko-managed (see hosts/README.md); hand-write
    # fileSystems only for machines that predate it.
    fileSystems = {
      "/" = {
        device = "/dev/disk/by-label/nixos";
        fsType = "ext4";
        options = ["noatime"];
      };
      "/boot" = {
        device = "/dev/disk/by-label/BOOT";
        fsType = "vfat";
      };
    };
    swapDevices = [];
  };
}
