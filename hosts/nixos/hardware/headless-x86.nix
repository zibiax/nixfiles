# Generic hardware config for the headless x86 server (a QEMU/KVM VM).
# Filesystems are mounted by label, so it works on any install that follows
# the NixOS manual's partitioning (root labelled "nixos", ESP labelled "boot"):
#   mkfs.ext4 -L nixos /dev/vda2
#   mkfs.fat -F 32 -n boot /dev/vda1
# On bare metal, replace this file with the output of
# `nixos-generate-config --show-hardware-config` from the machine.
{ modulesPath, ... }:

{
  imports = [ "${modulesPath}/profiles/qemu-guest.nix" ];

  boot.initrd.availableKernelModules = [
    "ahci" "xhci_pci" "virtio_pci" "virtio_scsi" "virtio_blk" "sd_mod" "sr_mod"
  ];

  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/boot";
    fsType = "vfat";
    options = [ "fmask=0077" "dmask=0077" ];
  };

  nixpkgs.hostPlatform = "x86_64-linux";
}
