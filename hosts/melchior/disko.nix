# hosts/melchior/disko.nix --- this machine's disk, as disko sees it
#
# 1G ESP, 16G swap, rest root. The partitions carry explicit GPT names, so
# disko addresses them through its default /dev/disk/by-partlabel/... nodes
# before formatting and mounting. Filesystem labels are still set via
# extraArgs for recovery.
#
# DANGER: `disko --mode disko` against this file wipes /dev/nvme0n1. That is
# only ever what you want when reinstalling this host from the ISO.
{
  disko.devices = {
    disk.main = {
      device = "/dev/nvme0n1";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "1G";
            type = "EF00";
            label = "BOOT";
            content = {
              type = "filesystem";
              format = "vfat";
              extraArgs = [
                "-F"
                "32"
                "-n"
                "BOOT"
              ];
              mountpoint = "/boot";
              mountOptions = [
                "fmask=0022"
                "dmask=0022"
              ];
            };
          };
          swap = {
            size = "16G";
            label = "SWAP";
            content = {
              type = "swap";
              randomEncryption = false;
              extraArgs = [
                "-L"
                "SWAP"
              ];
            };
          };
          root = {
            size = "100%";
            label = "NIXOS";
            content = {
              type = "filesystem";
              format = "ext4";
              extraArgs = [
                "-L"
                "NIXOS"
              ];
              mountpoint = "/";
              # No mountOptions: disko's ["defaults"] is what the kernel
              # applies anyway, matching the option-less config this replaces.
            };
          };
        };
      };
    };
  };
}
